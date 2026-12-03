import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/pantry_providers.dart';
import '../../models/pantry_ranking.dart';
import '../scan_ai/scan_controller.dart';
import '../shared_states.dart';

/// Gợi ý món nấu được từ tủ lạnh (offline) + nút hỏi AI.
class PantrySuggestionsTab extends ConsumerWidget {
  const PantrySuggestionsTab({super.key});

  Future<void> _askAi(BuildContext context, WidgetRef ref) async {
    final pantry = ref.read(pantryItemsProvider).value ?? const [];
    if (pantry.isEmpty) return;
    final ctrl = ref.read(scanControllerProvider.notifier)..reset();
    context.push('/scan');
    // Không ảnh: chỉ gửi danh sách nguyên liệu trong tủ (analyzeIngredients, images rỗng).
    await ctrl.startFromText([for (final i in pantry) i.name]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pantry = ref.watch(pantryItemsProvider);
    final suggestions = ref.watch(pantrySuggestionsProvider);
    final hasItems = pantry.value?.isNotEmpty ?? false;
    return suggestions.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: 'Không tính được gợi ý món.',
        onRetry: () => ref.invalidate(pantrySuggestionsProvider),
      ),
      data: (list) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!hasItems)
            const EmptyView(
              message: 'Hãy thêm đồ vào tủ lạnh để xem gợi ý món.',
              icon: Icons.kitchen_outlined,
            )
          else if (list.isEmpty)
            const EmptyView(
              message:
                  'Chưa có món nào dùng được từ ít nhất nửa số nguyên liệu '
                  'chính trong tủ.',
              icon: Icons.restaurant_menu,
            )
          else
            for (final s in list) _SuggestionCard(s: s),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: hasItems ? () => _askAi(context, ref) : null,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Hỏi AI gợi ý thêm'),
          ),
        ],
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.s});

  final PantrySuggestion s;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(s.recipe.title),
      subtitle: Text(
        s.usesExpiring ? '${s.summary}\nDùng đồ sắp hết hạn' : s.summary,
      ),
      isThreeLine: s.usesExpiring,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/recipes/${s.recipe.id}'),
    ),
  );
}
