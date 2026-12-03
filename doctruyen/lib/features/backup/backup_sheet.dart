import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/data_providers.dart';
import '../../services/backup_service.dart';
import '../ai/ai_settings_provider.dart';
import '../library/library_provider.dart';
import '../settings/settings_provider.dart';

/// Mở bảng Sao lưu & Phục hồi dữ liệu (lưu trực tiếp lên Google Drive hoặc máy
/// qua hộp thoại tệp hệ thống Android — không cần đăng nhập OAuth phức tạp).
Future<void> showBackupSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _BackupSheet(),
  );
}

class _BackupSheet extends ConsumerStatefulWidget {
  const _BackupSheet();

  @override
  ConsumerState<_BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends ConsumerState<_BackupSheet> {
  bool _includeApiKey = false;
  bool _busy = false;
  String? _status;
  bool _statusError = false;

  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _statusError = false;
    });
    try {
      final svc = ref.read(backupServiceProvider);
      final bytes = await svc.exportBytes(includeApiKey: _includeApiKey);
      final name = svc.suggestedFileName();
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Lưu bản sao lưu (chọn Google Drive hoặc Bộ nhớ máy)',
        fileName: name,
        bytes: bytes,
        mimeType: 'application/octet-stream',
      );
      if (!mounted) return;
      if (saved == null) {
        setState(() {
          _busy = false;
          _status = 'Đã hủy sao lưu.';
        });
        return;
      }
      final kb = (bytes.length / 1024).toStringAsFixed(0);
      setState(() {
        _busy = false;
        _status = 'Đã lưu bản sao lưu "$name" (~$kb KB) thành công!';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusError = true;
          _status = 'Sao lưu thất bại: $e';
        });
      }
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _statusError = false;
    });
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);
      final path = picked?.path;
      if (picked == null || path == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final bytes = await File(path).readAsBytes();

      final info = BackupService.inspect(bytes);
      if (!mounted) return;
      final confirmed = await _confirmRestore(info, picked.name);
      if (confirmed != true || !mounted) {
        setState(() => _busy = false);
        return;
      }

      await ref.read(backupServiceProvider).restore(bytes);
      ref.invalidate(settingsProvider);
      ref.invalidate(aiSettingsProvider);
      await ref.read(libraryProvider.notifier).refresh();

      if (!mounted) return;
      setState(() {
        _busy = false;
        _status =
            'Đã phục hồi thành công: ${info.bookCount} truyện, '
            '${info.chapterCount} chương, ${info.bookmarkCount} dấu trang.';
      });
    } on BackupException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusError = true;
          _status = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusError = true;
          _status = 'Phục hồi thất bại: $e';
        });
      }
    }
  }

  Future<bool?> _confirmRestore(BackupInfo info, String fileName) {
    final when = info.exportedAt == null
        ? 'Không rõ thời gian'
        : DateFormat('dd/MM/yyyy HH:mm').format(info.exportedAt!.toLocal());
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận phục hồi?'),
        content: Text(
          'Tệp: $fileName\n'
          'Sao lưu lúc: $when\n'
          '• ${info.bookCount} bộ truyện (kèm Hồ sơ AI & tiến độ đọc)\n'
          '• ${info.chapterCount} chương\n'
          '• ${info.bookmarkCount} dấu trang\n'
          '• ${info.statsDayCount} ngày thống kê đọc\n'
          '${info.hasApiKey ? '• Có kèm Gemini API Key\n' : ''}\n'
          'Phục hồi sẽ ghi đè toàn bộ dữ liệu hiện tại trên máy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Phục hồi'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sao lưu & Phục hồi (Google Drive)',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Đóng gói toàn bộ truyện (kể cả truyện AI, Hồ sơ truyện, tiến độ đọc, dấu trang, thống kê và cài đặt) thành tệp .dtbackup. Khi bấm Lưu hoặc Phục hồi, chọn Google Drive trong trình chọn tệp của Android.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bao gồm Gemini API Key'),
              subtitle: const Text(
                'Tắt nếu bạn lưu vào thư mục chia sẻ với người khác',
              ),
              value: _includeApiKey,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _includeApiKey = v),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _export,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: const Text('Sao lưu lên Google Drive / Máy'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _restore,
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Phục hồi từ Google Drive / Máy'),
            ),
            if (_status != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _statusError
                      ? scheme.errorContainer
                      : scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _status!,
                  style: TextStyle(
                    color: _statusError
                        ? scheme.onErrorContainer
                        : scheme.onPrimaryContainer,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
