import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' show max, min;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as timezone;
import 'package:timezone/timezone.dart' as timezone;

class VanSalesReadUsage extends GetxService {
  static VanSalesReadUsage get to => Get.find<VanSalesReadUsage>();
  static const dailyFreeReads = 50000;
  static const budgetOptions = [100, 250, 500, 1000, 2000];

  final estimatedReads = 0.obs;
  final dailyBudget = 500.obs;
  int _reservedReads = 0;
  late final timezone.Location _pacific;
  late String _day;
  File? _file;
  Timer? _resetTimer;
  Future<void> _pendingSave = Future.value();

  Future<VanSalesReadUsage> init() async {
    timezone.initializeTimeZones();
    _pacific = timezone.getLocation('America/Los_Angeles');
    _day = _dateKey(timezone.TZDateTime.now(_pacific));
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/van_sales_read_usage.json');
      _file = file;
      if (await file.exists()) {
        final saved = jsonDecode(await file.readAsString());
        if (saved is Map) {
          if (saved['day'] == _day && saved['reads'] is int) {
            estimatedReads.value = saved['reads'] as int;
          }
          if (budgetOptions.contains(saved['budget'])) {
            dailyBudget.value = saved['budget'] as int;
          }
        }
      }
    } catch (error) {
      log('Could not load Van Sales read usage', error: error);
    }
    _scheduleReset();
    return this;
  }

  Future<({QuerySnapshot<T> snapshot, int limit})> fetchPage<T>(
    int requested,
    Future<QuerySnapshot<T>> Function(int limit) fetch,
  ) async {
    final limit = _reserve(requested);
    try {
      final snapshot = await fetch(limit);
      await _record(snapshot.metadata, max(1, snapshot.size));
      return (snapshot: snapshot, limit: limit);
    } finally {
      _reservedReads -= limit;
    }
  }

  Future<DocumentSnapshot<T>> fetchDocument<T>(
      DocumentReference<T> reference) async {
    final reserved = _reserve(1);
    try {
      final snapshot = await reference.get();
      await _record(snapshot.metadata, 1);
      return snapshot;
    } finally {
      _reservedReads -= reserved;
    }
  }

  void setBudget(int reads) {
    if (!budgetOptions.contains(reads)) return;
    _resetIfNewDay();
    dailyBudget.value = reads;
    _save();
  }

  int get remainingReads {
    _resetIfNewDay();
    return max(0, dailyBudget.value - estimatedReads.value - _reservedReads);
  }

  int _reserve(int requested) {
    final limit = min(requested, remainingReads);
    if (limit <= 0) throw const VanSalesReadBudgetReached();
    _reservedReads += limit;
    return limit;
  }

  Future<void> _record(SnapshotMetadata metadata, int reads) async {
    if (metadata.isFromCache) return;
    _resetIfNewDay();
    estimatedReads.value += reads;
    await _save();
  }

  Future<void> _save() async {
    final file = _file;
    if (file == null) return;
    final contents = jsonEncode({
      'day': _day,
      'reads': estimatedReads.value,
      'budget': dailyBudget.value,
    });
    _pendingSave = _pendingSave.then((_) async {
      try {
        final temporaryFile = File('${file.path}.tmp');
        await temporaryFile.writeAsString(contents, flush: true);
        await temporaryFile.rename(file.path);
      } catch (error) {
        log('Could not save Van Sales read usage', error: error);
      }
    });
    await _pendingSave;
  }

  static String _dateKey(DateTime date) =>
      '${date.year}-${date.month}-${date.day}';

  void _resetIfNewDay() {
    final day = _dateKey(timezone.TZDateTime.now(_pacific));
    if (day == _day) return;
    _day = day;
    estimatedReads.value = 0;
  }

  void _scheduleReset() {
    final now = timezone.TZDateTime.now(_pacific);
    final midnight =
        timezone.TZDateTime(_pacific, now.year, now.month, now.day + 1);
    _resetTimer = Timer(midnight.difference(now), () {
      _resetIfNewDay();
      _scheduleReset();
    });
  }

  @override
  void onClose() {
    _resetTimer?.cancel();
    super.onClose();
  }
}

class VanSalesReadBudgetReached implements Exception {
  const VanSalesReadBudgetReached();

  @override
  String toString() =>
      'This device reached its Van Sales read budget. You can review saved errors offline.';
}
