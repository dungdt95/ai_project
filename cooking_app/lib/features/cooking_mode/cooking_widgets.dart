import 'package:flutter/material.dart';

import '../../core/utils/quantity_format.dart';
import '../../core/utils/time_format.dart';
import '../../models/active_timer.dart';
import '../../models/recipe.dart';

/// Chữ hướng dẫn trong bếp: đọc được khi đứng xa ~1m (DEV_RULES §5).
const double kInstructionFontSize = 26;
const double kBigButtonHeight = 64;

/// Một trang bước nấu.
class StepPage extends StatelessWidget {
  const StepPage({
    super.key,
    required this.step,
    required this.total,
    required this.servings,
    required this.baseServings,
    required this.onStartTimer,
  });

  final RecipeStep step;
  final int total;
  final int servings;
  final int baseServings;
  final VoidCallback onStartTimer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bước ${step.order}/$total',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontSize: 20,
            ),
          ),
          if (step.title.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              step.title,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            step.instruction,
            style: const TextStyle(
              fontSize: kInstructionFontSize,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (servings != baseServings) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Lượng trong hướng dẫn tính cho $baseServings người. '
                      'Xem nút "Nguyên liệu" cho $servings người.',
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (step.tip != null) ...[
            const SizedBox(height: 12),
            Text(
              'Mẹo: ${step.tip}',
              style: const TextStyle(
                fontSize: 22,
                fontStyle: FontStyle.italic,
                height: 1.4,
              ),
            ),
          ],
          if (step.durationSeconds > 0) ...[
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(kBigButtonHeight),
              ),
              onPressed: onStartTimer,
              icon: const Icon(Icons.timer_outlined),
              label: Text('Hẹn giờ ${formatDurationVi(step.durationSeconds)}'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Thanh các hẹn giờ đang chạy; chạm để huỷ / +1 phút.
class MiniTimerBar extends StatelessWidget {
  const MiniTimerBar({
    super.key,
    required this.timers,
    required this.nowMs,
    required this.onTap,
  });

  final List<ActiveTimer> timers;
  final int nowMs;
  final ValueChanged<ActiveTimer> onTap;

  @override
  Widget build(BuildContext context) {
    if (timers.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: timers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final t = timers[i];
          final expired = t.isExpired(nowMs);
          return ActionChip(
            backgroundColor: expired ? scheme.errorContainer : null,
            avatar: Icon(expired ? Icons.alarm_on : Icons.timer_outlined),
            label: Text(
              expired
                  ? '${t.label} · Hết giờ!'
                  : '${t.label} · ${formatClock(t.remainingSeconds(nowMs))}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            onPressed: () => onTap(t),
          );
        },
      ),
    );
  }
}

/// Bottom sheet nguyên liệu đã quy đổi theo số người đã chọn.
Future<void> showIngredientsSheet(
  BuildContext context, {
  required Recipe recipe,
  required int servings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            'Nguyên liệu ($servings người)',
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          for (final ing in recipe.ingredients)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${ing.name}${ing.isOptional ? ' (tuỳ chọn)' : ''}',
                style: const TextStyle(fontSize: 20),
              ),
              subtitle: ing.substituteHint == null
                  ? null
                  : Text('Thay thế: ${ing.substituteHint}'),
              trailing: Text(
                formatQuantity(
                  scaleQuantity(
                    quantity: ing.quantity,
                    unit: ing.unit,
                    servings: servings,
                    baseServings: recipe.baseServings,
                  ),
                  ing.unit,
                ),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Hàng điều khiển dưới cùng: Nguyên liệu + Mic, rồi Trước / Sau.
class CookingControls extends StatelessWidget {
  const CookingControls({
    super.key,
    required this.servings,
    required this.isFirst,
    required this.isLast,
    required this.listening,
    required this.onIngredients,
    required this.onMic,
    required this.onPrevious,
    required this.onNext,
    required this.onFinish,
  });

  final int servings;
  final bool isFirst;
  final bool isLast;
  final bool listening;
  final VoidCallback onIngredients;
  final VoidCallback onMic;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(kBigButtonHeight),
                    ),
                    onPressed: onIngredients,
                    icon: const Icon(Icons.list_alt),
                    label: Text(
                      'Nguyên liệu ($servings người)',
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Tooltip(
                  message: listening ? 'Đang nghe…' : 'Nói lệnh',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(88, kBigButtonHeight),
                      backgroundColor: listening ? scheme.error : null,
                    ),
                    onPressed: onMic,
                    child: Icon(
                      listening ? Icons.hearing : Icons.mic,
                      size: 36,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(kBigButtonHeight),
                    ),
                    onPressed: isFirst ? null : onPrevious,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Trước', style: TextStyle(fontSize: 20)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(kBigButtonHeight),
                    ),
                    onPressed: isLast ? onFinish : onNext,
                    icon: Icon(isLast ? Icons.check : Icons.arrow_forward),
                    label: Text(
                      isLast ? 'Hoàn thành' : 'Sau',
                      style: const TextStyle(fontSize: 20),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
