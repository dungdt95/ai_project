import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../data/models/category.dart';
import '../../../data/repositories/category_repository.dart';

final _catRepo = CategoryRepository();
final categoriesProvider = FutureProvider<List<Category>>((ref) {
  ref.watch(dataVersionProvider);
  return _catRepo.getAll();
});

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(categoriesProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Danh mục'),
          bottom: const TabBar(tabs: [Tab(text: 'Chi tiêu'), Tab(text: 'Thu nhập')]),
        ),
        body: asyncData.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) {
            debugPrint('Tải danh mục lỗi: ${e.runtimeType}');
            return const Center(child: Text('Không tải được danh mục'));
          },
          data: (cats) {
            final expense = cats.where((c) => c.type == 'expense').toList();
            final income = cats.where((c) => c.type == 'income').toList();
            return TabBarView(children: [
              _CatList(cats: expense),
              _CatList(cats: income),
            ]);
          },
        ),
        floatingActionButton: FloatingActionButton(
          heroTag: 'fab_categories',
          onPressed: () async {
            final added = await showDialog<bool>(
              context: context,
              builder: (_) => const _AddCategoryDialog(),
            );
            if (added == true && context.mounted) bumpDataVersion(ref);
          },
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog();

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final _nameCtrl = TextEditingController();
  String _type = 'expense';

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    await _catRepo.insert(Category(
      name: name,
      type: _type,
      icon: 'category',
      color: '#9E9E9E',
    ));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm danh mục'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'expense', label: Text('Chi tiêu')),
              ButtonSegment(value: 'income', label: Text('Thu nhập')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Tên danh mục', border: OutlineInputBorder()),
            autofocus: true,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(onPressed: _submit, child: const Text('Thêm')),
      ],
    );
  }
}

class _CatList extends ConsumerWidget {
  final List<Category> cats;
  const _CatList({required this.cats});

  Future<void> _delete(BuildContext context, WidgetRef ref, Category c) async {
    final ok = await showConfirmDialog(context,
        title: 'Xóa danh mục', content: 'Xóa danh mục "${c.name}"?');
    if (!ok) return;
    final used = await _catRepo.deleteIfUnused(c.id!);
    if (!context.mounted) return;
    if (used > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Danh mục đang được dùng ở $used giao dịch/định kỳ, không thể xóa')));
      return;
    }
    bumpDataVersion(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView.builder(
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: cats.length,
        itemBuilder: (_, i) {
          final c = cats[i];
          final color = AppColors.categoryColors[i % AppColors.categoryColors.length];
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.2),
              child: Icon(Icons.category, color: color),
            ),
            title: Text(c.name),
            subtitle: c.isDefault ? const Text('Mặc định', style: TextStyle(fontSize: 11)) : null,
            trailing: c.isDefault
                ? null
                : IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _delete(context, ref, c),
                  ),
          );
        },
      );
}
