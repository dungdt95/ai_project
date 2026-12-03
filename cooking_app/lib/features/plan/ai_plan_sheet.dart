import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/utils/meal_time.dart';
import '../../core/utils/pantry_logic.dart';
import '../../core/utils/week_dates.dart';
import '../../data/pantry_providers.dart';
import '../../data/plan_providers.dart';
import '../../data/providers.dart';
import '../../data/recipe_repository.dart';
import '../../models/allergen_check.dart';
import '../../models/meal_plan_ai.dart';
import '../shared_states.dart';

Future<void> showAiPlanSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AiPlanSheet(),
    );

class _AiPlanSheet extends ConsumerStatefulWidget {
  const _AiPlanSheet();

  @override
  ConsumerState<_AiPlanSheet> createState() => _AiPlanSheetState();
}

class _AiPlanSheetState extends ConsumerState<_AiPlanSheet> {
  static const _dayChoices = [3, 5, 7, 10, 14];

  final _note = TextEditingController();
  int _days = 7;
  final Set<MealType> _meals = {MealType.lunch, MealType.dinner};
  bool _loading = false;
  String? _error;
  bool _needKey = false;
  MealPlanFilterResult? _result;

  // Khoảng đã dùng để xếp (chốt lúc bấm nút, không đổi khi người dùng xoay chip).
  late DateTime _start;
  late int _usedDays;
  late Set<MealType> _usedMeals;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final now = ref.read(clockProvider).now();
    _start = DateTime(now.year, now.month, now.day);
    _usedDays = _days;
    _usedMeals = {..._meals};
    setState(() {
      _loading = true;
      _error = null;
      _needKey = false;
      _result = null;
    });
    try {
      final pantry = ref.read(pantryItemsProvider).value ?? const [];
      final library = await ref
          .read(recipeRepositoryProvider)
          .query(const RecipeQuery());
      final result = await ref
          .read(recipeAiServiceProvider)
          .planMeals(
            library: library,
            start: _start,
            days: _usedDays,
            meals: _usedMeals,
            note: _note.text,
            profile: ref.read(familyProfileProvider),
            pantryNames: [for (final p in pantry) p.name],
            expiringNames: [
              for (final p in pantry)
                if (expiryStatus(p.expiresAtMs, now) == ExpiryStatus.soon)
                  p.name,
            ],
          );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _result = result;
      });
    } on MissingApiKeyException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _needKey = true;
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Không xếp được thực đơn. Hãy thử lại.';
      });
    }
  }

  Future<void> _apply(ApplyMode mode) async {
    final result = _result;
    if (result == null) return;
    if (mode == ApplyMode.overwrite) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ghi đè thực đơn?'),
          content: Text(
            'Các món đang có ở ${_usedMeals.length} bữa đã chọn trong '
            '$_usedDays ngày (từ ${shortDate(_start)}) sẽ bị xoá và thay bằng '
            'thực đơn AI.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ghi đè'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final n = await applyAiPlan(
        ref,
        result: result,
        start: _start,
        days: _usedDays,
        meals: _usedMeals,
        mode: mode,
      );
      nav.pop();
      messenger.showSnackBar(
        SnackBar(content: Text('Đã thêm $n món vào thực đơn')),
      );
    } on Object {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Không áp dụng được thực đơn. Hãy thử lại.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_needKey) {
      body = NeedKeyView(
        message: 'Cần Gemini API Key để AI xếp thực đơn',
        onOpenSettings: () {
          Navigator.of(context).pop();
          context.push('/settings');
        },
      );
    } else if (_loading) {
      body = const LoadingView(message: 'AI đang xếp thực đơn…');
    } else if (_result != null) {
      body = _preview(context, _result!);
    } else {
      body = _form(context);
    }
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: body,
      ),
    );
  }

  Widget _form(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('AI xếp thực đơn', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      const Text(
        'AI chỉ chọn món có sẵn trong thư viện của bạn. Bạn sẽ xem trước rồi '
        'mới áp dụng.',
      ),
      const SizedBox(height: 16),
      const Text('Số ngày (từ hôm nay)'),
      Wrap(
        spacing: 8,
        children: [
          for (final d in _dayChoices)
            ChoiceChip(
              label: Text('$d ngày'),
              selected: _days == d,
              onSelected: (_) => setState(() => _days = d),
            ),
        ],
      ),
      const SizedBox(height: 12),
      const Text('Các bữa cần xếp'),
      Wrap(
        spacing: 8,
        children: [
          for (final m in MealType.values)
            FilterChip(
              label: Text(switch (m) {
                MealType.breakfast => 'Sáng',
                MealType.lunch => 'Trưa',
                MealType.dinner => 'Tối',
              }),
              selected: _meals.contains(m),
              onSelected: (v) =>
                  setState(() => v ? _meals.add(m) : _meals.remove(m)),
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        maxLength: 200,
        decoration: const InputDecoration(
          labelText: 'Ghi chú (tuỳ chọn)',
          hintText: 'Ví dụ: ít dầu mỡ, ưu tiên cá',
          border: OutlineInputBorder(),
        ),
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: _meals.isEmpty ? null : _run,
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Xếp thực đơn'),
      ),
    ],
  );

  Widget _preview(BuildContext context, MealPlanFilterResult result) {
    final profile = ref.watch(familyProfileProvider);
    final days = <String>[];
    for (final p in result.picks) {
      if (!days.contains(p.date)) days.add(p.date);
    }
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Xem trước thực đơn',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                'Đã xếp ${result.filledSlots}/${result.expectedSlots} bữa'
                '${result.dropped > 0 ? ' · bỏ ${result.dropped} gợi ý không hợp lệ' : ''}.',
              ),
              for (final d in days) ...[
                const SizedBox(height: 12),
                Text(
                  '${weekdayLabel(parseDateKey(d) ?? _start)} '
                  '${shortDate(parseDateKey(d) ?? _start)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final p in result.picks.where((p) => p.date == d))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Text(p.meal.label.replaceFirst('bữa ', '')),
                    title: Text(p.recipe.title),
                    subtitle: p.reason.isEmpty ? null : Text(p.reason),
                    trailing: findAllergenConflicts(p.recipe, profile).isEmpty
                        ? null
                        : Icon(
                            Icons.warning_amber_rounded,
                            color: Theme.of(context).colorScheme.error,
                          ),
                  ),
              ],
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => _apply(ApplyMode.fillEmpty),
                  child: const Text('Áp dụng: thay các ô trống'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => _apply(ApplyMode.overwrite),
                  child: const Text('Áp dụng: ghi đè khoảng đã chọn'),
                ),
                TextButton(
                  onPressed: () => setState(() => _result = null),
                  child: const Text('Làm lại'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
