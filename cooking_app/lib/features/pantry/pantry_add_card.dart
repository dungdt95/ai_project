import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/grocery_category.dart';
import '../../core/utils/pantry_logic.dart';
import '../../data/pantry_providers.dart';
import '../../data/providers.dart';

/// Thêm nhanh: tên + chip hạn + nhóm tự đoán (sửa được).
class PantryAddCard extends ConsumerStatefulWidget {
  const PantryAddCard({super.key});

  @override
  ConsumerState<PantryAddCard> createState() => _PantryAddCardState();
}

class _PantryAddCardState extends ConsumerState<PantryAddCard> {
  static const _choices = <(String, int?)>[
    ('Hôm nay', 0),
    ('2 ngày', 2),
    ('1 tuần', 7),
    ('Không rõ', null),
  ];

  final _name = TextEditingController();

  /// Nhóm người dùng tự chọn; null = tự đoán theo tên.
  GroceryCategory? _manualCategory;

  /// Chỉ số trong [_choices]; null = dùng hạn mặc định theo nhóm.
  int? _choice;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  GroceryCategory get _category =>
      _manualCategory ?? categorizeIngredient(_name.text);

  int? _expiresAtMs(DateTime now) {
    final c = _choice;
    if (c != null) {
      final days = _choices[c].$2;
      return days == null ? null : expiryMsFromDays(days, now);
    }
    final days = defaultExpiryDays(_category);
    return days == null ? null : expiryMsFromDays(days, now);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final now = ref.read(clockProvider).now();
    final expires = _expiresAtMs(now);
    final category = _category;
    await ref
        .read(pantryItemsProvider.notifier)
        .add(name: name, category: category, expiresAtMs: expires);
    if (!mounted) return;
    setState(() {
      _name.clear();
      _manualCategory = null;
      _choice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hintDays = defaultExpiryDays(_category);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      hintText: 'Thêm đồ vào tủ lạnh (ví dụ: trứng)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Thêm vào tủ lạnh',
                  onPressed: _name.text.trim().isEmpty ? null : _submit,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < _choices.length; i++)
                  ChoiceChip(
                    label: Text(_choices[i].$1),
                    selected: _choice == i,
                    onSelected: (sel) =>
                        setState(() => _choice = sel ? i : null),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _choice != null
                  ? 'Hạn dùng: ${_choices[_choice!].$1.toLowerCase()}'
                  : hintDays == null
                  ? 'Chưa đặt hạn (đồ khô)'
                  : 'Hạn gợi ý: $hintDays ngày',
              style: theme.textTheme.bodyMedium,
            ),
            DropdownButton<GroceryCategory>(
              value: _category,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              items: [
                for (final c in GroceryCategory.values)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (v) => setState(() => _manualCategory = v),
            ),
          ],
        ),
      ),
    );
  }
}
