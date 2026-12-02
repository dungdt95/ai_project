import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/bank.dart';
import '../../../data/models/bank_deposit.dart';
import '../../../data/repositories/bank_repository.dart';
import '../../../data/repositories/deposit_repository.dart';
import '../../../services/reminder_scheduler.dart';

/// Các kỳ hạn chọn nhanh (tháng).
const List<int> kDepositTerms = [1, 2, 3, 6, 9, 12, 18, 24, 36];

/// Giá trị đại diện cho "Tùy chỉnh" trong ô chọn kỳ hạn.
const int _customTerm = 0;

class AddDepositScreen extends ConsumerStatefulWidget {
  final BankDeposit? deposit;
  const AddDepositScreen({super.key, this.deposit});

  @override
  ConsumerState<AddDepositScreen> createState() => _AddDepositScreenState();
}

class _AddDepositScreenState extends ConsumerState<AddDepositScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _bankRepo = BankRepository();
  final _depRepo = DepositRepository();

  int? _bankId;
  DateTime _startDate = DateTime.now();
  late DateTime _dueDate;
  int _term = 3;
  List<Bank> _banks = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final d = widget.deposit;
    if (d != null) {
      _bankId = d.bankId;
      _amountCtrl.text = d.amount.toStringAsFixed(0);
      _rateCtrl.text = d.interestRate?.toString() ?? '';
      _noteCtrl.text = d.note ?? '';
      _startDate = DateTime.parse(d.startDate);
      _dueDate = DateTime.parse(d.dueDate);
      final months = d.termMonths;
      // Chọn sẵn kỳ hạn chỉ khi ngày đáo hạn đúng bằng ngày gửi + kỳ hạn.
      final matches = months != null &&
          kDepositTerms.contains(months) &&
          addMonths(_startDate, months) == _dueDate;
      _term = matches ? months : _customTerm;
    } else {
      _dueDate = addMonths(_startDate, _term);
    }
    _bankRepo.getAll().then((b) {
      if (!mounted) return;
      setState(() {
        _banks = b;
        if (_bankId == null && b.isNotEmpty) _bankId = b.first.id;
      });
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _rateCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.deposit == null ? 'Thêm sổ tiết kiệm' : 'Sửa sổ tiết kiệm')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<int>(
              // initialValue chỉ đọc lúc tạo field nên đổi key khi danh sách/giá trị đổi.
              key: ValueKey('bank_${_bankId}_${_banks.length}'),
              initialValue: _banks.any((b) => b.id == _bankId) ? _bankId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ngân hàng *', border: OutlineInputBorder()),
              items: _banks
                  .map((b) => DropdownMenuItem(
                      value: b.id, child: Text(b.name, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) => setState(() => _bankId = v),
              validator: (v) => v == null ? 'Chọn ngân hàng' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorFormatter()],
              decoration: const InputDecoration(labelText: 'Số tiền gốc *', suffixText: 'đ', border: OutlineInputBorder()),
              validator: (v) => (v == null || v.isEmpty || parseAmount(v) <= 0) ? 'Nhập số tiền hợp lệ' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _rateCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Lãi suất (%/năm, tùy chọn)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              key: ValueKey('term_$_term'),
              initialValue: _term,
              decoration: const InputDecoration(labelText: 'Kỳ hạn', border: OutlineInputBorder()),
              items: [
                for (final m in kDepositTerms) DropdownMenuItem(value: m, child: Text('$m tháng')),
                const DropdownMenuItem(value: _customTerm, child: Text('Tùy chỉnh')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _term = v;
                  if (v != _customTerm) _dueDate = addMonths(_startDate, v);
                });
              },
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: InkWell(
                onTap: _pickStartDate,
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Ngày gửi', border: OutlineInputBorder()),
                  child: Text(formatDate(_startDate)),
                ),
              )),
              const SizedBox(width: 12),
              Expanded(child: InkWell(
                onTap: _pickDueDate,
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Ngày đáo hạn *', border: OutlineInputBorder()),
                  child: Text(formatDate(_dueDate)),
                ),
              )),
            ]),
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
              child: Text(widget.deposit == null ? 'Thêm' : 'Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickStartDate() async {
    final p = await showDatePicker(
        context: context, initialDate: _startDate, firstDate: DateTime(2020), lastDate: DateTime(2035));
    if (p == null) return;
    setState(() {
      _startDate = p;
      if (_term != _customTerm) _dueDate = addMonths(p, _term);
    });
  }

  Future<void> _pickDueDate() async {
    final first = _dueDate.isBefore(_startDate) ? _dueDate : _startDate;
    final p = await showDatePicker(
        context: context, initialDate: _dueDate, firstDate: first, lastDate: DateTime(2040));
    if (p == null) return;
    setState(() {
      _dueDate = p;
      _term = _customTerm;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_dueDate.isBefore(_startDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ngày đáo hạn phải sau ngày gửi')));
      return;
    }
    setState(() => _saving = true);
    final now = DateTime.now().toIso8601String();
    final rateText = _rateCtrl.text.trim().replaceAll(',', '.');

    final dep = BankDeposit(
      id: widget.deposit?.id,
      bankId: _bankId!,
      amount: parseAmount(_amountCtrl.text),
      interestRate: rateText.isEmpty ? null : double.tryParse(rateText),
      startDate: toIso(_startDate),
      dueDate: toIso(_dueDate),
      termMonths: _term == _customTerm ? monthsBetween(_startDate, _dueDate) : _term,
      // Giữ trạng thái cũ: sửa sổ đã tất toán không được mở lại.
      status: widget.deposit?.status ?? 'active',
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      createdAt: widget.deposit?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      final int id;
      if (widget.deposit == null) {
        id = await _depRepo.insert(dep);
      } else {
        await _depRepo.update(dep);
        id = widget.deposit!.id!;
      }
      await ReminderScheduler.syncDeposit(id);
    } catch (e) {
      debugPrint('Lưu sổ tiết kiệm lỗi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không lưu được sổ tiết kiệm. Vui lòng thử lại.')));
      return;
    }

    if (!mounted) return;
    bumpDataVersion(ref);
    Navigator.pop(context);
  }
}
