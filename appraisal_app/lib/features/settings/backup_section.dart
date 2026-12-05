import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/backup_service.dart';
import '../../data/providers.dart';

/// Mục "Sao lưu & khôi phục" trong Cài đặt: tạo file zip (DB + ảnh) và khôi phục
/// thay thế toàn bộ dữ liệu sau khi xác nhận. Không gồm API key, model, tiền tệ.
class BackupSection extends ConsumerStatefulWidget {
  const BackupSection({super.key});

  @override
  ConsumerState<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends ConsumerState<BackupSection> {
  bool _busy = false;
  BackupProgress? _progress;
  String? _status;
  bool _statusIsError = false;

  void _setStatus(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _status = message;
      _statusIsError = error;
    });
  }

  void _onProgress(BackupProgress p) {
    if (mounted) setState(() => _progress = p);
  }

  String _size(int bytes) => bytes >= 1024 * 1024
      ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).ceil()} KB';

  Future<void> _create() async {
    if (_busy) return;
    final service = ref.read(backupServiceProvider);
    final share = ref.read(shareServiceProvider);
    setState(() {
      _busy = true;
      _status = null;
      _progress = const BackupProgress('Đang chuẩn bị dữ liệu…');
    });
    try {
      final result = await service.createBackup(onProgress: _onProgress);
      if (!mounted) return;
      final m = result.manifest;
      _setStatus(
        'Đã tạo bản sao lưu: ${m.itemCount} hồ sơ, ${m.photoCount} ảnh '
        '(${_size(result.sizeBytes)}).',
      );
      await share.shareFile(
        path: result.file.path,
        mimeType: 'application/zip',
        subject: 'Sao lưu Giám Định AI',
      );
    } on BackupException catch (e) {
      _setStatus(e.message, error: true);
    } on Object catch (e) {
      debugPrint('Lỗi chia sẻ bản sao lưu: ${e.runtimeType}');
      _setStatus('Không chia sẻ được bản sao lưu. Hãy thử lại.', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<bool> _confirmReplace(BackupManifest manifest) async {
    final at = manifest.createdAtTime;
    final when = at == null
        ? ''
        : ' ngày ${DateFormat('dd/MM/yyyy HH:mm').format(at)}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thay thế toàn bộ dữ liệu?'),
        content: Text(
          'Bản sao lưu$when gồm ${manifest.itemCount} hồ sơ và '
          '${manifest.photoCount} ảnh.\n\n'
          'Toàn bộ hồ sơ, ảnh và kết quả hiện có trên máy sẽ bị thay thế '
          'và không thể hoàn tác. API key và cài đặt không bị ảnh hưởng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            key: const Key('confirm_restore_button'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Thay thế'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _restore() async {
    if (_busy) return;
    final service = ref.read(backupServiceProvider);
    final swap = ref.read(databaseSwapperProvider);
    String? path;
    try {
      path = await ref.read(backupFilePickerProvider).pickBackupFile();
    } on Object catch (e) {
      debugPrint('Lỗi chọn file sao lưu: ${e.runtimeType}');
      _setStatus('Không mở được trình chọn tệp. Hãy thử lại.', error: true);
      return;
    }
    if (path == null || !mounted) return;
    final picked = path;
    setState(() {
      _busy = true;
      _status = null;
      _progress = const BackupProgress('Đang kiểm tra bản sao lưu…');
    });
    try {
      final manifest = await service.inspect(picked);
      if (!mounted) return;
      setState(() => _progress = null);
      if (!await _confirmReplace(manifest) || !mounted) return;
      setState(
        () => _progress = const BackupProgress('Đang thay thế dữ liệu…'),
      );
      final outcome = await service.restore(picked, onProgress: _onProgress);
      if (!mounted) return;
      setState(() => _progress = null);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(
            outcome.restored ? 'Đã khôi phục' : 'Chưa khôi phục được',
          ),
          content: Text(outcome.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
      // Kết nối DB đã đổi (mới hoặc bản cũ được mở lại): dựng lại toàn bộ app với nó.
      swap(outcome.database);
    } on BackupException catch (e) {
      _setStatus(e.message, error: true);
    } on Object catch (e) {
      debugPrint('Lỗi khôi phục: ${e.runtimeType}');
      _setStatus(
        'Không khôi phục được dữ liệu. Dữ liệu hiện tại vẫn được giữ nguyên.',
        error: true,
      );
    } finally {
      await service.discardIfTemporary(picked);
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _progress;
    final status = _status;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Sao lưu & khôi phục', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Sao lưu gồm toàn bộ hồ sơ, ảnh, kết quả và hỏi đáp thành một file zip. '
          'Không gồm API key, model và tiền tệ.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('backup_create_button'),
              onPressed: _busy ? null : _create,
              icon: const Icon(Icons.upload_file),
              label: const Text('Tạo bản sao lưu'),
            ),
            OutlinedButton.icon(
              key: const Key('backup_restore_button'),
              onPressed: _busy ? null : _restore,
              icon: const Icon(Icons.restore),
              label: const Text('Khôi phục từ file'),
            ),
          ],
        ),
        if (progress != null) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: progress.fraction),
          const SizedBox(height: 4),
          Text(progress.message, style: theme.textTheme.bodySmall),
        ],
        if (status != null) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _statusIsError
                    ? Icons.error_outline
                    : Icons.check_circle_outline,
                size: 18,
                color: _statusIsError
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  status,
                  key: const Key('backup_status'),
                  style: TextStyle(
                    color: _statusIsError ? theme.colorScheme.error : null,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
