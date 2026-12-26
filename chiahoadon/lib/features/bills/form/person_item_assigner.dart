import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/extensions/app_extensions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/member_avatar.dart';
import '../../../domain/items/item_assigner_logic.dart';
import '../../../domain/models/bill_item.dart';
import '../../../domain/models/item_preset.dart';
import '../../../domain/models/member.dart';
import '../../items/item_presets_provider.dart';
import 'bill_form_state.dart';
import 'item_editor.dart';

/// Thanh báo tiến độ chọn món: ai đã có món, ai còn thiếu.
///
/// Chạm vào tên người còn thiếu sẽ nhảy tới hoặc mở chọn món cho riêng người
/// đó — tránh tình trạng quên nhập món cho 1 người và họ bị tính 0đ âm thầm.
class UnassignedStatusBar extends StatelessWidget {
  const UnassignedStatusBar({
    required this.form,
    required this.members,
    required this.onTapMissingMember,
    super.key,
  });

  final BillFormState form;
  final Map<String, Member> members;
  final ValueChanged<String> onTapMissingMember;

  @override
  Widget build(BuildContext context) {
    if (form.participantIds.isEmpty) return const SizedBox.shrink();

    final missing = form.unassignedParticipantIds;
    final total = form.participantCount;
    final assigned = total - missing.length;

    if (missing.isEmpty && form.items.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.s12,
          vertical: AppTheme.s8,
        ),
        decoration: BoxDecoration(
          color: AppColors.creditor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppTheme.radiusButton),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              size: 18,
              color: AppColors.creditor,
            ),
            const SizedBox(width: AppTheme.s8),
            Expanded(
              child: Text(
                'Đủ món cho cả $total người',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.creditor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (missing.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(AppTheme.s12),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: BorderRadius.circular(AppTheme.radiusButton),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.pending_actions_outlined,
                size: 18,
                color: AppColors.warningFg,
              ),
              const SizedBox(width: AppTheme.s8),
              Expanded(
                child: Text(
                  'Đã chọn món: $assigned/$total người · Chưa có món:',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.warningFg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.s8),
          Wrap(
            spacing: AppTheme.s8,
            runSpacing: AppTheme.s8,
            children: [
              for (final id in missing)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(members[id]?.displayName ?? '?'),
                  onPressed: () => onTapMissingMember(id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Giao diện chọn món **theo từng người** — tối ưu cho hóa đơn ăn trưa.
///
/// Mỗi người tham gia là một thẻ; chạm vào người sẽ bung ngay danh sách chip
/// món có sẵn (sắp xếp theo tần suất gọi gần đây, không mở bottom sheet và
/// không bật bàn phím). Vẫn lưu xuống cùng danh sách `BillItem` (tự gộp các
/// món trùng tên & giá) nên không đụng tới split engine hay lược đồ DB.
class PersonItemAssigner extends ConsumerStatefulWidget {
  const PersonItemAssigner({
    required this.form,
    required this.members,
    required this.onChanged,
    super.key,
    this.focusedMemberId,
  });

  final BillFormState form;
  final Map<String, Member> members;
  final ValueChanged<BillFormState> onChanged;

  /// Cho phép widget cha chủ động mở một người cụ thể (ví dụ khi chạm chip
  /// ở thanh "Chưa có món").
  final String? focusedMemberId;

  @override
  ConsumerState<PersonItemAssigner> createState() => _PersonItemAssignerState();
}

class _PersonItemAssignerState extends ConsumerState<PersonItemAssigner> {
  String? _expandedId;
  bool _autoAdvance = true;

  @override
  void initState() {
    super.initState();
    _expandedId =
        widget.focusedMemberId ??
        widget.form.unassignedParticipantIds.firstOrNull ??
        widget.form.participantIds.firstOrNull;
  }

  @override
  void didUpdateWidget(covariant PersonItemAssigner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusedMemberId != null &&
        widget.focusedMemberId != oldWidget.focusedMemberId) {
      _expandedId = widget.focusedMemberId;
    } else if (_expandedId != null &&
        !widget.form.participantIds.contains(_expandedId)) {
      _expandedId =
          widget.form.unassignedParticipantIds.firstOrNull ??
          widget.form.participantIds.firstOrNull;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presets = ref.watch(rankedItemPresetsProvider);
    final pricedPresets = [
      for (final preset in presets)
        if (preset.unitPrice > 0) preset,
    ];
    final participants = [
      for (final id in widget.form.participantIds)
        if (widget.members[id] != null) widget.members[id]!,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (participants.length > 1) ...[
          Wrap(
            spacing: AppTheme.s8,
            runSpacing: AppTheme.s4,
            children: [
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Tự chuyển người'),
                selected: _autoAdvance,
                onSelected: (value) => setState(() => _autoAdvance = value),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.s8),
        ],
        for (final member in participants) ...[
          _PersonCard(
            member: member,
            isPayer: widget.form.payerId == member.id,
            isExpanded: _expandedId == member.id,
            entries: widget.form.itemsForMember(member.id),
            memberTotal: widget.form.memberItemsTotal(member.id),
            presets: pricedPresets,
            nextUnassignedName: _nextUnassignedName(member.id),
            onToggleExpand: () => setState(
              () => _expandedId = _expandedId == member.id ? null : member.id,
            ),
            onTapPreset: (preset) {
              final wasUnassigned = widget.form
                  .itemsForMember(member.id)
                  .isEmpty;
              final nextForm = widget.form.assignItemToMember(
                memberId: member.id,
                name: preset.name,
                unitPrice: preset.unitPrice,
              );
              widget.onChanged(nextForm);
              final nextId = ItemAssignerLogic.nextMemberAfterAssign(
                participantIds: nextForm.participantIds,
                unassignedIdsAfter: nextForm.unassignedParticipantIds,
                currentMemberId: member.id,
                wasUnassigned: wasUnassigned,
                autoAdvance: _autoAdvance,
              );
              if (nextId != _expandedId) {
                setState(() => _expandedId = nextId);
              }
            },
            onLongPressPreset: _togglePinPreset,
            onIncrementItem: (name, unitPrice) {
              widget.onChanged(
                widget.form.assignItemToMember(
                  memberId: member.id,
                  name: name,
                  unitPrice: unitPrice,
                ),
              );
            },
            onDecrementItem: (itemId) {
              widget.onChanged(
                widget.form.decrementMemberItem(
                  itemId: itemId,
                  memberId: member.id,
                ),
              );
            },
            onAddCustom: () => _addCustomItemFor(context, participants, member),
            onNextUnassigned: () => _jumpToNextUnassigned(member.id),
          ),
          const SizedBox(height: AppTheme.s8),
        ],

        if (pricedPresets.isNotEmpty && participants.length > 1) ...[
          const SizedBox(height: AppTheme.s4),
          Text(
            'Món chung (+1 phần cho cả ${participants.length} người)',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppTheme.s8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final preset in pricedPresets.take(8)) ...[
                  ActionChip(
                    avatar: const Icon(Icons.group_add_outlined, size: 16),
                    label: Text(
                      '${preset.name} · ${preset.unitPrice.toVndCompact()}',
                    ),
                    onPressed: () => widget.onChanged(
                      widget.form.assignSharedItemToAll(
                        name: preset.name,
                        unitPrice: preset.unitPrice,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTheme.s8),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  String? _nextUnassignedId(String currentId) {
    final missing = widget.form.unassignedParticipantIds;
    for (final id in missing) {
      if (id != currentId) return id;
    }
    return null;
  }

  String? _nextUnassignedName(String currentId) {
    final id = _nextUnassignedId(currentId);
    if (id == null) return null;
    return widget.members[id]?.displayName;
  }

  void _jumpToNextUnassigned(String currentId) {
    final nextId = _nextUnassignedId(currentId);
    if (nextId != null) {
      setState(() => _expandedId = nextId);
    }
  }

  Future<void> _addCustomItemFor(
    BuildContext context,
    List<Member> participants,
    Member target,
  ) async {
    final wasUnassigned = widget.form.itemsForMember(target.id).isEmpty;
    final item = await ItemEditorSheet.show(
      context,
      participants: participants,
      initialUserIds: {target.id},
    );
    if (!mounted || item == null) return;

    final nextForm = widget.form.addItem(item);
    widget.onChanged(nextForm);
    final nextId = ItemAssignerLogic.nextMemberAfterAssign(
      participantIds: nextForm.participantIds,
      unassignedIdsAfter: nextForm.unassignedParticipantIds,
      currentMemberId: target.id,
      wasUnassigned: wasUnassigned,
      autoAdvance: _autoAdvance,
    );
    if (nextId != _expandedId) {
      setState(() => _expandedId = nextId);
    }
  }

  Future<void> _togglePinPreset(ItemPreset preset) async {
    final result = await ref
        .read(itemPresetsProvider.notifier)
        .togglePinned(preset);
    if (!mounted) return;

    result.when(
      ok: (updated) => AppSnackBar.success(
        context,
        updated.isPinned
            ? 'Đã đưa "${updated.name}" lên đầu danh sách'
            : 'Đã bỏ ghim "${updated.name}"',
      ),
      err: (error) => AppSnackBar.error(context, error.message),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.member,
    required this.isPayer,
    required this.isExpanded,
    required this.entries,
    required this.memberTotal,
    required this.presets,
    required this.nextUnassignedName,
    required this.onToggleExpand,
    required this.onTapPreset,
    required this.onLongPressPreset,
    required this.onIncrementItem,
    required this.onDecrementItem,
    required this.onAddCustom,
    required this.onNextUnassigned,
  });

  final Member member;
  final bool isPayer;
  final bool isExpanded;
  final List<({BillItem item, int portions})> entries;
  final int memberTotal;
  final List<ItemPreset> presets;
  final String? nextUnassignedName;
  final VoidCallback onToggleExpand;
  final ValueChanged<ItemPreset> onTapPreset;
  final ValueChanged<ItemPreset> onLongPressPreset;
  final void Function(String name, int unitPrice) onIncrementItem;
  final ValueChanged<String> onDecrementItem;
  final VoidCallback onAddCustom;
  final VoidCallback onNextUnassigned;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        side: isExpanded
            ? BorderSide(color: scheme.primary, width: 1.5)
            : BorderSide.none,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggleExpand,
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.s12,
                vertical: AppTheme.s8,
              ),
              child: Row(
                children: [
                  MemberAvatar.small(
                    name: member.displayName,
                    color: member.avatarColor,
                  ),
                  const SizedBox(width: AppTheme.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                member.displayName,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (isPayer) ...[
                              const SizedBox(width: AppTheme.s8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Trả trước',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (entries.isEmpty)
                          Text(
                            'Chưa chọn món',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    memberTotal == 0 ? '0 đ' : memberTotal.toVnd(),
                    style: MoneyTextStyle.small.copyWith(
                      color: memberTotal == 0
                          ? scheme.onSurfaceVariant
                          : scheme.primary,
                    ),
                  ),
                  const SizedBox(width: AppTheme.s4),
                  Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),

          if (entries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.s12,
                0,
                AppTheme.s12,
                AppTheme.s8,
              ),
              child: Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s4,
                children: [
                  for (final entry in entries)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        entry.portions > 1
                            ? '${entry.item.name} ×${entry.portions}'
                            : '${entry.item.name} · '
                                  '${entry.item.unitPrice.toVndCompact()}',
                      ),
                      onPressed: () => onIncrementItem(
                        entry.item.name,
                        entry.item.unitPrice,
                      ),
                      onDeleted: () => onDecrementItem(entry.item.id),
                      deleteButtonTooltipMessage: 'Giảm 1 phần',
                    ),
                ],
              ),
            ),

          if (isExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppTheme.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (presets.isNotEmpty) ...[
                    Text(
                      'Chạm để thêm · Giữ để ghim lên đầu',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppTheme.s8),
                    Wrap(
                      spacing: AppTheme.s8,
                      runSpacing: AppTheme.s4,
                      children: [
                        for (final preset in presets.take(12))
                          GestureDetector(
                            onLongPress: () => onLongPressPreset(preset),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: preset.isPinned
                                  ? const Icon(
                                      Icons.star,
                                      size: 14,
                                      color: Colors.amber,
                                    )
                                  : null,
                              label: Text(
                                '${preset.name} · '
                                '${preset.unitPrice.toVndCompact()}',
                              ),
                              onPressed: () => onTapPreset(preset),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppTheme.s8),
                  ],
                  Wrap(
                    spacing: AppTheme.s8,
                    runSpacing: AppTheme.s8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onAddCustom,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Món khác'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                        ),
                      ),
                      if (entries.isNotEmpty && nextUnassignedName != null)
                        FilledButton.tonalIcon(
                          onPressed: onNextUnassigned,
                          icon: const Icon(Icons.arrow_forward, size: 18),
                          label: Text('Tiếp: $nextUnassignedName'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
