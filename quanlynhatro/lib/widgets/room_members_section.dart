import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/constants.dart';
import '../models/room_member.dart';
import '../providers/app_state.dart';
import '../screens/tenants/room_member_form_screen.dart';

/// Danh sách "Người ở cùng" của một khách: thêm / sửa / xóa.
class RoomMembersSection extends StatefulWidget {
  final int tenantId;
  const RoomMembersSection({super.key, required this.tenantId});

  @override
  State<RoomMembersSection> createState() => _RoomMembersSectionState();
}

class _RoomMembersSectionState extends State<RoomMembersSection> {
  List<RoomMember> _members = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(RoomMembersSection old) {
    super.didUpdateWidget(old);
    if (old.tenantId != widget.tenantId) _load();
  }

  Future<void> _load() async {
    final list =
        await context.read<AppState>().memberRepo.listByTenant(widget.tenantId);
    if (mounted) {
      setState(() {
        _members = list;
        _loaded = true;
      });
    }
  }

  Future<void> _open([RoomMember? m]) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            RoomMemberFormScreen(tenantId: widget.tenantId, member: m)));
    if (mounted) await _load();
  }

  Future<void> _delete(RoomMember m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa người ở cùng?'),
        content: Text('Xóa ${m.fullName} và ảnh CCCD (nếu có)?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<AppState>().memberRepo.delete(m.id!);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('Người ở cùng',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _open(),
              icon: const Icon(Icons.person_add_alt, size: 18),
              label: const Text('Thêm'),
            ),
          ],
        ),
        if (_loaded && _members.isEmpty)
          const Text('Chưa có người ở cùng.',
              style: TextStyle(color: AppColors.textSecondary)),
        for (final m in _members)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const CircleAvatar(
                radius: 16, child: Icon(Icons.person_outline, size: 18)),
            title: Text(m.fullName),
            subtitle: Text([
              if ((m.phone ?? '').isNotEmpty) m.phone!,
              if ((m.idCard ?? '').isNotEmpty) 'CCCD ${m.idCard}',
              if (m.idFrontPath != null || m.idBackPath != null) 'có ảnh CCCD',
            ].join(' • ')),
            onTap: () => _open(m),
            trailing: IconButton(
              tooltip: 'Xóa',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () => _delete(m),
            ),
          ),
      ],
    );
  }
}
