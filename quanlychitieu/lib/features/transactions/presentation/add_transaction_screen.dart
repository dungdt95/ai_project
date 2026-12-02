import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/amount_expression.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../data/models/wallet.dart';
import '../../../data/models/transaction.dart';
import '../../../data/models/category.dart';
import '../../../data/repositories/budget_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../../../data/repositories/category_repository.dart';
import '../../../data/repositories/wallet_repository.dart';

class AddTransactionScreen extends ConsumerStatefulWidget {
  final Transaction? transaction;
  final String? initialType;       // 'expense' | 'income' | 'transfer'
  final int? initialCategoryId;    // pre-select khi click từ grid icon
  // Điền sẵn từ nhập nhanh; chỉ dùng khi thêm mới (transaction == null).
  final double? initialAmount;
  final DateTime? initialDate;
  final String? initialNote;

  const AddTransactionScreen({
    super.key,
    this.transaction,
    this.initialType,
    this.initialCategoryId,
    this.initialAmount,
    this.initialDate,
    this.initialNote,
  });

  @override
  ConsumerState<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends ConsumerState<AddTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _amountFocus = FocusNode();
  final _noteCtrl = TextEditingController();
  final _txRepo = TransactionRepository();
  final _catRepo = CategoryRepository();
  final _walletRepo = WalletRepository();
  final _budgetRepo = BudgetRepository();

  String _type = 'expense';
  int? _categoryId;
  DateTime _date = DateTime.now();
  int? _walletId;
  int? _targetWalletId;
  List<Wallet> _wallets = [];
  List<Category> _categories = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.transaction;
    if (t != null) {
      _type = t.type;
      _amountCtrl.text = t.amount.toStringAsFixed(0);
      _noteCtrl.text = t.note ?? '';
      _categoryId = t.categoryId;
      _date = DateTime.parse(t.date);
      _walletId = t.walletId;
      _targetWalletId = t.targetWalletId;
    } else {
      if (widget.initialType != null) _type = widget.initialType!;
      if (widget.initialCategoryId != null) _categoryId = widget.initialCategoryId;
      if (widget.initialAmount != null) _setAmount(widget.initialAmount!);
      if (widget.initialDate != null) _date = widget.initialDate!;
      _noteCtrl.text = widget.initialNote ?? '';
    }
    _amountFocus.addListener(_onAmountFocusChange);
    _loadCategories();
    _loadWallets();
  }

  bool get _isTransfer => _type == 'transfer';

  Future<void> _loadCategories() async {
    // Chuyển tiền dùng danh mục hệ thống, không cho chọn.
    final cats = _isTransfer ? <Category>[] : await _catRepo.getAll(type: _type);
    if (!mounted) return;
    setState(() {
      _categories = cats;
      // Chỉ chọn mặc định nếu chưa có danh mục được truyền vào
      if (_categoryId == null && cats.isNotEmpty) _categoryId = cats.first.id;
    });
  }

  Future<void> _loadWallets() async {
    final wallets = await _walletRepo.getAll();
    if (!mounted) return;
    setState(() {
      _wallets = wallets;
      // Giao dịch mới (hoặc giao dịch cũ thiếu ví) dùng ví mặc định.
      if (_walletId == null) {
        for (final w in wallets) {
          if (w.isDefault) _walletId = w.id;
        }
      }
    });
  }

  /// Ví đã lưu trữ chỉ hiện khi đang là ví của giao dịch đang sửa.
  List<Wallet> _pickableWallets(int? keepId) =>
      _wallets.where((w) => !w.isArchived || w.id == keepId).toList();

  Widget _walletField({
    required String label,
    required int? value,
    required int? keepId,
    required ValueChanged<int?> onChanged,
    String? Function(int?)? validator,
  }) {
    final items = _pickableWallets(keepId);
    return DropdownButtonFormField<int>(
      key: ValueKey('${label}_${value}_${items.length}'),
      initialValue: items.any((w) => w.id == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: items
          .map((w) => DropdownMenuItem(
                value: w.id,
                child: Row(children: [
                  Icon(WalletTypes.icon(w.type), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(w.isArchived ? '${w.name} (đã lưu trữ)' : w.name,
                        overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ))
          .toList(),
      onChanged: onChanged,
      validator: validator ?? (v) => v == null ? 'Chọn ví' : null,
    );
  }

  @override
  void dispose() {
    _amountFocus.removeListener(_onAmountFocusChange);
    _amountFocus.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  static const _quickAmounts = <(String, double)>[
    ('20k', 20e3),
    ('50k', 50e3),
    ('100k', 100e3),
    ('200k', 200e3),
    ('500k', 500e3),
    ('1tr', 1e6),
  ];
  static const _operators = ['+', '−', '×', '÷'];

  /// Mất focus: nếu là biểu thức hợp lệ thì thay bằng kết quả đã định dạng.
  void _onAmountFocusChange() {
    if (_amountFocus.hasFocus) return;
    final v = evaluateAmountExpression(_amountCtrl.text);
    if (v != null) _setAmount(v);
  }

  void _setAmount(double v) {
    final digits = v.round().toString();
    _amountCtrl.text = ThousandsSeparatorFormatter.addDots(digits);
    _amountCtrl.selection = TextSelection.collapsed(offset: _amountCtrl.text.length);
  }

  void _insertOperator(String op) {
    final text = _amountCtrl.text;
    if (text.isEmpty) return;
    final sel = _amountCtrl.selection;
    final at = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final next = text.replaceRange(at, at, op);
    _amountCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: at + op.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.transaction == null ? 'Thêm giao dịch' : 'Sửa giao dịch'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'expense', label: Text('Chi tiêu')),
                ButtonSegment(value: 'income', label: Text('Thu nhập')),
                ButtonSegment(value: 'transfer', label: Text('Chuyển tiền')),
              ],
              showSelectedIcon: false,
              selected: {_type},
              onSelectionChanged: (s) {
                setState(() { _type = s.first; _categoryId = null; });
                _loadCategories();
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              focusNode: _amountFocus,
              // Cho phép biểu thức: chữ số, . , k tr và + − × ÷.
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,ktr+−×÷*/ -]'))],
              decoration: const InputDecoration(
                labelText: 'Số tiền *',
                suffixText: 'đ',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Vui lòng nhập số tiền';
                if (evaluateAmountExpression(v) == null) return 'Số tiền không hợp lệ';
                return null;
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 0,
              children: [
                for (final q in _quickAmounts)
                  ActionChip(
                    label: Text(q.$1),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _setAmount(q.$2),
                  ),
              ],
            ),
            Row(
              children: [
                for (final op in _operators)
                  Expanded(
                    child: TextButton(
                      onPressed: () => _insertOperator(op),
                      child: Text(op, style: const TextStyle(fontSize: 20)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (!_isTransfer) ...[
              DropdownButtonFormField<int>(
                // initialValue chỉ đọc lúc tạo field nên đổi key để field nhận giá trị mới.
                key: ValueKey('cat_${_type}_$_categoryId'),
                initialValue: _categories.any((c) => c.id == _categoryId) ? _categoryId : null,
                decoration: const InputDecoration(labelText: 'Danh mục *', border: OutlineInputBorder()),
                items: _categories.map((c) => DropdownMenuItem(
                  value: c.id,
                  child: Row(children: [
                    Icon(iconFromString(c.icon), size: 18,
                        color: _type == 'expense' ? AppColors.expense : AppColors.income),
                    const SizedBox(width: 8),
                    Text(c.name),
                  ]),
                )).toList(),
                onChanged: (v) => setState(() => _categoryId = v),
                validator: (v) => v == null ? 'Chọn danh mục' : null,
              ),
              const SizedBox(height: 16),
              _walletField(
                label: 'Ví *',
                value: _walletId,
                keepId: widget.transaction?.walletId,
                onChanged: (v) => setState(() => _walletId = v),
              ),
            ] else ...[
              _walletField(
                label: 'Từ ví *',
                value: _walletId,
                keepId: widget.transaction?.walletId,
                onChanged: (v) => setState(() => _walletId = v),
              ),
              const SizedBox(height: 16),
              _walletField(
                label: 'Đến ví *',
                value: _targetWalletId,
                keepId: widget.transaction?.targetWalletId,
                onChanged: (v) => setState(() => _targetWalletId = v),
                validator: (v) {
                  if (v == null) return 'Chọn ví đích';
                  if (v == _walletId) return 'Ví đích phải khác ví nguồn';
                  return null;
                },
              ),
            ],
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Ngày', border: OutlineInputBorder()),
                child: Text(formatDate(_date)),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _noteCtrl,
              decoration: const InputDecoration(labelText: 'Ghi chú', border: OutlineInputBorder()),
              maxLines: 2,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.transaction == null ? 'Thêm' : 'Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    // Ngày điền sẵn (AI/quét hóa đơn có thể là ngày mai, dữ liệu cũ có thể trước 2020) phải
    // nằm trong khoảng cho phép, nếu không showDatePicker sẽ assert.
    final now = DateTime.now();
    final first = _date.isBefore(DateTime(2020)) ? _date : DateTime(2020);
    final last = _date.isAfter(now) ? _date : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = evaluateAmountExpression(_amountCtrl.text);
    if (amount == null || _walletId == null) return;
    setState(() => _saving = true);
    final categoryId = _isTransfer ? (await _catRepo.getTransfer())?.id : _categoryId;
    if (categoryId == null) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không lưu được giao dịch. Vui lòng thử lại.')));
      return;
    }
    final now = DateTime.now().toIso8601String();
    final sourceWallet = _wallets.where((w) => w.id == _walletId).firstOrNull;
    final tx = Transaction(
      id: widget.transaction?.id,
      type: _type,
      amount: amount,
      categoryId: categoryId,
      date: toIso(_date),
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      // Suy ra từ loại ví để tương thích dữ liệu/báo cáo cũ; chuyển tiền không có phương thức.
      paymentMethod: _isTransfer ? null : sourceWallet?.paymentMethod,
      walletId: _walletId,
      targetWalletId: _isTransfer ? _targetWalletId : null,
      createdAt: widget.transaction?.createdAt ?? now,
      updatedAt: now,
    );
    try {
      if (widget.transaction == null) {
        await _txRepo.insert(tx);
      } else {
        await _txRepo.update(tx);
      }
    } on TransactionException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    } catch (e) {
      debugPrint('Lưu giao dịch lỗi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không lưu được giao dịch. Vui lòng thử lại.')));
      return;
    }
    if (!mounted) return;
    bumpDataVersion(ref);
    final messenger = ScaffoldMessenger.of(context);
    final warning = await _budgetWarning(tx);
    if (!mounted) return;
    Navigator.pop(context);
    if (warning != null) {
      messenger.showSnackBar(SnackBar(content: Text(warning), duration: const Duration(seconds: 5)));
    }
  }

  /// Cảnh báo ngân sách khi khoản chi vừa lưu làm vượt qua ngưỡng 80% / 100%.
  /// Lỗi ở đây không được làm hỏng việc lưu giao dịch nên chỉ bỏ qua cảnh báo.
  Future<String?> _budgetWarning(Transaction saved) async {
    try {
      final alerts = await _budgetRepo.alertsAfterSave(saved, previous: widget.transaction);
      if (alerts.isEmpty) return null;
      return alerts.map((a) => a.message).join('\n');
    } catch (e) {
      debugPrint('Kiểm tra ngân sách lỗi: ${e.runtimeType}');
      return null;
    }
  }
}
