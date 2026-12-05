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
  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.extra = const [],
  });

  final String message;
  final VoidCallback? onRetry;

  /// Thêm nút/ghi chú dưới nút Thử lại.
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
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
            for (final w in extra) ...[const SizedBox(height: 12), w],
          ],
        ),
      ),
    );
  }
}
