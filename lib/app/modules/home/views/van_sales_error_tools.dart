import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vansales_firebase_erorrs/app/data/services/van_sales_read_usage.dart';
import 'package:vansales_firebase_erorrs/app/data/services/van_sales_saved_errors.dart';
import 'package:vansales_firebase_erorrs/app/data/utils/firebase_app_manager.dart';
import 'package:vansales_firebase_erorrs/app/modules/exception_eroor/views/exception_eroor_detail.dart';
import 'package:vansales_firebase_erorrs/app/modules/function_eroor_404/views/function_error_404_detail.dart';

void _openError(VanSalesErrorType type, Map<String, dynamic> data) {
  switch (type) {
    case VanSalesErrorType.exception:
      Get.to(() => ExceptionEroorDetail(data: data, vanSales: true));
    case VanSalesErrorType.function404:
      Get.to(() => FunctionEroor404DetailView(data: data, vanSales: true));
  }
}

class VanSalesErrorLookup extends StatefulWidget {
  const VanSalesErrorLookup({super.key});

  @override
  State<VanSalesErrorLookup> createState() => _VanSalesErrorLookupState();
}

class _VanSalesErrorLookupState extends State<VanSalesErrorLookup> {
  final _documentId = TextEditingController();
  VanSalesErrorType _type = VanSalesErrorType.exception;
  bool _loading = false;
  String? _message;

  Future<void> _find() async {
    if (_loading) return;
    final id = _documentId.text.trim();
    if (id.isEmpty ||
        id.contains('/') ||
        id == '.' ||
        id == '..' ||
        RegExp(r'^__.*__$').hasMatch(id) ||
        utf8.encode(id).length > 1500) {
      setState(() => _message = 'Enter a Firestore document ID.');
      return;
    }

    final type = _type;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final reference =
          FirebaseAppManager.getFirestore(FirebaseAppManager.appIdVanSales)
              .collection(type.collection)
              .doc(id);
      final snapshot = await VanSalesReadUsage.to.fetchDocument(reference);
      if (!mounted) return;
      final data = snapshot.data();
      if (data == null) {
        setState(
            () => _message = 'No ${type.label.toLowerCase()} matches this ID.');
      } else {
        _openError(type, {...data, 'id': snapshot.id});
      }
    } on VanSalesReadBudgetReached catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'Could not check this ID. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _documentId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Find by log ID')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<VanSalesErrorType>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Error type'),
            items: [
              for (final type in VanSalesErrorType.values)
                DropdownMenuItem(value: type, child: Text(type.label)),
            ],
            onChanged:
                _loading ? null : (type) => setState(() => _type = type!),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _documentId,
            enabled: !_loading,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _find(),
            decoration:
                const InputDecoration(labelText: 'Firestore document ID'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loading ? null : _find,
            child: Text(_loading ? 'Finding…' : 'Find error'),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!),
            ),
        ],
      ),
    );
  }
}

class VanSalesSavedErrorList extends StatelessWidget {
  const VanSalesSavedErrorList({super.key});

  @override
  Widget build(BuildContext context) {
    final store = VanSalesSavedErrors.to;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved Van Sales errors')),
      body: Obx(() {
        if (store.entries.isEmpty) {
          return const Center(
              child: Text('Bookmark an error to review it offline.'));
        }
        return ListView.builder(
          itemCount: store.entries.length,
          itemBuilder: (context, index) {
            final entry = store.entries[index];
            final function = entry.data['Function']?.toString();
            return ListTile(
              leading: const Icon(Icons.bookmark_outline),
              title: Text(
                  function == null || function.isEmpty
                      ? entry.type.label
                      : function,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              subtitle: Text(
                  '${entry.type.label} · ${entry.data['date'] ?? entry.id}'),
              onTap: () => _openError(entry.type, entry.data),
            );
          },
        );
      }),
    );
  }
}
