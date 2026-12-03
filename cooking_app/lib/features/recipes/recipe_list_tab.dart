import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/recipe_repository.dart';
import '../../models/recipe_enums.dart';
import '../shared_states.dart';
import 'explore_controller.dart';
import 'recipe_card.dart';
import 'recipe_labels.dart';

/// Tab con "Món ăn" của Khám phá: tìm, lọc và danh sách món.
class RecipeListTab extends ConsumerWidget {
  const RecipeListTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(exploreQueryProvider);
    final controller = ref.read(exploreQueryProvider.notifier);
    final result = ref.watch(recipeListProvider(query));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Tìm món hoặc nguyên liệu (vd: ca kho, trung)',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            onChanged: (v) => controller.update((q) => q.copyWith(text: v)),
          ),
        ),
        _FilterBar(query: query, onChange: controller.update),
        Expanded(
          child: result.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: 'Không tải được danh sách món.',
              onRetry: () => ref.invalidate(recipeListProvider(query)),
            ),
            data: (recipes) {
              if (recipes.isEmpty) {
                return EmptyView(
                  message: query.isEmpty
                      ? 'Chưa có món nào trong kho.'
                      : 'Không tìm thấy món phù hợp.\nThử bỏ bớt bộ lọc.',
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: recipes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final r = recipes[i];
                  return RecipeCard(
                    recipe: r,
                    onFavorite: () =>
                        setRecipeFavorite(ref, r.id, !r.isFavorite),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.query, required this.onChange});

  final RecipeQuery query;
  final void Function(RecipeQuery Function(RecipeQuery)) onChange;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[
      FilterChip(
        avatar: const Icon(Icons.favorite, size: 18),
        label: const Text('Yêu thích'),
        selected: query.favoritesOnly,
        onSelected: (v) => onChange((q) => q.copyWith(favoritesOnly: v)),
      ),
      for (final m in const [15, 30, 60])
        FilterChip(
          label: Text('≤ $m phút'),
          selected: query.maxMinutes == m,
          onSelected: (v) =>
              onChange((q) => q.copyWith(maxMinutes: v ? m : null)),
        ),
      for (final d in Difficulty.values)
        FilterChip(
          label: Text(difficultyLabel(d)),
          selected: query.difficulty == d,
          onSelected: (v) =>
              onChange((q) => q.copyWith(difficulty: v ? d : null)),
        ),
      for (final s in RecipeSource.values)
        FilterChip(
          label: Text(sourceLabel(s)),
          selected: query.source == s,
          onSelected: (v) => onChange((q) => q.copyWith(source: v ? s : null)),
        ),
    ];
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => Center(child: chips[i]),
      ),
    );
  }
}
