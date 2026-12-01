import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../models/room_member.dart';
import '../../providers/app_state.dart';
import '../../services/doc_photo_service.dart';
import '../../services/media_store.dart';
import '../../widgets/doc_photo_widgets.dart';

/// Thêm/sửa người ở cùng. Ảnh CCCD (tùy chọn) được giữ trong bộ nhớ và chỉ
/// ghi ra file khi bấm Lưu (lúc đó mới có id để đặt tên file).
class RoomMemberFormScreen extends StatefulWidget {
  final int tenantId;
  final RoomMember? member;
  const RoomMemberFormScreen(
      {super.key, required this.tenantId, this.member});

  @override
  State<RoomMemberFormScreen> createState() => _RoomMemberFormScreenState();
}

class _RoomMemberFormScreenState extends State<RoomMemberFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _idCard;
  late final TextEditingController _notes;
  final _service = DocPhotoService();

  // Ảnh: đường dẫn hiện có + ảnh mới chờ ghi + ảnh cũ chờ xóa khi Lưu.
  String? _front;
  String? _back;
  Uint8List? _newFront;
  Uint8List? _newBack;
  bool _removeFront = false;
  bool _removeBack = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _name = TextEditingController(text: m?.fullName ?? '');
    _phone = TextEditingController(text: m?.phone ?? '');
    _idCard = TextEditingController(text: m?.idCard ?? '');
    _notes = TextEditingController(text: m?.notes ?? '');
    _front = m?.idFrontPath;
    _back = m?.idBackPath;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _idCard.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _nullIfEmpty(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repo = context.read<AppState>().memberRepo;
      final old = widget.member;
      var m = RoomMember(
        id: old?.id,
        tenantId: widget.tenantId,
        fullName: _name.text.trim(),
        phone: _nullIfEmpty(_phone.text),
        idCard: _nullIfEmpty(_idCard.text),
        notes: _nullIfEmpty(_notes.text),
        idFrontPath: _removeFront ? null : _front,
        idBackPath: _removeBack ? null : _back,
      );
      final id = old == null ? await repo.insert(m) : old.id!;
      if (old != null) await repo.update(m);
      m = m.copyWith(id: id);

      final toDelete = <String>[];
      if ((_removeFront || _newFront != null) && old?.idFrontPath != null) {
        toDelete.add(old!.idFrontPath!);
      }
      if ((_removeBack || _newBack != null) && old?.idBackPath != null) {
        toDelete.add(old!.idBackPath!);
      }
      if (_newFront != null) {
        m = m.copyWith(
            idFrontPath: await _service.saveMemberDoc(id, true, _newFront!));
      }
      if (_newBack != null) {
        m = m.copyWith(
            idBackPath: await _service.saveMemberDoc(id, false, _newBack!));
      }
      await repo.update(m);
      for (final p in toDelete) {
        await MediaStore.instance.delete(p);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Không lưu được. Hãy thử lại.')));
      }
    }
  }

  Widget _photo(String label, bool front) {
    final path = front ? _front : _back;
    final removed = front ? _removeFront : _removeBack;
    final pending = front ? _newFront : _newBack;
    return DocPhotoSlot(
      label: label,
      // Ảnh mới chưa ghi file: hiện ô "đã chọn" bằng trạng thái; ảnh cũ nếu chưa bị xóa.
      relPath: (pending != null || removed) ? null : path,
      onBytes: (b) async {
        setState(() {
          if (front) {
            _newFront = b;
            _removeFront = false;
          } else {
            _newBack = b;
            _removeBack = false;
          }
        });
      },
      onRemove: () async {
        setState(() {
          if (front) {
            _newFront = null;
            _removeFront = true;
          } else {
            _newBack = null;
            _removeBack = true;
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.member == null
              ? 'Thêm người ở cùng'
              : 'Sửa người ở cùng')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Họ tên *'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Bắt buộc' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9 +\-]'))
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _idCard,
              decoration: const InputDecoration(labelText: 'CCCD/CMND'),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            const Text('Ảnh CCCD (không bắt buộc)',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _photo('Mặt trước', true),
                _photo('Mặt sau', false),
              ],
            ),
            if (_newFront != null || _newBack != null)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Ảnh mới đã chọn, sẽ được lưu khi bấm Lưu.',
                    style: TextStyle(fontSize: 12, color: Colors.green)),
              ),
            const SizedBox(height: 4),
            const Text(kDocPhotoNote,
                style:
                    TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save),
              label: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }
}
