import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/image_service.dart';
import '../../data/pantry_providers.dart';
import '../../data/providers.dart';
import '../../models/scan_result.dart';
import '../recipes/recipe_labels.dart';
import '../shared_states.dart';
import 'scan_controller.dart';

/// Tab Quét AI: ảnh nguyên liệu → chips → gợi ý món → công thức nháp.
class ScanScreen extends ConsumerWidget {
  const ScanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref.watch(apiKeyStatusProvider);
    final state = ref.watch(scanControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quét AI'),
        actions: [
          if (state.ingredients.isNotEmpty || state.suggestions.isNotEmpty)
            IconButton(
              tooltip: 'Làm lại từ đầu',
              icon: const Icon(Icons.restart_alt),
              onPressed: state.busy
                  ? null
                  : () => ref.read(scanControllerProvider.notifier).reset(),
            ),
        ],
      ),
      body: key.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Không đọc được trạng thái API Key.',
          onRetry: () => ref.invalidate(apiKeyStatusProvider),
        ),
        data: (hasKey) {
          if (!hasKey) {
            return NeedKeyView(onOpenSettings: () => context.push('/settings'));
          }
          return switch (state.phase) {
            ScanPhase.analyzing => const LoadingView(
              message: 'Đang nhận diện…',
            ),
            ScanPhase.generating => const LoadingView(
              message: 'Đang soạn công thức…',
            ),
            _ => _ScanBody(state: state),
          };
        },
      ),
    );
  }
}

class _ScanBody extends ConsumerStatefulWidget {
  const _ScanBody({required this.state});
  final ScanState state;

  @override
  ConsumerState<_ScanBody> createState() => _ScanBodyState();
}

class _ScanBodyState extends ConsumerState<_ScanBody> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _add() {
    ref.read(scanControllerProvider.notifier).addIngredient(_input.text);
    _input.clear();
  }

  Future<void> _saveToPantry() async {
    final names = ref.read(scanControllerProvider).ingredients;
    final result = await ref.read(pantryItemsProvider.notifier).addNames(names);
    if (!mounted) return;
    final skipped = result.skipped > 0
        ? ' (bỏ qua ${result.skipped} món đã có)'
        : '';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Đã lưu ${result.added} nguyên liệu vào tủ lạnh$skipped',
          ),
        ),
      );
  }

  Future<void> _generate(DishSuggestion dish) async {
    final ctrl = ref.read(scanControllerProvider.notifier);
    final servings = ctrl.servings;
    final recipe = await ctrl.generate(dish);
    if (recipe != null && mounted) {
      context.push('/recipes/${recipe.id}?servings=$servings');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final ctrl = ref.read(scanControllerProvider.notifier);
    final theme = Theme.of(context);
    final servings =
        s.servings ?? ref.watch(familyProfileProvider).defaultServings;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (s.needKey)
          Card(
            color: theme.colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.key),
              title: const Text('Chưa có API Key hợp lệ'),
              trailing: TextButton(
                onPressed: () => context.push('/settings'),
                child: const Text('Nhập key'),
              ),
            ),
          ),
        if (s.error != null)
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(s.error!, style: theme.textTheme.bodyLarge),
            ),
          ),
        if (s.ingredients.isEmpty && s.suggestions.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Chụp ảnh tủ lạnh hoặc nguyên liệu, AI sẽ nhận diện và gợi ý món.',
              style: theme.textTheme.bodyLarge,
            ),
          ),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: () => ctrl.pickAndAnalyze(ImageSourceKind.camera),
                icon: const Icon(Icons.photo_camera),
                label: const Text('Chụp ảnh'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: () => ctrl.pickAndAnalyze(ImageSourceKind.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('Thư viện'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('Tối đa 4 ảnh mỗi lần.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Nguyên liệu đang có',
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (s.ingredients.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _saveToPantry,
                icon: const Icon(Icons.kitchen_outlined),
                label: const Text('Lưu vào tủ lạnh'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _add(),
                decoration: const InputDecoration(
                  hintText: 'Thêm nguyên liệu (ví dụ: trứng)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            IconButton.filled(
              tooltip: 'Thêm',
              onPressed: _add,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (s.ingredients.isEmpty)
          Text('Chưa có nguyên liệu nào.', style: theme.textTheme.bodyMedium)
        else
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final i in s.ingredients)
                InputChip(
                  label: Text(i),
                  onDeleted: () => ctrl.removeIngredient(i),
                ),
            ],
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            for (final o in QuickOption.values)
              FilterChip(
                label: Text(o.label),
                selected: s.options.contains(o),
                onSelected: (_) => ctrl.toggleOption(o),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.people_outline),
            const SizedBox(width: 8),
            const Expanded(child: Text('Nấu cho')),
            IconButton.filledTonal(
              tooltip: 'Giảm',
              onPressed: servings > 1
                  ? () => ctrl.setServings(servings - 1)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$servings',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Tăng',
              onPressed: servings < 12
                  ? () => ctrl.setServings(servings + 1)
                  : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: s.ingredients.isEmpty ? null : ctrl.resuggest,
          icon: const Icon(Icons.auto_awesome),
          label: Text(s.suggestions.isEmpty ? 'Gợi ý món' : 'Gợi ý lại'),
        ),
        if (s.suggestions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Món gợi ý', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          for (final d in s.suggestions)
            Card(
              child: ListTile(
                title: Text(d.name, style: theme.textTheme.titleMedium),
                subtitle: Text(
                  '${d.reason}\n${formatMinutes(d.totalMinutes)} · ${difficultyLabel(d.difficulty)}',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _generate(d),
              ),
            ),
        ] else if (s.phase == ScanPhase.review && s.error == null) ...[
          const SizedBox(height: 16),
          const EmptyView(
            message:
                'Chưa có món gợi ý. Thử thêm nguyên liệu rồi bấm "Gợi ý món".',
            icon: Icons.restaurant_menu,
          ),
        ],
      ],
    );
  }
}
