import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/analysis_service.dart';
import '../shared/error_view.dart';
import 'run_controller.dart';

/// Màn Đang phân tích: các bước có trạng thái, nút Huỷ, lỗi có Thử lại / Quay lại.
class RunScreen extends ConsumerWidget {
  const RunScreen({super.key, required this.checkId});

  final String checkId;

  /// Đóng màn; trả [itemId] để màn Chụp mở hồ sơ, hoặc tự chuyển sang hồ sơ nếu không có màn nào bên dưới.
  void _leave(BuildContext context, String? itemId) {
    if (context.canPop()) {
      context.pop(itemId);
    } else if (itemId != null) {
      context.go(AppRoutes.item(itemId));
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = runControllerProvider(checkId);
    ref.listen(provider, (prev, next) {
      if (next.phase == RunPhase.done || next.phase == RunPhase.cancelled) {
        _leave(context, next.itemId);
      }
    });
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final running = state.phase == RunPhase.running;
    return PopScope(
      canPop: !running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.cancel();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Đang phân tích')),
        body: switch (state.phase) {
          RunPhase.failed => ErrorView(
            message: state.message ?? 'Đã xảy ra lỗi. Hãy thử lại.',
            onRetry: state.missingKey ? null : controller.start,
            extra: [
              if (state.missingKey)
                FilledButton(
                  onPressed: () => context.go(AppRoutes.settings),
                  child: const Text('Mở Cài đặt'),
                ),
              OutlinedButton(
                onPressed: () => _leave(context, null),
                child: const Text('Quay lại'),
              ),
              const Text(
                'Ảnh và câu trả lời của bạn vẫn được giữ nguyên.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
          RunPhase.rejected => _Rejected(
            reason: state.message ?? '',
            onBack: () => _leave(context, null),
          ),
          _ => _Progress(step: state.step, onCancel: controller.cancel),
        },
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.onCancel});

  final AnalysisStep step;
  final VoidCallback onCancel;

  static const _labels = {
    AnalysisStep.preparing: 'Nén ảnh',
    AnalysisStep.identifying: 'Nhận dạng',
    AnalysisStep.analyzing: 'Phân tích',
    AnalysisStep.saving: 'Lưu kết quả',
    AnalysisStep.pricing: 'Ước giá',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Dòng "Ước giá" chỉ xuất hiện khi quần áo bật ước giá (tới lượt mới thêm).
            for (final s in AnalysisStep.values)
              if (s != AnalysisStep.pricing || step == AnalysisStep.pricing)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      if (s.index < step.index)
                        Icon(Icons.check_circle, color: scheme.primary)
                      else if (s == step)
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      else
                        Icon(
                          Icons.radio_button_unchecked,
                          color: scheme.onSurfaceVariant,
                        ),
                      const SizedBox(width: 16),
                      Text(
                        _labels[s] ?? '',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: s.index > step.index
                                  ? scheme.onSurfaceVariant
                                  : null,
                            ),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 16),
            Text(
              'AI có thể mất vài chục giây. Bạn có thể huỷ bất cứ lúc nào.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onCancel,
              icon: const Icon(Icons.close),
              label: const Text('Huỷ'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rejected extends StatelessWidget {
  const _Rejected({required this.reason, required this.onBack});

  final String reason;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block, size: 48, color: scheme.tertiary),
            const SizedBox(height: 12),
            Text(
              'Không phân tích được ảnh này',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(reason, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onBack, child: const Text('Quay lại')),
          ],
        ),
      ),
    );
  }
}
