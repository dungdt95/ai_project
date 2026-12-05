import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/providers.dart';
import '../../models/category.dart';
import '../home/home_providers.dart';
import '../shared/category_icons.dart';
import '../shared/error_view.dart';

/// Chọn danh mục → tạo hồ sơ + lượt kiểm tra nháp → sang màn chụp.
class CategoryPickerScreen extends ConsumerStatefulWidget {
  const CategoryPickerScreen({super.key});

  @override
  ConsumerState<CategoryPickerScreen> createState() =>
      _CategoryPickerScreenState();
}

class _CategoryPickerScreenState extends ConsumerState<CategoryPickerScreen> {
  bool _creating = false;

  Future<void> _choose(Category category) async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final draft = await ref
          .read(itemRepositoryProvider)
          .createDraft(category.id);
      ref.invalidate(itemListProvider);
      if (!mounted) return;
      context.pushReplacement(AppRoutes.capture(draft.check.id));
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyError(
              e,
              fallback: 'Không tạo được hồ sơ mới. Hãy thử lại.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(categoryCatalogProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn danh mục')),
      body: catalog.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: friendlyError(
            e,
            fallback: 'Không đọc được danh sách danh mục.',
          ),
          onRetry: () => ref.invalidate(categoryCatalogProvider),
        ),
        data: (data) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Bạn muốn kiểm tra điều gì?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            for (final c in data.categories)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _CategoryCard(
                  category: c,
                  enabled: !_creating,
                  onTap: () => _choose(c),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.enabled,
    required this.onTap,
  });

  final Category category;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('category_${category.id}'),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: scheme.primaryContainer,
                child: Icon(
                  categoryIcon(category.icon),
                  size: 30,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(category.name, style: theme.textTheme.titleMedium),
                    if (category.description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        category.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
