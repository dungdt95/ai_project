import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../models/recipe.dart';
import 'recipe_labels.dart';

/// Thẻ món; không có ảnh nên dùng icon + màu theo nhóm món.
class RecipeCard extends StatelessWidget {
  const RecipeCard({
    super.key,
    required this.recipe,
    this.onFavorite,
    this.compact = false,
  });

  final Recipe recipe;
  final VoidCallback? onFavorite;

  /// Dạng gọn (rộng cố định) cho danh sách cuộn ngang ở Home.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = categoryColor(recipe.category);
    final card = Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/recipes/${recipe.id}'),
        child: compact ? _compactBody(theme, color) : _rowBody(theme, color),
      ),
    );
    return compact ? SizedBox(width: 180, child: card) : card;
  }

  Widget _compactBody(ThemeData theme, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 84,
          color: color.withValues(alpha: 0.15),
          alignment: Alignment.center,
          child: Icon(categoryIcon(recipe.category), size: 40, color: color),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                recipe.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '${formatMinutes(recipe.totalMinutes)} · ${difficultyLabel(recipe.difficulty)}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rowBody(ThemeData theme, Color color) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(categoryIcon(recipe.category), color: color, size: 30),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(recipe.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  '${categoryLabel(recipe.category)} · ${formatMinutes(recipe.totalMinutes)} · '
                  '${difficultyLabel(recipe.difficulty)}',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          if (onFavorite != null)
            IconButton(
              tooltip: recipe.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
              onPressed: onFavorite,
              icon: Icon(
                recipe.isFavorite ? Icons.favorite : Icons.favorite_border,
                color: recipe.isFavorite ? Colors.red : null,
              ),
            ),
        ],
      ),
    );
  }
}
