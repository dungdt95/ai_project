import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/recipe_repository.dart';
import '../../models/recipe.dart';
import '../recipes/recipe_labels.dart';
import '../shared_states.dart';

/// Chọn một món trong thư viện (tìm theo tên/nguyên liệu như Khám phá). Trả [Recipe] hoặc null.
Future<Recipe?> showRecipePicker(BuildContext context) =>
    showModalBottomSheet<Recipe>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _RecipePicker(),
    );

class _RecipePicker extends ConsumerStatefulWidget {
  const _RecipePicker();

  @override
  ConsumerState<_RecipePicker> createState() => _RecipePickerState();
}

class _RecipePickerState extends ConsumerState<_RecipePicker> {
  String _text = '';

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(recipeListProvider(RecipeQuery(text: _text)));
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: const InputDecoration(
                hintText: 'Tìm món hoặc nguyên liệu',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _text = v),
            ),
          ),
          Expanded(
            child: result.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                message: 'Không tải được danh sách món.',
                onRetry: () => ref.invalidate(recipeListProvider),
              ),
              data: (recipes) {
                if (recipes.isEmpty) {
                  return const EmptyView(
                    message: 'Không tìm thấy món phù hợp.',
                  );
                }
                return ListView.builder(
                  itemCount: recipes.length,
                  itemBuilder: (_, i) {
                    final r = recipes[i];
                    return ListTile(
                      title: Text(r.title),
                      subtitle: Text(
                        '${categoryLabel(r.category)} · ${formatMinutes(r.totalMinutes)}',
                      ),
                      onTap: () => Navigator.of(context).pop(r),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
