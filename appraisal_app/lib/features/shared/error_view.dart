import 'package:flutter/material.dart';

import '../../models/json_reader.dart';

/// Thông báo lỗi thân thiện; chi tiết kỹ thuật chỉ ghi qua debugPrint.
String friendlyError(
  Object error, {
  String fallback = 'Đã xảy ra lỗi. Hãy thử lại.',
}) {
  if (error is DataFormatException) return error.message;
  debugPrint('Lỗi: $error');
  return fallback;
}

/// Trạng thái lỗi có nút "Thử lại".
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: scheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
