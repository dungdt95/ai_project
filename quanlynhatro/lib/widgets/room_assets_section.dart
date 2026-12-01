import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/constants.dart';
import '../models/room_asset.dart';
import '../providers/app_state.dart';

/// Danh sách "Tài sản bàn giao" của phòng: thêm / sửa / xóa.
/// [readOnly] = true chỉ hiển thị (dùng để đối chiếu khi quyết toán trả phòng).
class RoomAssetsSection extends StatefulWidget {
  final int roomId;
  final bool readOnly;
  const RoomAssetsSection(
      {super.key, required this.roomId, this.readOnly = false});

  @override
  State<RoomAssetsSection> createState() => _RoomAssetsSectionState();
}

class _RoomAssetsSectionState extends State<RoomAssetsSection> {
  List<RoomAsset> _assets = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(RoomAssetsSection old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) _load();
  }

  Future<void> _load() async {
    final list =
        await context.read<AppState>().assetRepo.listByRoom(widget.roomId);
    if (mounted) {
      setState(() {
        _assets = list;
        _loaded = true;
      });
    }
  }

  Future<void> _edit([RoomAsset? asset]) async {
    final result = await showDialog<RoomAsset>(
      context: context,
      builder: (_) => _AssetDialog(roomId: widget.roomId, asset: asset),
    );
    if (result == null || !mounted) return;
    final repo = context.read<AppState>().assetRepo;
    if (result.id == null) {
      await repo.insert(result);
    } else {
      await repo.update(result);
    }
    if (mounted) await _load();
  }

  Future<void> _delete(RoomAsset a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tài sản?'),
        content: Text('Xóa "${a.name}" khỏi danh sách tài sản của phòng?'),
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
    await context.read<AppState>().assetRepo.delete(a.id!);
    if (mounted) await _load();
  }

  Color _conditionColor(String c) {
    switch (c) {
      case AssetCondition.broken:
        return AppColors.statusVacant;
      case AssetCondition.worn:
        return Colors.orange.shade800;
      default:
        return AppColors.statusOccupied;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Tài sản bàn giao',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            if (!widget.readOnly)
              TextButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Thêm'),
              ),
          ],
        ),
        if (_loaded && _assets.isEmpty)
          const Text('Chưa ghi nhận tài sản nào.',
              style: TextStyle(color: AppColors.textSecondary)),
        for (final a in _assets)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('${a.name} × ${a.quantity}'),
            subtitle: (a.notes ?? '').isEmpty ? null : Text(a.notes!),
            onTap: widget.readOnly ? null : () => _edit(a),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(a.conditionLabel,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _conditionColor(a.condition))),
                if (!widget.readOnly)
                  IconButton(
                    tooltip: 'Xóa',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () => _delete(a),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AssetDialog extends StatefulWidget {
  final int roomId;
  final RoomAsset? asset;
  const _AssetDialog({required this.roomId, this.asset});

  @override
  State<_AssetDialog> createState() => _AssetDialogState();
}

class _AssetDialogState extends State<_AssetDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _notes;
  late String _condition;

  @override
  void initState() {
    super.initState();
    final a = widget.asset;
    _name = TextEditingController(text: a?.name ?? '');
    _qty = TextEditingController(text: '${a?.quantity ?? 1}');
    _notes = TextEditingController(text: a?.notes ?? '');
    _condition = a?.condition ?? AssetCondition.good;
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final notes = _notes.text.trim();
    Navigator.pop(
      context,
      RoomAsset(
        id: widget.asset?.id,
        roomId: widget.roomId,
        name: _name.text.trim(),
        quantity: int.tryParse(_qty.text.trim()) ?? 1,
        condition: _condition,
        notes: notes.isEmpty ? null : notes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.asset == null ? 'Thêm tài sản' : 'Sửa tài sản'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Tên tài sản (vd: Điều hòa)'),
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Nhập tên tài sản'
                    : null,
              ),
              TextFormField(
                controller: _qty,
                decoration: const InputDecoration(labelText: 'Số lượng'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return (n == null || n < 1) ? 'Số lượng phải từ 1' : null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _condition,
                decoration: const InputDecoration(labelText: 'Tình trạng'),
                items: [
                  for (final c in AssetCondition.all)
                    DropdownMenuItem(
                        value: c, child: Text(AssetCondition.label(c))),
                ],
                onChanged: (v) =>
                    setState(() => _condition = v ?? AssetCondition.good),
              ),
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(labelText: 'Ghi chú'),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy')),
        ElevatedButton(onPressed: _save, child: const Text('Lưu')),
      ],
    );
  }
}
