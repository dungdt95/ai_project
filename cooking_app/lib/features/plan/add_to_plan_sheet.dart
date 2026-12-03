import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/meal_time.dart';
import '../../core/utils/week_dates.dart';
import '../../data/plan_providers.dart';
import '../../data/providers.dart';

/// "Thêm vào thực đơn" từ Chi tiết món: chọn ngày + bữa (+ số người).
Future<void> showAddToPlanSheet(
  BuildContext context, {
  required String recipeId,
  required int servings,
}) async {
  final added = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AddToPlanSheet(recipeId: recipeId, servings: servings),
  );
  if (added == true && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Đã thêm vào thực đơn')));
  }
}

class _AddToPlanSheet extends ConsumerStatefulWidget {
  const _AddToPlanSheet({required this.recipeId, required this.servings});

  final String recipeId;
  final int servings;

  @override
  ConsumerState<_AddToPlanSheet> createState() => _AddToPlanSheetState();
}

class _AddToPlanSheetState extends ConsumerState<_AddToPlanSheet> {
  static const _daysAhead = 14;

  late DateTime _date;
  late MealType _meal;
  late int _servings;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider).now();
    _date = DateTime(now.year, now.month, now.day);
    _meal = mealForHour(now.hour);
    _servings = widget.servings;
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await addToPlan(
        ref,
        date: _date,
        meal: _meal,
        recipeId: widget.recipeId,
        servings: _servings,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thêm được vào thực đơn.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.read(clockProvider).now();
    final first = DateTime(today.year, today.month, today.day);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Thêm vào thực đơn',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const Text('Ngày'),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (var i = 0; i < _daysAhead; i++)
                  ChoiceChip(
                    label: Text(
                      '${i == 0 ? 'Hôm nay' : weekdayLabel(addDays(first, i))} '
                      '${shortDate(addDays(first, i))}',
                    ),
                    selected: dateKey(_date) == dateKey(addDays(first, i)),
                    onSelected: (_) =>
                        setState(() => _date = addDays(first, i)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Bữa'),
            const SizedBox(height: 4),
            SegmentedButton<MealType>(
              segments: const [
                ButtonSegment(value: MealType.breakfast, label: Text('Sáng')),
                ButtonSegment(value: MealType.lunch, label: Text('Trưa')),
                ButtonSegment(value: MealType.dinner, label: Text('Tối')),
              ],
              selected: {_meal},
              onSelectionChanged: (s) => setState(() => _meal = s.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text('Số người ăn')),
                IconButton.filledTonal(
                  tooltip: 'Giảm',
                  onPressed: _servings > 1
                      ? () => setState(() => _servings--)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                SizedBox(
                  width: 40,
                  child: Text('$_servings', textAlign: TextAlign.center),
                ),
                IconButton.filledTonal(
                  tooltip: 'Tăng',
                  onPressed: _servings < 12
                      ? () => setState(() => _servings++)
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: _saving ? null : _submit,
              child: const Text('Thêm'),
            ),
          ],
        ),
      ),
    );
  }
}
