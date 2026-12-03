import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money_format.dart';
import '../../data/stats_providers.dart';
import '../../models/cooking_stats.dart';
import '../shared_states.dart';
import 'badge_grid.dart';
import 'price_dialog.dart';
import 'weekly_chart.dart';

/// Thống kê nấu ăn + huy hiệu (`/stats`, PLAN_PHASE3 §4).
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  StatsRange _range = StatsRange.week;

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(cookingOverviewProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Thống kê & huy hiệu')),
      body: overview.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Không tính được thống kê.',
          onRetry: () => ref.invalidate(cookingOverviewProvider),
        ),
        data: (o) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _StreakRow(stats: o.stats),
            const SizedBox(height: 12),
            Center(
              child: SegmentedButton<StatsRange>(
                segments: [
                  for (final r in StatsRange.values)
                    ButtonSegment(value: r, label: Text(r.label)),
                ],
                selected: {_range},
                onSelectionChanged: (s) => setState(() => _range = s.first),
              ),
            ),
            const SizedBox(height: 12),
            _PeriodCards(stats: o.stats, range: _range),
            const SizedBox(height: 12),
            _SavingsCard(period: o.stats.period(_range)),
            const SizedBox(height: 16),
            Text(
              'Số lần nấu 8 tuần gần nhất',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            WeeklyChart(weeks: o.stats.weeks),
            const SizedBox(height: 24),
            Text('Huy hiệu', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            BadgeGrid(badges: o.badges),
          ],
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakRow extends StatelessWidget {
  const _StreakRow({required this.stats});

  final CookingStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatBox(
            value: '🔥 ${stats.currentStreak}',
            label: 'Ngày liên tiếp hiện tại',
          ),
        ),
        Expanded(
          child: _StatBox(
            value: '${stats.longestStreak}',
            label: 'Chuỗi dài nhất (ngày)',
          ),
        ),
      ],
    );
  }
}

class _PeriodCards extends StatelessWidget {
  const _PeriodCards({required this.stats, required this.range});

  final CookingStats stats;
  final StatsRange range;

  @override
  Widget build(BuildContext context) {
    final p = stats.period(range);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatBox(value: '${p.cookCount}', label: 'Lần nấu'),
            ),
            Expanded(
              child: _StatBox(value: '${p.servings}', label: 'Suất ăn'),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _StatBox(
                value: '${stats.conqueredDishes}',
                label: 'Món đã chinh phục',
              ),
            ),
            Expanded(
              child: _StatBox(
                value: '${stats.newDishesThisMonth}',
                label: 'Món mới tháng này',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SavingsCard extends ConsumerWidget {
  const _SavingsCard({required this.period});

  final PeriodStats period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(statsSettingsProvider);
    return Card(
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tiết kiệm (ước tính)', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              formatVnd(period.savingsVnd),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Ước tính = ${period.servings} suất × '
              '${formatVnd(settings.savingPerServing)} '
              '(ăn ngoài ${formatVnd(settings.outsideMealPrice)} − tự nấu '
              '${formatVnd(settings.homeMealPrice)}). Đây chỉ là con số tham '
              'khảo theo giá bạn nhập.',
              style: theme.textTheme.bodySmall,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final notifier = ref.read(statsSettingsProvider.notifier);
                  final result = await showPriceDialog(context, settings);
                  if (result != null) await notifier.update(result);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Chỉnh giá'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
