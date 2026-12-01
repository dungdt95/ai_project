import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../config/constants.dart';
import '../models/tenant.dart';
import '../providers/app_state.dart';
import '../repositories/tenant_repository.dart';
import '../services/doc_photo_service.dart';
import '../services/media_store.dart';
import 'meter_photo_widgets.dart';

const String kDocPhotoNote =
    'Ảnh lưu trong máy và trong file sao lưu. Không gửi cho AI.';

/// Một ô ảnh giấy tờ: thumbnail (chạm để phóng to) + chụp/chọn + xóa.
/// Không tự ghi DB: gọi [onBytes] với ảnh đã nén (cạnh dài 1600) và [onRemove].
class DocPhotoSlot extends StatefulWidget {
  final String label;
  final String? relPath;
  final Future<void> Function(Uint8List bytes) onBytes;
  final Future<void> Function() onRemove;

  const DocPhotoSlot({
    super.key,
    required this.label,
    required this.relPath,
    required this.onBytes,
    required this.onRemove,
  });

  @override
  State<DocPhotoSlot> createState() => _DocPhotoSlotState();
}

class _DocPhotoSlotState extends State<DocPhotoSlot> {
  bool _busy = false;

  Future<void> _pick(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final bytes = await pickAndCompress(context, source,
          maxSide: DocPhotoService.maxSide);
      if (bytes == null || !mounted) return;
      await widget.onBytes(bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Không lưu được ảnh. Hãy thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa ảnh ${widget.label}?'),
        content: const Text('Ảnh sẽ bị xóa khỏi máy.'),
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
    setState(() => _busy = true);
    try {
      await widget.onRemove();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.relPath;
    return SizedBox(
      width: 108,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          if (_busy)
            const SizedBox(
                width: 80,
                height: 80,
                child: Center(
                    child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))))
          else if (path != null)
            MeterThumb(relPath: path, size: 80)
          else
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: const Icon(Icons.add_a_photo_outlined,
                  color: AppColors.textSecondary),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (supportsCamera)
                IconButton(
                  tooltip: 'Chụp ảnh',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.photo_camera_outlined, size: 20),
                  onPressed: _busy ? null : () => _pick(ImageSource.camera),
                ),
              IconButton(
                tooltip: 'Chọn từ thư viện',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.photo_library_outlined, size: 20),
                onPressed: _busy ? null : () => _pick(ImageSource.gallery),
              ),
              if (path != null)
                IconButton(
                  tooltip: 'Xóa ảnh',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline,
                      size: 20, color: Colors.red),
                  onPressed: _busy ? null : _remove,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ảnh giấy tờ của khách: CCCD trước/sau + hợp đồng. Lưu ngay vào DB và
/// `media/docs/` khi chụp/xóa (khách phải đã có id).
class TenantDocsSection extends StatefulWidget {
  final Tenant tenant;
  const TenantDocsSection({super.key, required this.tenant});

  @override
  State<TenantDocsSection> createState() => _TenantDocsSectionState();
}

class _TenantDocsSectionState extends State<TenantDocsSection> {
  late Map<TenantDoc, String?> _paths;
  final _service = DocPhotoService();

  @override
  void initState() {
    super.initState();
    _syncPaths();
  }

  @override
  void didUpdateWidget(TenantDocsSection old) {
    super.didUpdateWidget(old);
    // Màn cha tải lại khách (vd sau khi sửa ở màn khác) -> lấy đường dẫn mới.
    setState(_syncPaths);
  }

  void _syncPaths() {
    final t = widget.tenant;
    _paths = {
      TenantDoc.idFront: t.idFrontPath,
      TenantDoc.idBack: t.idBackPath,
      TenantDoc.contract: t.contractImagePath,
    };
  }

  Future<void> _set(TenantDoc d, Uint8List bytes) async {
    final repo = context.read<AppState>().tenantRepo;
    final id = widget.tenant.id!;
    final old = _paths[d];
    final rel = await _service.saveTenantDoc(id, d, bytes);
    await repo.setDocPath(id, d, rel);
    if (old != null) await MediaStore.instance.delete(old);
    if (mounted) setState(() => _paths[d] = rel);
  }

  Future<void> _clear(TenantDoc d) async {
    final repo = context.read<AppState>().tenantRepo;
    final old = _paths[d];
    await repo.setDocPath(widget.tenant.id!, d, null);
    if (old != null) await MediaStore.instance.delete(old);
    if (mounted) setState(() => _paths[d] = null);
  }

  Widget _slot(String label, TenantDoc d) => DocPhotoSlot(
        label: label,
        relPath: _paths[d],
        onBytes: (b) => _set(d, b),
        onRemove: () => _clear(d),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ảnh giấy tờ',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _slot('CCCD mặt trước', TenantDoc.idFront),
            _slot('CCCD mặt sau', TenantDoc.idBack),
            _slot('Hợp đồng', TenantDoc.contract),
          ],
        ),
        const SizedBox(height: 4),
        const Text(kDocPhotoNote,
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }
}
