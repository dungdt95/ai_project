import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/wallet_link_section.dart';
import '../../../data/models/borrower.dart';
import '../../../data/models/loan.dart';
import '../../../data/repositories/borrower_repository.dart';
import '../../../data/repositories/loan_repository.dart';
import '../../../services/reminder_scheduler.dart';
import 'loan_labels.dart';

class AddLoanScreen extends ConsumerStatefulWidget {
  final Loan? loan;
  final int? preselectedBorrowerId;

  /// Chiều khi thêm mới; sửa khoản vay thì lấy theo khoản vay (không đổi chiều được).
  final String direction;
  const AddLoanScreen({
    super.key,
    this.loan,
    this.preselectedBorrowerId,
    this.direction = LoanDirection.lend,
  });

  @override
  ConsumerState<AddLoanScreen> createState() => _AddLoanScreenState();
}

class _AddLoanScreenState extends ConsumerState<AddLoanScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _newBorrowerCtrl = TextEditingController();
  final _borrowerRepo = BorrowerRepository();
  final _loanRepo = LoanRepository();

  int? _borrowerId;
  DateTime _loanDate = DateTime.now();
  DateTime _returnDate = DateTime.now().add(const Duration(days: 30));
  List<Borrower> _borrowers = [];
  bool _saving = false;
  // Chỉ dùng khi thêm mới: cho vay trích tiền từ ví, đi vay nhận tiền vào ví.
  bool _useWallet = true;
  int? _walletId;

  String get _direction => widget.loan?.direction ?? widget.direction;

  @override
  void initState() {
    super.initState();
    final l = widget.loan;
    if (l != null) {
      _borrowerId = l.borrowerId;
      _amountCtrl.text = l.amount.toStringAsFixed(0);
      _rateCtrl.text = l.interestRate > 0 ? l.interestRate.toString() : '';
      _noteCtrl.text = l.note ?? '';
      _loanDate = DateTime.parse(l.loanDate);
      _returnDate = DateTime.parse(l.expectedReturnDate);
    } else if (widget.preselectedBorrowerId != null) {
      _borrowerId = widget.preselectedBorrowerId;
    }
    _loadBorrowers();
  }

  Future<void> _loadBorrowers() async {
    final list = await _borrowerRepo.getAll();
    if (!mounted) return;
    setState(() {
      _borrowers = list;
      if (_borrowerId == null && list.isNotEmpty) _borrowerId = list.first.id;
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _rateCtrl.dispose();
    _noteCtrl.dispose();
    _newBorrowerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = LoanLabels.of(_direction);
    final isNew = widget.loan == null;
    final linkable =
        linkableWallets(ref.watch(walletsProvider).valueOrNull ?? const []);
    final walletId = _walletId ?? defaultLinkableWalletId(linkable);
    return Scaffold(
      appBar: AppBar(
          title: Text(isNew
              ? (labels.borrow ? 'Thêm khoản đi vay' : 'Thêm khoản cho vay')
              : (labels.borrow ? 'Sửa khoản đi vay' : 'Sửa khoản vay'))),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    // initialValue chỉ đọc lúc tạo field nên đổi key khi giá trị đổi từ bên ngoài.
                    key: ValueKey(
                        'borrower_${_borrowerId}_${_borrowers.length}'),
                    initialValue: _borrowers.any((b) => b.id == _borrowerId)
                        ? _borrowerId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                        labelText: '${labels.person} *',
                        border: const OutlineInputBorder()),
                    items: _borrowers
                        .map((b) => DropdownMenuItem(
                            value: b.id,
                            child:
                                Text(b.name, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (v) => setState(() => _borrowerId = v),
                    validator: (v) => v == null
                        ? 'Chọn ${labels.person.toLowerCase()}'
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.person_add),
                  tooltip: labels.newPerson,
                  onPressed: _showAddBorrowerDialog,
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorFormatter()],
              decoration: InputDecoration(
                  labelText: '${labels.amountField} *',
                  suffixText: 'đ',
                  border: const OutlineInputBorder()),
              validator: (v) => (v == null || v.isEmpty || parseAmount(v) <= 0)
                  ? 'Nhập số tiền hợp lệ'
                  : null,
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: InkWell(
                onTap: () async {
                  final p = await showDatePicker(
                      context: context,
                      initialDate: _loanDate,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100));
                  if (p != null) setState(() => _loanDate = p);
                },
                child: InputDecorator(
                  decoration: InputDecoration(
                      labelText: labels.dateField,
                      border: const OutlineInputBorder()),
                  child: Text(formatDate(_loanDate)),
                ),
              )),
              const SizedBox(width: 12),
              Expanded(
                  child: InkWell(
                onTap: () async {
                  final p = await showDatePicker(
                      context: context,
                      initialDate: _returnDate,
                      // Không dùng DateTime.now(): sửa khoản đã quá hạn sẽ có initialDate < firstDate → assert.
                      firstDate: _returnDate.isBefore(_loanDate)
                          ? _returnDate
                          : _loanDate,
                      lastDate: DateTime(2100));
                  if (p != null) setState(() => _returnDate = p);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                      labelText: 'Ngày dự kiến trả *',
                      border: OutlineInputBorder()),
                  child: Text(formatDate(_returnDate)),
                ),
              )),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              controller: _rateCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Lãi suất (%/năm, tùy chọn)',
                  border: OutlineInputBorder()),
            ),
            if (isNew) ...[
              const SizedBox(height: 8),
              WalletLinkSection(
                checkboxLabel: labels.walletOnCreate,
                enabled: _useWallet,
                onEnabledChanged: (v) => setState(() => _useWallet = v),
                wallets: linkable,
                walletId: walletId,
                onWalletChanged: (v) => setState(() => _walletId = v),
                walletLabel: labels.walletOnCreateLabel,
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                  labelText: 'Ghi chú', border: OutlineInputBorder()),
              maxLines: 2,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14)),
              child: Text(isNew ? 'Thêm' : 'Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddBorrowerDialog() async {
    _newBorrowerCtrl.clear();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(LoanLabels.of(_direction).newPerson),
        content: TextField(
          controller: _newBorrowerCtrl,
          decoration: const InputDecoration(
              labelText: 'Tên', border: OutlineInputBorder()),
          autofocus: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, _newBorrowerCtrl.text.trim()),
            child: const Text('Thêm'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      final id = await _borrowerRepo.insert(Borrower(name: name));
      await _loadBorrowers();
      if (!mounted) return;
      setState(() => _borrowerId = id);
      bumpDataVersion(ref);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final now = DateTime.now().toIso8601String();
    final loan = Loan(
      id: widget.loan?.id,
      borrowerId: _borrowerId!,
      amount: parseAmount(_amountCtrl.text),
      loanDate: toIso(_loanDate),
      expectedReturnDate: toIso(_returnDate),
      interestRate: double.tryParse(_rateCtrl.text) ?? 0,
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      direction: _direction,
      createdAt: widget.loan?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      final int id;
      if (widget.loan == null) {
        final linkable =
            linkableWallets(await ref.read(walletsProvider.future));
        final wallet = _useWallet
            ? (_walletId ?? defaultLinkableWalletId(linkable))
            : null;
        id = await _loanRepo.insert(loan, walletId: wallet);
      } else {
        await _loanRepo.update(loan);
        id = widget.loan!.id!;
      }
      await ReminderScheduler.syncLoan(id);
    } catch (e) {
      debugPrint('Lưu khoản vay lỗi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Không lưu được khoản vay. Vui lòng thử lại.')));
      return;
    }

    if (!mounted) return;
    bumpDataVersion(ref);
    Navigator.pop(context);
  }
}
