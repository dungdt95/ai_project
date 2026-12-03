import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../models/family_profile.dart';
import '../../models/recipe_enums.dart';
import '../recipes/recipe_labels.dart';

/// Hồ sơ khẩu vị gia đình (PLAN §3.5): chỉnh rồi bấm "Lưu hồ sơ".
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late FamilyProfile _p;
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    _p = ref.read(familyProfileProvider);
    _note = TextEditingController(text: _p.dietNote);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final profile = _p.copyWith(dietNote: _note.text.trim());
    await ref.read(familyProfileProvider.notifier).update(profile);
    if (!mounted) return;
    setState(() => _p = profile);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Đã lưu hồ sơ gia đình')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hồ sơ gia đình'),
        actions: [
          IconButton(
            tooltip: 'Cài đặt AI',
            icon: const Icon(Icons.settings),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'AI sẽ dựa vào hồ sơ này để gợi ý món phù hợp và tránh nguyên liệu '
            'gia đình không ăn được.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 8),
          const _ShortcutCard(),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.people_outline),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Số người ăn mặc định',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Giảm',
                    onPressed: _p.defaultServings > FamilyProfile.minServings
                        ? () => setState(
                            () => _p = _p.copyWith(
                              defaultServings: _p.defaultServings - 1,
                            ),
                          )
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${_p.defaultServings}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Tăng',
                    onPressed: _p.defaultServings < FamilyProfile.maxServings
                        ? () => setState(
                            () => _p = _p.copyWith(
                              defaultServings: _p.defaultServings + 1,
                            ),
                          )
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<RecipeRegion>(
            initialValue: _p.region,
            decoration: const InputDecoration(
              labelText: 'Khẩu vị vùng miền',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final r in RecipeRegion.values)
                DropdownMenuItem(value: r, child: Text(regionLabel(r))),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _p = _p.copyWith(region: v));
            },
          ),
          const SizedBox(height: 16),
          _TagEditor(
            title: 'Dị ứng',
            hint: 'Ví dụ: tôm, đậu phộng',
            values: _p.allergies,
            onChanged: (v) => setState(() => _p = _p.copyWith(allergies: v)),
          ),
          const SizedBox(height: 16),
          _TagEditor(
            title: 'Không ăn',
            hint: 'Ví dụ: hành, nội tạng',
            values: _p.dislikes,
            onChanged: (v) => setState(() => _p = _p.copyWith(dislikes: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Có trẻ nhỏ'),
            value: _p.hasKids,
            onChanged: (v) => setState(() => _p = _p.copyWith(hasKids: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Có người lớn tuổi'),
            value: _p.hasElderly,
            onChanged: (v) => setState(() => _p = _p.copyWith(hasElderly: v)),
          ),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Ghi chú ăn uống (tuỳ chọn)',
              hintText: 'Ví dụ: ăn nhạt, ít đường',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Lưu hồ sơ'),
          ),
        ],
      ),
    );
  }
}

/// Lối tắt gọn: Nhật ký bếp, Thống kê & huy hiệu, Nhập công thức, Sao lưu & khôi phục, Cài đặt AI.
class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard();

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String label, String route) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push(route),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
    return Card(
      child: Row(
        children: [
          item(Icons.menu_book_outlined, 'Nhật ký bếp', '/journal'),
          item(Icons.insights_outlined, 'Thống kê & huy hiệu', '/stats'),
          item(
            Icons.download_for_offline_outlined,
            'Nhập công thức',
            '/import',
          ),
          item(Icons.backup_outlined, 'Sao lưu & khôi phục', '/backup'),
          item(Icons.smart_toy_outlined, 'Cài đặt AI', '/settings'),
        ],
      ),
    );
  }
}

class _TagEditor extends StatefulWidget {
  const _TagEditor({
    required this.title,
    required this.hint,
    required this.values,
    required this.onChanged,
  });

  final String title;
  final String hint;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<_TagEditor> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final v = _controller.text.trim();
    if (v.isEmpty || widget.values.contains(v)) {
      _controller.clear();
      return;
    }
    widget.onChanged([...widget.values, v]);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _add(),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  border: const OutlineInputBorder(),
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
        if (widget.values.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in widget.values)
                  InputChip(
                    label: Text(v),
                    onDeleted: () => widget.onChanged([
                      for (final x in widget.values)
                        if (x != v) x,
                    ]),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
