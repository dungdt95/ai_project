import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/quantity_format.dart';
import '../../data/providers.dart';
import '../../data/tip_providers.dart';
import '../../models/allergen_check.dart';
import '../../models/recipe.dart';
import '../../models/recipe_enums.dart';
import '../journal/journal_cards.dart';
import '../plan/add_to_plan_sheet.dart';
import '../shared_states.dart';
import 'recipe_labels.dart';

class RecipeDetailScreen extends ConsumerStatefulWidget {
  const RecipeDetailScreen({
    super.key,
    required this.recipeId,
    this.initialServings,
  });

  final String recipeId;
  final int? initialServings;

  @override
  ConsumerState<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends ConsumerState<RecipeDetailScreen> {
  static const int minServings = 1;
  static const int maxServings = 12;

  int? _servings;
  // Checklist chỉ tồn tại trong phiên xem, không lưu.
  final Set<int> _checked = {};

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(recipeByIdProvider(widget.recipeId));
    return async.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          message: 'Không đọc được công thức này.',
          onRetry: () => ref.invalidate(recipeByIdProvider(widget.recipeId)),
        ),
      ),
      data: (recipe) {
        if (recipe == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyView(
              message: 'Không tìm thấy món này.',
              icon: Icons.restaurant,
            ),
          );
        }
        final servings =
            (_servings ??
                    widget.initialServings ??
                    ref.watch(familyProfileProvider).defaultServings)
                .clamp(minServings, maxServings);
        return _buildDetail(context, recipe, servings);
      },
    );
  }

  /// Id món đã lưu từ bản nháp này (tránh lưu trùng khi bấm Lưu lần nữa).
  String? _savedId;

  Future<void> _saveDraft(Recipe draft, int servings) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      final id = _savedId ?? (await saveDraftRecipe(ref, draft)).id;
      _savedId = id;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Đã lưu vào Sổ tay món nhà')),
        );
      router.pushReplacement('/recipes/$id?servings=$servings');
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Không lưu được món. Hãy thử lại.')),
      );
    }
  }

  Widget _buildDetail(BuildContext context, Recipe recipe, int servings) {
    final theme = Theme.of(context);
    final isDraft = isDraftId(recipe.id);
    final conflicts = findAllergenConflicts(
      recipe,
      ref.watch(familyProfileProvider),
    );
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (!isDraft)
            IconButton(
              tooltip: 'Thêm vào thực đơn',
              onPressed: () => showAddToPlanSheet(
                context,
                recipeId: recipe.id,
                servings: servings,
              ),
              icon: const Icon(Icons.event_note_outlined),
            ),
          if (!isDraft)
            IconButton(
              tooltip: recipe.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
              onPressed: () =>
                  setRecipeFavorite(ref, recipe.id, !recipe.isFavorite),
              icon: Icon(
                recipe.isFavorite ? Icons.favorite : Icons.favorite_border,
                color: recipe.isFavorite ? Colors.red : null,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (conflicts.isNotEmpty) _AllergenBanner(names: conflicts),
          if (isDraft)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                recipe.source == RecipeSource.userCustom
                    ? 'Công thức do AI trích từ nội dung bạn đưa - hãy đối '
                          'chiếu với nguồn rồi bấm Lưu vào Sổ tay món nhà.'
                    : 'Bản nháp do AI soạn - chưa lưu vào Sổ tay món nhà.',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
          Text(
            recipe.title,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (recipe.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(recipe.description, style: theme.textTheme.bodyLarge),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: const Icon(Icons.timer_outlined, size: 18),
                label: Text(formatMinutes(recipe.totalMinutes)),
              ),
              Chip(label: Text(difficultyLabel(recipe.difficulty))),
              Chip(label: Text(categoryLabel(recipe.category))),
              Chip(label: Text(regionLabel(recipe.region))),
              Chip(label: Text(sourceLabel(recipe.source))),
            ],
          ),
          if (recipe.sourceUrl != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SelectableText(
                'Nguồn: ${recipe.sourceUrl}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (!isDraft) LastCookedCard(recipeId: recipe.id),
          const SizedBox(height: 16),
          _ServingsStepper(
            servings: servings,
            canDecrease: servings > minServings,
            canIncrease: servings < maxServings,
            onChanged: (v) => setState(() => _servings = v),
          ),
          const SizedBox(height: 8),
          Text('Nguyên liệu', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          for (var i = 0; i < recipe.ingredients.length; i++)
            _ingredientTile(recipe, recipe.ingredients[i], i, servings),
          const SizedBox(height: 16),
          Text('Các bước thực hiện', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final s in recipe.steps) _stepTile(theme, s),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              if (isDraft) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                    ),
                    onPressed: () => _saveDraft(recipe, servings),
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('Lưu'),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                  ),
                  onPressed: () =>
                      context.push('/cook/${recipe.id}?servings=$servings'),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Bắt đầu nấu'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ingredientTile(
    Recipe recipe,
    Ingredient ing,
    int index,
    int servings,
  ) {
    final qty = scaleQuantity(
      quantity: ing.quantity,
      unit: ing.unit,
      servings: servings,
      baseServings: recipe.baseServings,
    );
    final checked = _checked.contains(index);
    // Mục thay thế trong thư viện mẹo (chưa nạp xong thì không hiện 🔄).
    final sub = ref.watch(tipContentProvider).value?.substituteFor(ing.name);
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: checked,
      onChanged: (v) => setState(
        () => v == true ? _checked.add(index) : _checked.remove(index),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              '${ing.name}${ing.isOptional ? ' (tuỳ chọn)' : ''}',
              style: TextStyle(
                fontSize: 17,
                decoration: checked ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          if (sub != null)
            IconButton(
              tooltip: 'Xem nguyên liệu thay thế',
              visualDensity: VisualDensity.compact,
              onPressed: () => context.push('/tips/${sub.id}'),
              icon: const Text('🔄', style: TextStyle(fontSize: 18)),
            ),
        ],
      ),
      subtitle: ing.substituteHint == null
          ? null
          : Text('Thay thế: ${ing.substituteHint}'),
      secondary: Text(
        formatQuantity(qty, ing.unit),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _stepTile(ThemeData theme, RecipeStep s) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 14, child: Text('${s.order}')),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (s.title.isNotEmpty)
                  Text(s.title, style: theme.textTheme.titleMedium),
                Text(s.instruction, style: theme.textTheme.bodyLarge),
                if (s.durationSeconds > 0)
                  Text(
                    '⏱ ${formatMinutes((s.durationSeconds / 60).ceil())}',
                    style: theme.textTheme.bodyMedium,
                  ),
                if (s.tip != null)
                  Text(
                    'Mẹo: ${s.tip}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ServingsStepper extends StatelessWidget {
  const _ServingsStepper({
    required this.servings,
    required this.canDecrease,
    required this.canIncrease,
    required this.onChanged,
  });

  final int servings;
  final bool canDecrease;
  final bool canIncrease;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            const Icon(Icons.people_outline),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Số người ăn',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Giảm',
              onPressed: canDecrease ? () => onChanged(servings - 1) : null,
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 48,
              child: Text(
                '$servings',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Tăng',
              onPressed: canIncrease ? () => onChanged(servings + 1) : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cảnh báo đỏ khi công thức chứa nguyên liệu dị ứng / không ăn trong hồ sơ.
class _AllergenBanner extends StatelessWidget {
  const _AllergenBanner({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: scheme.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Cảnh báo: món này có nguyên liệu trong danh sách dị ứng / '
                'không ăn của gia đình: ${names.join(', ')}. '
                'Hãy thay thế hoặc bỏ trước khi nấu.',
                style: TextStyle(
                  color: scheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
