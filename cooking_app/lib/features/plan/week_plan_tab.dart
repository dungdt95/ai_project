import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/meal_time.dart';
import '../../core/utils/week_dates.dart';
import '../../data/plan_providers.dart';
import '../../data/providers.dart';
import '../../models/allergen_check.dart';
import '../../models/meal_plan_entry.dart';
import '../../models/recipe.dart';
import '../shared_states.dart';
import 'ai_plan_sheet.dart';
import 'recipe_picker_sheet.dart';

const _meals = [MealType.breakfast, MealType.lunch, MealType.dinner];

String _mealTitle(MealType m) => switch (m) {
  MealType.breakfast => 'Sáng',
  MealType.lunch => 'Trưa',
  MealType.dinner => 'Tối',
};

/// Tab "Thực đơn tuần": Thứ 2 → Chủ nhật, 3 bữa mỗi ngày.
class WeekPlanTab extends ConsumerWidget {
  const WeekPlanTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monday = ref.watch(weekStartProvider);
    final entries = ref.watch(weekEntriesProvider);
    final library = ref.watch(libraryByIdProvider);
    final notifier = ref.read(weekStartProvider.notifier);
    final sunday = addDays(monday, 6);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Tuần trước',
                onPressed: () => notifier.shift(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: TextButton(
                  onPressed: notifier.today,
                  child: Text(
                    'Tuần ${shortDate(monday)} - ${shortDate(sunday)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tuần sau',
                onPressed: () => notifier.shift(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => showAiPlanSheet(context),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('AI xếp thực đơn'),
            ),
          ),
        ),
        Expanded(
          child: entries.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: 'Không tải được thực đơn.',
              onRetry: () => ref.invalidate(weekEntriesProvider),
            ),
            data: (list) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                for (final day in weekDays(monday))
                  _DayCard(
                    day: day,
                    entries: [
                      for (final e in list)
                        if (e.date == dateKey(day)) e,
                    ],
                    library: library.value ?? const {},
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DayCard extends ConsumerWidget {
  const _DayCard({
    required this.day,
    required this.entries,
    required this.library,
  });

  final DateTime day;
  final List<MealPlanEntry> entries;
  final Map<String, Recipe> library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(clockProvider).now();
    final isToday = dateKey(day) == dateKey(today);
    final theme = Theme.of(context);
    return Card(
      color: isToday ? theme.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${weekdayLabel(day)} ${shortDate(day)}${isToday ? ' (hôm nay)' : ''}',
              style: theme.textTheme.titleMedium,
            ),
            for (final m in _meals)
              _MealRow(
                day: day,
                meal: m,
                entries: [
                  for (final e in entries)
                    if (e.meal == m) e,
                ],
                library: library,
              ),
          ],
        ),
      ),
    );
  }
}

class _MealRow extends ConsumerWidget {
  const _MealRow({
    required this.day,
    required this.meal,
    required this.entries,
    required this.library,
  });

  final DateTime day;
  final MealType meal;
  final List<MealPlanEntry> entries;
  final Map<String, Recipe> library;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final recipe = await showRecipePicker(context);
    if (recipe == null) return;
    await addToPlan(ref, date: day, meal: meal, recipeId: recipe.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _mealTitle(meal),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in entries)
                  _EntryTile(entry: e, recipe: library[e.recipeId]),
                if (entries.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Chưa có món',
                      style: TextStyle(color: Colors.black45),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Thêm món ${meal.label} ${weekdayLabel(day)}',
            onPressed: () => _add(context, ref),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends ConsumerWidget {
  const _EntryTile({required this.entry, required this.recipe});

  final MealPlanEntry entry;

  /// null = món đã bị xoá khỏi thư viện.
  final Recipe? recipe;

  Future<void> _setServings(WidgetRef ref, int value) async {
    await ref.read(mealPlanRepositoryProvider).updateServings(entry.id, value);
    ref.read(planRevisionProvider.notifier).bump();
  }

  Future<void> _delete(WidgetRef ref) async {
    await ref.read(mealPlanRepositoryProvider).delete(entry.id);
    ref.read(planRevisionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = recipe;
    final conflicts = r == null
        ? const <String>[]
        : findAllergenConflicts(r, ref.watch(familyProfileProvider));
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: r == null
                ? null
                : () => context.push(
                    '/recipes/${entry.recipeId}?servings=${entry.servings}',
                  ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  if (conflicts.isNotEmpty)
                    Tooltip(
                      message:
                          'Có nguyên liệu cần tránh: ${conflicts.join(', ')}',
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      r?.title ?? 'Món không còn trong thư viện',
                      style: TextStyle(
                        fontStyle: r == null ? FontStyle.italic : null,
                        color: r == null ? Colors.black54 : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        PopupMenuButton<int>(
          tooltip: 'Số người: ${entry.servings}',
          onSelected: (v) => v == 0 ? _delete(ref) : _setServings(ref, v),
          itemBuilder: (_) => [
            for (var n = 1; n <= 12; n++)
              PopupMenuItem(
                value: n,
                child: Text('$n người${n == entry.servings ? ' ✓' : ''}'),
              ),
            const PopupMenuDivider(),
            const PopupMenuItem(value: 0, child: Text('Xoá khỏi thực đơn')),
          ],
          child: Chip(
            avatar: const Icon(Icons.people_outline, size: 16),
            label: Text('${entry.servings}'),
            visualDensity: VisualDensity.compact,
          ),
        ),
        IconButton(
          tooltip: 'Xoá khỏi thực đơn',
          visualDensity: VisualDensity.compact,
          onPressed: () => _delete(ref),
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    );
  }
}
