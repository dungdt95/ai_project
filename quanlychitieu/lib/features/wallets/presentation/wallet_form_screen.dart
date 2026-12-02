import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/wallet_repository.dart';

/// Thêm / sửa ví. Loại ví chỉ chọn được khi tạo mới.
class WalletFormScreen extends ConsumerStatefulWidget {
  final Wallet? wallet;
  const WalletFormScreen({super.key, this.wallet});

  @override
  ConsumerState<WalletFormScreen> createState() => _WalletFormScreenState();
}

class _WalletFormScreenState extends ConsumerState<WalletFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repo = WalletRepository();
  final _nameCtrl = TextEditingController();
  final _balanceCtrl = TextEditingController();
  final _limitCtrl = TextEditingController();
  String _type = WalletTypes.bank;
  int? _statementDay;
  bool _isDefault = false;
  bool _saving = false;

  bool get _editing => widget.wallet != null;
  bool get _isCredit => _type == WalletTypes.credit;

  static String _fmt(double v) => ThousandsSeparatorFormatter.addDots(v.round().toString());

  @override
  void initState() {
    super.initState();
    final w = widget.wallet;
    if (w != null) {
      _nameCtrl.text = w.name;
      _type = w.type;
      // Ví credit lưu dư nợ ban đầu dưới dạng số âm; hiển thị/nhập dạng số dương.
      final shown = w.isCredit ? -w.initialBalance : w.initialBalance;
      if (shown != 0) _balanceCtrl.text = _fmt(shown);
      if (w.creditLimit != null) _limitCtrl.text = _fmt(w.creditLimit!);
      _statementDay = w.statementDay;
      _isDefault = w.isDefault;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    _limitCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final entered = parseAmount(_balanceCtrl.text);
    final limit = parseAmount(_limitCtrl.text);
    final old = widget.wallet;
    final wallet = Wallet(
      id: old?.id,
      name: _nameCtrl.text.trim(),
      type: _type,
      initialBalance: _isCredit ? -entered : entered,
      creditLimit: _isCredit && limit > 0 ? limit : null,
      statementDay: _isCredit ? _statementDay : null,
      icon: old?.icon ?? _defaultIcon(_type),
      color: old?.color,
      isDefault: _isDefault,
      isArchived: old?.isArchived ?? false,
      sortOrder: old?.sortOrder ?? 0,
      createdAt: old?.createdAt ?? DateTime.now().toIso8601String(),
    );
    try {
      if (_editing) {
        await _repo.update(wallet);
      } else {
        await _repo.insert(wallet);
      }
    } on WalletException catch (e) {
      _fail(e.message);
      return;
    } catch (e) {
      debugPrint('Lưu ví lỗi: ${e.runtimeType}');
      _fail('Không lưu được ví. Vui lòng thử lại.');
      return;
    }
    if (!mounted) return;
    bumpDataVersion(ref);
    Navigator.pop(context);
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  static String _defaultIcon(String type) {
    switch (type) {
      case WalletTypes.cash:
        return 'payments';
      case WalletTypes.credit:
        return 'credit_card';
      case WalletTypes.ewallet:
        return 'phone_android';
      default:
        return 'account_balance';
    }
  }

  @override
  Widget build(BuildContext context) {
    final archived = widget.wallet?.isArchived ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Sửa ví' : 'Thêm ví')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Tên ví *', border: OutlineInputBorder()),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Nhập tên ví' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _type,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Loại ví',
                border: const OutlineInputBorder(),
                helperText: _editing ? 'Không đổi được loại ví sau khi tạo' : null,
              ),
              items: [
                for (final t in WalletTypes.all)
                  DropdownMenuItem(
                    value: t,
                    child: Row(children: [
                      Icon(WalletTypes.icon(t), size: 18),
                      const SizedBox(width: 8),
                      Text(WalletTypes.label(t)),
                    ]),
                  ),
              ],
              onChanged: _editing ? null : (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _balanceCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorFormatter()],
              decoration: InputDecoration(
                labelText: _isCredit ? 'Dư nợ ban đầu' : 'Số dư ban đầu',
                helperText: 'Dùng để hiệu chỉnh cho khớp thực tế; để trống nếu là 0',
                suffixText: 'đ',
                border: const OutlineInputBorder(),
              ),
            ),
            if (_isCredit) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _limitCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsSeparatorFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Hạn mức tín dụng',
                  suffixText: 'đ',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int?>(
                initialValue: _statementDay,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Ngày sao kê', border: OutlineInputBorder()),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Chưa đặt')),
                  for (var d = 1; d <= 31; d++)
                    DropdownMenuItem<int?>(value: d, child: Text('Ngày $d hằng tháng')),
                ],
                onChanged: (v) => setState(() => _statementDay = v),
              ),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ví mặc định'),
              subtitle: const Text('Tự chọn khi thêm giao dịch mới'),
              value: _isDefault,
              // Ví mặc định không tắt trực tiếp: phải đặt ví khác làm mặc định.
              onChanged: (archived || (widget.wallet?.isDefault ?? false))
                  ? null
                  : (v) => setState(() => _isDefault = v),
            ),
            const SizedBox(height: 16),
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
