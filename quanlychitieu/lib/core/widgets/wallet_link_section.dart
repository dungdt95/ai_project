import 'package:flutter/material.dart';
import '../../data/models/wallet.dart';

/// Ví dùng được cho luồng tiền sổ/khoản vay: chưa lưu trữ và không phải thẻ tín dụng.
List<Wallet> linkableWallets(List<Wallet> all) =>
    all.where((w) => !w.isArchived && !w.isCredit).toList();

/// Ví chọn sẵn: ví mặc định (nếu dùng được), không thì ví đầu tiên.
int? defaultLinkableWalletId(List<Wallet> linkable) {
  for (final w in linkable) {
    if (w.isDefault) return w.id;
  }
  return linkable.isEmpty ? null : linkable.first.id;
}

/// Ô tích "ghi vào ví" kèm ô chọn ví khi được bật.
class WalletLinkSection extends StatelessWidget {
  final String checkboxLabel;
  final bool enabled;
  final ValueChanged<bool> onEnabledChanged;
  final List<Wallet> wallets;
  final int? walletId;
  final ValueChanged<int?> onWalletChanged;
  final String walletLabel;

  const WalletLinkSection({
    super.key,
    required this.checkboxLabel,
    required this.enabled,
    required this.onEnabledChanged,
    required this.wallets,
    required this.walletId,
    required this.onWalletChanged,
    this.walletLabel = 'Ví',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: enabled && wallets.isNotEmpty,
          onChanged: wallets.isEmpty ? null : (v) => onEnabledChanged(v ?? false),
          title: Text(checkboxLabel),
        ),
        if (enabled && wallets.isNotEmpty)
          DropdownButtonFormField<int>(
            key: ValueKey('wallet_link_${walletId}_${wallets.length}'),
            initialValue: wallets.any((w) => w.id == walletId) ? walletId : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: walletLabel, border: const OutlineInputBorder()),
            items: [
              for (final w in wallets)
                DropdownMenuItem(
                    value: w.id, child: Text(w.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: onWalletChanged,
            validator: (v) => v == null ? 'Chọn ví' : null,
          ),
      ],
    );
  }
}
