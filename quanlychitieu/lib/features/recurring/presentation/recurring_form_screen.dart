import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/recurrence.dart';
import '../../../data/models/category.dart';
import '../../../data/models/recurring_transaction.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/category_repository.dart';
import '../../../data/repositories/recurring_repository.dart';
import '../../../data/repositories/wallet_repository.dart';
import 'recurring_screen.dart' show weekdayLabel;

class RecurringFormScreen extends ConsumerStatefulWidget {
  final RecurringTransaction? recurring;
  const RecurringFormScreen({super.key, this.recurring});

  @override
  ConsumerState<RecurringFormScreen> createState() => _RecurringFormScreenState();
}

class _RecurringFormScreenState extends ConsumerState<RecurringFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _repo = RecurringRepository();
  final _catRepo = CategoryRepository();
  final _walletRepo = WalletRepository();

  String _type = 'expense';
  int? _categoryId;
  int? _walletId;
  String _frequency = RecurrenceFrequency.monthly;
  int _day = DateTime.now().day;
  DateTime _startDate = DateTime.now();
  bool _auto = false;
  List<Category> _categories = [];
  List<Wallet> _wallets = [];
  bool _saving = false;

  bool get _editing => widget.recurring != null;

  @override
  void initState() {
    super.initState();
    final r = widget.recurring;
    if (r != null) {
      _type = r.type;
      _categoryId = r.categoryId;
      _walletId = r.walletId;
      _frequency = r.frequency;
      _day = r.dayOfPeriod;
      _startDate = DateTime.parse(r.startDate);
      _auto = r.autoCreate;
      _amountCtrl.text = ThousandsSeparatorFormatter.addDots(r.amount.round().toString());
      _noteCtrl.text = r.note ?? '';
    }
    _loadCategories();
    _loadWallets();
  }

  Future<void> _loadCategories() async {
    final cats = await _catRepo.getAll(type: _type);
    if (!mounted) return;
    setState(() {
      _categories = cats;
      if (!cats.any((c) => c.id == _categoryId)) _categoryId = cats.firstOrNull?.id;
    });
  }

  Future<void> _loadWallets() async {
    final wallets = await _walletRepo.getAll();
    if (!mounted) return;
    setState(() {
      _wallets = wallets;
      // Mẫu mới (hoặc mẫu cũ chưa chọn ví) dùng ví mặc định.
      _walletId ??= wallets.where((w) => w.isDefault).firstOrNull?.id;
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _setFrequency(String f) {
    setState(() {
      _frequency = f;
      // Ngày trong tháng (1..31) và thứ (1..7) khác miền giá trị: lấy lại từ ngày bắt đầu.
      _day = f == RecurrenceFrequency.weekly ? _startDate.weekday : _startDate.day;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5),
    );
    if (picked == null) return;
    setState(() {
      _startDate = picked;
      _day = _frequency == RecurrenceFrequency.weekly ? picked.weekday : picked.day;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final categoryId = _categoryId;
    if (categoryId == null) return;
    setState(() => _saving = true);
    final old = widget.recurring;
    final r = RecurringTransaction(
      id: old?.id,
      type: _type,
      amount: parseAmount(_amountCtrl.text),
      categoryId: categoryId,
      walletId: _walletId,
      frequency: _frequency,
      dayOfPeriod: _day,
      startDate: toIso(_startDate),
      nextDate: old?.nextDate ?? toIso(_startDate),
      autoCreate: _auto,
      isActive: old?.isActive ?? true,
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      createdAt: old?.createdAt ?? DateTime.now().toIso8601String(),
    );
    try {
      if (_editing) {
        await _repo.update(r);
      } else {
        await _repo.insert(r);
      }
    } catch (e) {
      debugPrint('Lưu định kỳ lỗi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không lưu được. Vui lòng thử lại.')));
      return;
    }
    if (!mounted) return;
    bumpDataVersion(ref);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final weekly = _frequency == RecurrenceFrequency.weekly;
    final wallets = _wallets.where((w) => !w.isArchived || w.id == _walletId).toList();
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Sửa định kỳ' : 'Thêm định kỳ')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'expense', label: Text('Chi tiêu')),
                ButtonSegment(value: 'income', label: Text('Thu nhập')),
              ],
              showSelectedIcon: false,
              selected: {_type},
              onSelectionChanged: (s) {
                setState(() => _type = s.first);
                _loadCategories();
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                ThousandsSeparatorFormatter(),
              ],
              decoration: const InputDecoration(
                  labelText: 'Số tiền *', suffixText: 'đ', border: OutlineInputBorder()),
              validator: (v) => parseAmount(v ?? '') <= 0 ? 'Nhập số tiền lớn hơn 0' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              key: ValueKey('cat_${_type}_$_categoryId'),
              initialValue: _categories.any((c) => c.id == _categoryId) ? _categoryId : null,
              isExpanded: true,
              decoration:
                  const InputDecoration(labelText: 'Danh mục *', border: OutlineInputBorder()),
              items: [
                for (final c in _categories) DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _categoryId = v),
              validator: (v) => v == null ? 'Chọn danh mục' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              key: ValueKey('wallet_${_walletId}_${wallets.length}'),
              initialValue: wallets.any((w) => w.id == _walletId) ? _walletId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ví *', border: OutlineInputBorder()),
              items: [
                for (final w in wallets)
                  DropdownMenuItem(
                    value: w.id,
                    child: Row(children: [
                      Icon(WalletTypes.icon(w.type), size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(w.name, overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
              ],
              onChanged: (v) => setState(() => _walletId = v),
              validator: (v) => v == null ? 'Chọn ví' : null,
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: RecurrenceFrequency.monthly, label: Text('Hằng tháng')),
                ButtonSegment(value: RecurrenceFrequency.weekly, label: Text('Hằng tuần')),
              ],
              showSelectedIcon: false,
              selected: {_frequency},
              onSelectionChanged: (s) => _setFrequency(s.first),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              key: ValueKey('day_$_frequency'),
              initialValue: _day,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: weekly ? 'Thứ trong tuần' : 'Ngày trong tháng',
                helperText: weekly ? null : 'Tháng ngắn hơn sẽ tính vào ngày cuối tháng',
                border: const OutlineInputBorder(),
              ),
              items: [
                for (var d = 1; d <= (weekly ? 7 : 31); d++)
                  DropdownMenuItem(value: d, child: Text(weekly ? weekdayLabel(d) : 'Ngày $d')),
              ],
              onChanged: (v) => setState(() => _day = v ?? _day),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                    labelText: 'Bắt đầu từ ngày', border: OutlineInputBorder()),
                child: Text(formatDate(_startDate)),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tự động tạo giao dịch'),
              subtitle: const Text('Tắt: hỏi xác nhận từng kỳ khi đến hạn'),
              value: _auto,
              onChanged: (v) => setState(() => _auto = v),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _noteCtrl,
              decoration:
                  const InputDecoration(labelText: 'Ghi chú', border: OutlineInputBorder()),
              maxLines: 2,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _saving
                  ? const SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_editing ? 'Lưu' : 'Thêm'),
            ),
          ],
        ),
      ),
    );
  }
}
