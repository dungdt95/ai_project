import 'package:flutter/material.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/wallet_link_section.dart';
import '../../../data/models/bank_deposit.dart';
import '../../../data/models/wallet.dart';

/// Kết quả hộp thoại tất toán.
class CloseDepositResult {
  final double interest;
  final int? walletId;
  final bool receivePrincipal;
  final bool renew;
  final bool renewWithInterest;
  const CloseDepositResult({
    required this.interest,
    required this.walletId,
    required this.receivePrincipal,
    required this.renew,
    required this.renewWithInterest,
  });
}

/// Hỏi lãi thực nhận, ví nhận tiền, có nhận gốc vào ví không và có tái tục không.
/// [openWalletId] là ví đã trích tiền khi mở sổ (null với sổ cũ) để chọn sẵn.
Future<CloseDepositResult?> showCloseDepositDialog(
  BuildContext context, {
  required BankDeposit deposit,
  required List<Wallet> wallets,
  int? openWalletId,
}) {
  return showDialog<CloseDepositResult>(
    context: context,
    builder: (_) => _CloseDepositDialog(
      deposit: deposit,
      wallets: linkableWallets(wallets),
      openWalletId: openWalletId,
    ),
  );
}

class _CloseDepositDialog extends StatefulWidget {
  final BankDeposit deposit;
  final List<Wallet> wallets;
  final int? openWalletId;
  const _CloseDepositDialog(
      {required this.deposit, required this.wallets, required this.openWalletId});

  @override
  State<_CloseDepositDialog> createState() => _CloseDepositDialogState();
}

class _CloseDepositDialogState extends State<_CloseDepositDialog> {
  late final TextEditingController _interestCtrl;
  late int? _walletId;
  bool _receivePrincipal = true;
  bool _renewWithInterest = false;

  @override
  void initState() {
    super.initState();
    _interestCtrl = TextEditingController(
        text: ThousandsSeparatorFormatter.addDots(
            widget.deposit.estimatedInterest.round().toString()));
    _walletId = widget.wallets.any((w) => w.id == widget.openWalletId)
        ? widget.openWalletId
        : defaultLinkableWalletId(widget.wallets);
  }

  @override
  void dispose() {
    _interestCtrl.dispose();
    super.dispose();
  }

  void _submit({required bool renew}) {
    final interest = parseAmount(_interestCtrl.text);
    final hasWallets = widget.wallets.isNotEmpty;
    Navigator.pop(
      context,
      CloseDepositResult(
        interest: interest,
        walletId: hasWallets ? _walletId : null,
        receivePrincipal: hasWallets && _receivePrincipal,
        renew: renew,
        renewWithInterest: _renewWithInterest,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.deposit;
    final hasWallets = widget.wallets.isNotEmpty;
    return AlertDialog(
      title: const Text('Tất toán sổ tiết kiệm'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${d.bank?.name ?? 'Sổ tiết kiệm'} · gốc ${formatCurrency(d.amount)}'),
            const SizedBox(height: 12),
            TextField(
              controller: _interestCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorFormatter()],
              decoration: InputDecoration(
                labelText: 'Lãi thực nhận',
                suffixText: 'đ',
                helperText: 'Dự kiến ${formatCurrency(d.estimatedInterest)}',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            if (hasWallets)
              WalletLinkSection(
                checkboxLabel: 'Nhận gốc vào ví',
                enabled: _receivePrincipal,
                onEnabledChanged: (v) => setState(() => _receivePrincipal = v),
                wallets: widget.wallets,
                walletId: _walletId,
                onWalletChanged: (v) => setState(() => _walletId = v),
                walletLabel: 'Ví nhận tiền',
              )
            else
              const Text('Chưa có ví phù hợp nên tiền gốc và lãi không được ghi vào ví.'),
            if (hasWallets && !_receivePrincipal)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Lãi (nếu có) vẫn ghi vào ví đã chọn.',
                    style: TextStyle(fontSize: 12)),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _renewWithInterest,
              onChanged: (v) => setState(() => _renewWithInterest = v ?? false),
              title: const Text('Khi tái tục: cộng cả lãi vào gốc mới'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        TextButton(
            onPressed: () => _submit(renew: true), child: const Text('Tất toán & tái tục')),
        ElevatedButton(onPressed: () => _submit(renew: false), child: const Text('Tất toán')),
      ],
    );
  }
}
