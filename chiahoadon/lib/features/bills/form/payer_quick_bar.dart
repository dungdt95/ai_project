import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/member_avatar.dart';
import '../../../domain/models/member.dart';

/// Thanh chọn nhanh người trả trước ngay tại bước chia tiền (S03).
///
/// Khi đi ăn trưa, thường nhập món xong lúc tính tiền mới biết ai rút ví trả;
/// đặt ngay ở bước 3 giúp đổi người trả trong 1 chạm mà không cần quay lại
/// bước 2.
class PayerQuickBar extends StatelessWidget {
  const PayerQuickBar({
    required this.payerId,
    required this.participantIds,
    required this.allMembers,
    required this.onSelected,
    super.key,
  });

  final String? payerId;
  final List<String> participantIds;
  final List<Member> allMembers;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byId = {for (final member in allMembers) member.id: member};
    final payer = payerId == null ? null : byId[payerId];

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        onTap: () async {
          final picked = await PayerPickerSheet.show(
            context,
            currentPayerId: payerId,
            participantIds: participantIds,
            allMembers: allMembers,
          );
          if (picked != null) {
            onSelected(picked.isEmpty ? null : picked);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.s12,
            vertical: AppTheme.s8,
          ),
          child: Row(
            children: [
              if (payer != null)
                MemberAvatar.small(
                  name: payer.displayName,
                  color: payer.avatarColor,
                )
              else
                Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              const SizedBox(width: AppTheme.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Người trả trước',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      payer?.displayName ?? 'Chưa chọn',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'Đổi',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: theme.colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bảng chọn người trả trước, ưu tiên người tham gia hóa đơn lên đầu.
///
/// Trả về ID người được chọn, `''` nếu bỏ chọn, hoặc `null` nếu đóng bảng.
class PayerPickerSheet extends StatelessWidget {
  const PayerPickerSheet({
    required this.currentPayerId,
    required this.participantIds,
    required this.allMembers,
    super.key,
  });

  final String? currentPayerId;
  final List<String> participantIds;
  final List<Member> allMembers;

  static Future<String?> show(
    BuildContext context, {
    required String? currentPayerId,
    required List<String> participantIds,
    required List<Member> allMembers,
  }) => showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => PayerPickerSheet(
      currentPayerId: currentPayerId,
      participantIds: participantIds,
      allMembers: allMembers,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final participantSet = participantIds.toSet();
    final byId = {for (final member in allMembers) member.id: member};

    final inBill = [
      for (final id in participantIds)
        if (byId[id] != null) byId[id]!,
    ];
    final others = [
      for (final member in allMembers)
        if (!participantSet.contains(member.id)) member,
    ];

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: AppTheme.s16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.s16,
                AppTheme.s16,
                AppTheme.s16,
                AppTheme.s8,
              ),
              child: Text(
                'Ai trả tiền trước?',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (inBill.isNotEmpty) ...[
              _GroupHeader('TRONG HÓA ĐƠN (${inBill.length})'),
              for (final member in inBill) _memberTile(context, member),
            ],
            if (others.isNotEmpty) ...[
              const Divider(height: AppTheme.s16),
              _GroupHeader('NGƯỜI KHÁC (${others.length})'),
              for (final member in others) _memberTile(context, member),
            ],
          ],
        ),
      ),
    );
  }

  Widget _memberTile(BuildContext context, Member member) {
    final selected = member.id == currentPayerId;
    final scheme = Theme.of(context).colorScheme;

    return ListTile(
      leading: MemberAvatar(
        name: member.displayName,
        color: member.avatarColor,
        isSelf: member.isSelf,
      ),
      title: Text(member.displayName),
      trailing: selected
          ? Icon(Icons.check_circle, color: scheme.primary)
          : null,
      selected: selected,
      onTap: () => Navigator.of(context).pop(member.id),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.s16,
        AppTheme.s8,
        AppTheme.s16,
        AppTheme.s4,
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
