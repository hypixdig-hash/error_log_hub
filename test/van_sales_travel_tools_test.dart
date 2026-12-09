import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vansales_firebase_erorrs/app/data/services/van_sales_read_usage.dart';
import 'package:vansales_firebase_erorrs/app/data/services/van_sales_saved_errors.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('van_sales_tools_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => directory.path,
    );
  });

  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null);
    await for (final file in directory.list()) {
      await file.delete();
    }
    await directory.delete();
  });

  test('limits concurrent Firestore requests to the remaining device budget',
      () async {
    final usage = await VanSalesReadUsage().init();
    addTearDown(usage.onClose);
    usage.setBudget(100);
    usage.estimatedReads.value = 99;

    final response = Completer<QuerySnapshot<Map<String, dynamic>>>();
    int? requestedLimit;
    final page = usage.fetchPage(50, (limit) {
      requestedLimit = limit;
      return response.future;
    });
    expect(requestedLimit, 1);

    var sent = false;
    await expectLater(usage.fetchPage(50, (_) {
      sent = true;
      return response.future;
    }),
        throwsA(isA<VanSalesReadBudgetReached>()));
    expect(sent, isFalse);

    response.complete(_Snapshot(0));
    await page;
    expect(usage.estimatedReads.value, 100);

    final reopened = await VanSalesReadUsage().init();
    addTearDown(reopened.onClose);
    expect(reopened.dailyBudget.value, 100);
    expect(reopened.estimatedReads.value, 100);
  });

  test('restores saved errors from disk and keeps collections distinct',
      () async {
    const id = 'same-document-id';
    final saved = await VanSalesSavedErrors().init();
    await saved.toggle(
        VanSalesErrorType.exception, id, {'id': id, 'Function': 'sync'});
    await saved.toggle(
        VanSalesErrorType.function404, id, {'id': id, 'message': 'Not found'});

    final reopened = await VanSalesSavedErrors().init();
    expect(reopened.entries.length, 2);
    expect(reopened.entries.last.data['Function'], 'sync');
    await reopened.toggle(VanSalesErrorType.exception, id, {});
    expect(reopened.entries.single.type, VanSalesErrorType.function404);
  });
}

class _Snapshot implements QuerySnapshot<Map<String, dynamic>> {
  _Snapshot(this.size);

  @override
  final int size;

  @override
  final SnapshotMetadata metadata = _ServerMetadata();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ServerMetadata implements SnapshotMetadata {
  @override
  bool get isFromCache => false;

  @override
  bool get hasPendingWrites => false;
}
