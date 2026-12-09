import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

enum VanSalesErrorType {
  exception('Exception', 'Exception'),
  function404('FunctionError-404', '404 error');

  const VanSalesErrorType(this.collection, this.label);

  final String collection;
  final String label;
}

class SavedVanSalesError {
  const SavedVanSalesError(this.type, this.id, this.data);

  final VanSalesErrorType type;
  final String id;
  final Map<String, dynamic> data;

  Map<String, Object> toJson() => {'type': type.name, 'id': id, 'data': data};
}

class VanSalesSavedErrors extends GetxService {
  static VanSalesSavedErrors get to => Get.find<VanSalesSavedErrors>();

  final entries = <SavedVanSalesError>[].obs;
  File? _file;
  Future<void> _pendingSave = Future.value();

  Future<VanSalesSavedErrors> init() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/van_sales_saved_errors.json');
      _file = file;
      if (await file.exists()) {
        final saved = jsonDecode(await file.readAsString()) as List;
        entries.assignAll(saved.map((entry) {
          final type = VanSalesErrorType.values.byName(entry['type'] as String);
          final id = entry['id'] as String;
          return SavedVanSalesError(
              type, id, Map<String, dynamic>.from(entry['data'] as Map));
        }));
      }
    } catch (error) {
      log('Could not open saved Van Sales errors', error: error);
    }
    return this;
  }

  bool contains(VanSalesErrorType type, String id) =>
      entries.any((entry) => entry.type == type && entry.id == id);

  Future<void> toggle(
      VanSalesErrorType type, String id, Map<String, dynamic> data) {
    final save = _pendingSave.then((_) async {
      final file = _file;
      if (file == null) throw StateError('Device storage is unavailable');
      final updated = entries.toList();
      if (contains(type, id)) {
        updated.removeWhere((entry) => entry.type == type && entry.id == id);
      } else {
        final copy = jsonDecode(jsonEncode(data, toEncodable: (Object? value) {
          return value is Timestamp
              ? value.toDate().toIso8601String()
              : value.toString();
        })) as Map<String, dynamic>;
        updated.insert(0, SavedVanSalesError(type, id, copy));
      }
      final temporaryFile = File('${file.path}.tmp');
      await temporaryFile.writeAsString(jsonEncode(updated), flush: true);
      await temporaryFile.rename(file.path);
      entries.assignAll(updated);
    });
    _pendingSave =
        save.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return save;
  }
}
