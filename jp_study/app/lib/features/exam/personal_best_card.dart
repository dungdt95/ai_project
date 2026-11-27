import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m9_providers.dart';
import '../../data/exam/personal_best.dart';
import 'exam_format.dart';

/// "+26" / "−5" / "±0" cho chênh lệch có dấu.
String signedDelta(int d) => d > 0 ? '+$d' : (d < 0 ? '−${-d}' : '±0');

/// Thời gian làm bài chênh so với lượt trước: "nhanh hơn 3 phút 20 giây" / "chậm hơn ..." / "bằng lượt trước".
String durationDeltaText(int deltaSec) => deltaSec == 0
    ? 'bằng lượt trước'
    : '${deltaSec < 0 ? 'nhanh hơn' : 'chậm hơn'} ${formatDurationVi(deltaSec.abs())}';

/// So sánh với lượt thi gần nhất trước đó của cùng đề (M9.6). Lượt đầu tiên → báo "lần đầu".
class PersonalBestCard extends ConsumerWidget {
  const PersonalBestCard({super.key, required this.attemptId});

  final int attemptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pb = ref.watch(personalBestProvider(attemptId));
    return pb.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (b) => b == null
          ? Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Đây là lần thi đầu tiên của đề này. Lần sau bạn sẽ thấy mình tiến bộ bao nhiêu!',
                key: const ValueKey('pb_first'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          : _Body(b: b),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.b});

  final PersonalBest b;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final up = b.totalDelta > 0, down = b.totalDelta < 0;
    final color = up ? scheme.primary : (down ? scheme.error : scheme.onSurfaceVariant);
    return Card(
      key: const ValueKey('personal_best'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text('So với lần thi trước', style: text.titleSmall),
            Row(
              children: [
                Icon(up ? Icons.trending_up : (down ? Icons.trending_down : Icons.trending_flat), color: color),
                const SizedBox(width: 8),
                Text(
                  '${b.previousTotal} → ${b.currentTotal} (${signedDelta(b.totalDelta)})',
                  key: const ValueKey('pb_total'),
                  style: text.titleMedium?.copyWith(color: color, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            for (final g in b.groups)
              Text(
                g.delta == null
                    ? '${g.title}: ${g.currentPercent}% (lượt trước không có nhóm này)'
                    : '${g.title}: ${g.previousPercent}% → ${g.currentPercent}% (${signedDelta(g.delta!)}%)',
                key: ValueKey('pb_group_${g.groupId}'),
              ),
            Text(
              'Thời gian: ${formatDurationVi(b.previousDurationSec)} → ${formatDurationVi(b.currentDurationSec)} '
              '(${durationDeltaText(b.durationDeltaSec)})',
              key: const ValueKey('pb_duration'),
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
