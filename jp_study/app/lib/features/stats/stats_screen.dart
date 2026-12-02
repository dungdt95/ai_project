import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/exam_providers.dart';
import '../../app/m5_providers.dart';
import '../../app/m6_providers.dart';
import '../../app/router.dart';
import '../../data/stats/stats_calculator.dart';
import '../../data/stats/stats_repository.dart';
import 'exam_score_chart.dart';
import 'heatmap.dart';

/// Thống kê học: heatmap ôn tập, chuỗi ngày, số thẻ theo trạng thái, tỷ lệ nhớ và điểm thi.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  String? _examUid;

  @override
  Widget build(BuildContext context) {
    final stats = ref.watch(statsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Thống kê')),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tính được thống kê: $e')),
        data: _content,
      ),
    );
  }

  Widget _content(StatsSnapshot s) {
    final text = Theme.of(context).textTheme;
    final titles = {for (final e in ref.watch(examEntriesProvider).asData?.value ?? const []) e.uid: e.exam.title};
    final examUids = {for (final p in s.examPoints) p.examUid}.toList()..sort();
    final selected = examUids.contains(_examUid) ? _examUid : null;
    final series = scoreSeries(s.examPoints, examUid: selected);
    final retention = s.retention30d;
    final habit = ref.watch(habitSnapshotProvider).asData?.value;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: const ValueKey('stats_achievements'),
            onPressed: () => context.push(Routes.achievements),
            icon: const Icon(Icons.emoji_events_outlined),
            label: const Text('Huy hiệu'),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          spacing: 8,
          children: [
            _Stat(label: 'Chuỗi ngày học', value: '${s.currentStreak}', unit: 'ngày', valueKey: 'stat_streak'),
            _Stat(label: 'Chuỗi dài nhất', value: '${s.longestStreak}', unit: 'ngày'),
            _Stat(
              label: 'Tỷ lệ nhớ 30 ngày',
              value: retention == null ? '—' : '${(retention * 100).round()}%',
              unit: '${s.reviews30d} lượt',
              valueKey: 'stat_retention',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          spacing: 8,
          children: [
            _Stat(
              label: 'Chuỗi mục tiêu',
              value: '${habit?.currentStreak ?? 0}',
              unit:
                  'ngày đạt '
                  '${habit?.goal ?? '—'} lượt',
              valueKey: 'stat_goal_streak',
            ),
            _Stat(label: 'Băng bảo vệ', value: '${habit?.freezes ?? 0}', unit: 'tối đa 3', valueKey: 'stat_freezes'),
          ],
        ),
        const SizedBox(height: 20),
        Text('Lượt ôn mỗi ngày (20 tuần gần nhất)', style: text.titleSmall),
        const SizedBox(height: 8),
        ReviewHeatmap(weeks: s.heatmap),
        const SizedBox(height: 4),
        Text(
          'Chỉ tính ôn tập SRS thật. Ôn tự do (Cram) không đổi lịch nên đếm riêng: ${s.cramReviews30d} lượt trong 30 ngày.',
          style: text.bodySmall,
          key: const ValueKey('stat_cram'),
        ),
        const SizedBox(height: 20),
        Text('Thẻ ôn tập: ${s.cards.total}', style: text.titleSmall, key: const ValueKey('stat_cards_total')),
        const SizedBox(height: 8),
        Row(
          spacing: 8,
          children: [
            _Stat(label: 'Mới', value: '${s.cards.fresh}'),
            _Stat(label: 'Đang học', value: '${s.cards.learning}'),
            _Stat(label: 'Đã thuộc dài hạn', value: '${s.cards.review}'),
          ],
        ),
        const SizedBox(height: 20),
        Text('Điểm thi', style: text.titleSmall),
        if (s.examPoints.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Chưa có lần thi nào.', key: ValueKey('stat_no_exam')),
          )
        else ...[
          DropdownButton<String?>(
            key: const ValueKey('exam_filter'),
            isExpanded: true,
            value: selected,
            items: [
              const DropdownMenuItem(value: null, child: Text('Tất cả đề')),
              for (final uid in examUids) DropdownMenuItem(value: uid, child: Text(titles[uid] ?? uid)),
            ],
            onChanged: (v) => setState(() => _examUid = v),
          ),
          const SizedBox(height: 8),
          ExamScoreChart(points: series),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.unit, this.valueKey});

  final String label, value;
  final String? unit;
  final String? valueKey;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: text.headlineSmall, key: valueKey == null ? null : ValueKey<String>(valueKey!)),
              if (unit != null) Text(unit!, style: text.bodySmall),
              const SizedBox(height: 4),
              Text(label, style: text.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}
