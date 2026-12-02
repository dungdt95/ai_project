import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/wallet_repository.dart';
import 'wallet_form_screen.dart';

final _walletRepo = WalletRepository();

class WalletsScreen extends ConsumerWidget {
  const WalletsScreen({super.key});

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() action) async {
    try {
      await action();
    } on WalletException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    } catch (e) {
      debugPrint('Thao tác ví lỗi: ${e.runtimeType}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không thực hiện được. Vui lòng thử lại.')));
      }
      return;
    }
    if (context.mounted) bumpDataVersion(ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Wallet w) async {
    final ok = await showConfirmDialog(context,
        title: 'Xóa ví', content: 'Xóa ví "${w.name}"? Chỉ xóa được ví chưa có giao dịch nào.');
    if (!ok || !context.mounted) return;
    await _run(context, ref, () => _walletRepo.delete(w.id!));
  }

  void _open(BuildContext context, [Wallet? wallet]) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => WalletFormScreen(wallet: wallet)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(walletBalancesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ví')),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải ví lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được danh sách ví'));
        },
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
                message: 'Chưa có ví', icon: Icons.account_balance_wallet_outlined);
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final b in items)
                _WalletTile(
                  item: b,
                  onTap: () => _open(context, b.wallet),
                  onSetDefault: () =>
                      _run(context, ref, () => _walletRepo.setDefault(b.wallet.id!)),
                  onToggleArchive: () => _run(context, ref,
                      () => _walletRepo.setArchived(b.wallet.id!, !b.wallet.isArchived)),
                  onDelete: () => _delete(context, ref, b.wallet),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Số dư = số dư ban đầu + thu − chi ± chuyển tiền. Nếu số dư chưa khớp thực tế, '
                  'hãy sửa số dư ban đầu của ví. Ví đã lưu trữ vẫn được tính vào tổng tài sản.',
                  style: TextStyle(
                      fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_wallets',
        onPressed: () => _open(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _WalletTile extends StatelessWidget {
  final WalletBalance item;
  final VoidCallback onTap;
  final VoidCallback onSetDefault;
  final VoidCallback onToggleArchive;
  final VoidCallback onDelete;
  const _WalletTile({
    required this.item,
    required this.onTap,
    required this.onSetDefault,
    required this.onToggleArchive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final w = item.wallet;
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant;
    final tags = [
      WalletTypes.label(w.type),
      if (w.isDefault) 'Mặc định',
      if (w.isArchived) 'Đã lưu trữ',
    ];
    final available = item.availableCredit;
    final amount = w.isCredit ? item.debt : item.balance;
    final bad = w.isCredit ? item.debt > 0 : item.balance < 0;
    final hasCreditInfo = w.isCredit && (w.creditLimit != null || w.statementDay != null);
    return Opacity(
      opacity: w.isArchived ? 0.6 : 1,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          child: Icon(WalletTypes.icon(w.type), size: 20, color: scheme.onPrimaryContainer),
        ),
        title: Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            tags.join(' · '),
            if (w.isCredit && w.creditLimit != null)
              'Hạn mức ${formatCurrency(w.creditLimit!)}'
                  '${available != null ? ' · còn ${formatCurrency(available)}' : ''}',
            if (w.isCredit && w.statementDay != null) 'Sao kê ngày ${w.statementDay}',
          ].join('\n'),
          style: TextStyle(fontSize: 12, color: muted),
        ),
        isThreeLine: hasCreditInfo,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (w.isCredit) Text('Dư nợ', style: TextStyle(fontSize: 11, color: muted)),
                Text(formatCurrency(amount),
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: bad ? AppColors.expense : AppColors.income)),
              ],
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                switch (v) {
                  case 'edit':
                    onTap();
                  case 'default':
                    onSetDefault();
                  case 'archive':
                    onToggleArchive();
                  case 'delete':
                    onDelete();
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Sửa')),
                if (!w.isDefault && !w.isArchived)
                  const PopupMenuItem(value: 'default', child: Text('Đặt làm mặc định')),
                if (!w.isDefault)
                  PopupMenuItem(
                      value: 'archive', child: Text(w.isArchived ? 'Bỏ lưu trữ' : 'Lưu trữ')),
                if (!w.isDefault)
                  const PopupMenuItem(
                      value: 'delete', child: Text('Xóa', style: TextStyle(color: Colors.red))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
