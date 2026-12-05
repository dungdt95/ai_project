import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/analysis_service.dart';
import '../../data/providers.dart';

/// Kiểm tra trước khi gọi AI: đã đồng ý lưu ý + có API key. Thiếu key → hộp thoại dẫn sang Cài đặt.
/// Trả true khi được phép gọi AI.
Future<bool> ensureAiReady(BuildContext context, WidgetRef ref) async {
  final AiReadiness readiness;
  try {
    readiness = await ref.read(analysisServiceProvider).readiness();
  } on Object catch (e) {
    debugPrint('Không kiểm tra được điều kiện dùng AI: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không kiểm tra được cài đặt AI.')),
      );
    }
    return false;
  }
  if (readiness == AiReadiness.ready) return true;
  if (!context.mounted) return false;
  if (readiness == AiReadiness.needsConsent) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Hãy đọc và đồng ý lưu ý ban đầu trước khi dùng AI.'),
      ),
    );
    return false;
  }
  final openSettings = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Chưa có API key'),
      content: const Text(
        'Cần nhập Gemini API key trong Cài đặt để dùng tính năng AI. '
        'Ảnh và câu trả lời của bạn vẫn được giữ nguyên.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Để sau'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Mở Cài đặt'),
        ),
      ],
    ),
  );
  if (openSettings == true && context.mounted) context.go(AppRoutes.settings);
  return false;
}
