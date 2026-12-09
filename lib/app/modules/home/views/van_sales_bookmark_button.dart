import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vansales_firebase_erorrs/app/data/services/van_sales_saved_errors.dart';

class VanSalesBookmarkButton extends StatelessWidget {
  const VanSalesBookmarkButton(
      {super.key, required this.type, required this.data});

  final VanSalesErrorType type;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final id = data['id']?.toString() ?? '';
    if (id.isEmpty) return const SizedBox.shrink();

    final savedErrors = VanSalesSavedErrors.to;
    return Obx(() {
      final saved = savedErrors.contains(type, id);
      return IconButton(
        tooltip: saved ? 'Remove saved error' : 'Save for offline review',
        icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
        onPressed: () async {
          try {
            await savedErrors.toggle(type, id, data);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content:
                        Text('Could not update saved errors on this device.')),
              );
            }
          }
        },
      );
    });
  }
}
