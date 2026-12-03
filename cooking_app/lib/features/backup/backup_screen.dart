import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/time_format.dart';
import '../../data/backup_providers.dart';
import '../../data/backup_service.dart';
import '../../data/plan_providers.dart';
import '../../models/backup_data.dart';

/// Sao lưu & khôi phục bằng file JSON (thay cho đồng bộ cloud, PLAN_PHASE2 §5.3).
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;
  String? _message;
  bool _isError = false;

  void _report(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _isError = error;
    });
  }

  Future<void> _export() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final file = await ref.read(backupServiceProvider).export();
      await ref
          .read(shareServiceProvider)
          .shareTextFile(
            file.fileName,
            file.content,
            subject: 'Sao lưu Bếp Nhà AI',
          );
      _report(
        'Đã tạo ${file.fileName}. Hãy lưu file ở nơi an toàn (Zalo, Drive…).',
      );
    } on Object {
      _report('Không tạo được file sao lưu. Hãy thử lại.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final service = ref.read(backupServiceProvider);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final picked = await ref.read(backupFilePickerProvider).pick();
      if (picked == null) return;
      final data = await service.load(picked);
      if (!mounted) return;
      final mode = await _chooseMode(data);
      if (mode == null || !mounted) return;
      final result = await service.restore(data, mode);
      if (!mounted) return;
      refreshAfterRestore(ref);
      // Không chặn thông báo kết quả: bù tiến độ học chạy nền rồi tự làm mới.
      unawaited(backfillSkillsAfterRestore(ref));
      _report(_summary(result, mode));
    } on BackupFormatException catch (e) {
      _report(e.message, error: true);
    } on RestoreFailedException catch (e) {
      _report(e.message, error: true);
    } on Object {
      _report(
        'Không đọc được file này. Hãy chọn lại file sao lưu.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _summary(RestoreResult r, RestoreMode mode) {
    final parts = <String>[
      if (r.recipes > 0) '${r.recipes} món',
      if (r.pantry > 0) '${r.pantry} đồ trong tủ lạnh',
      if (r.mealPlan > 0) '${r.mealPlan} món trong thực đơn',
      if (r.shopping > 0) '${r.shopping} dòng đi chợ',
      if (r.cookingLogs > 0) '${r.cookingLogs} lần nấu',
      if (r.skillProgress > 0) '${r.skillProgress} kỹ năng đã học',
    ];
    final head = mode == RestoreMode.replace
        ? 'Đã thay thế dữ liệu bằng file sao lưu'
        : 'Đã gộp file sao lưu vào dữ liệu hiện có';
    final body = parts.isEmpty ? 'không có mục mới' : parts.join(', ');
    final skip = r.skipped > 0 ? ' (bỏ qua ${r.skipped} mục đã có)' : '';
    return '$head: $body$skip.';
  }

  /// Gộp / Thay thế (Thay thế phải xác nhận 2 lần). null = huỷ.
  Future<RestoreMode?> _chooseMode(BackupData data) async {
    final when = data.exportedAtMs > 0
        ? formatDateTimeVi(
            DateTime.fromMillisecondsSinceEpoch(data.exportedAtMs),
          )
        : 'không rõ';
    final choice = await showDialog<RestoreMode>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Khôi phục từ file sao lưu'),
        content: Text(
          'File xuất lúc $when gồm ${data.recipes.length} món, '
          '${data.pantry.length} đồ trong tủ lạnh, ${data.mealPlan.length} món '
          'trong thực đơn, ${data.shopping.length} dòng đi chợ, '
          '${data.cookingLogs.length} lần nấu.\n\n'
          'Gộp: giữ dữ liệu hiện tại, chỉ thêm phần chưa có.\n'
          'Thay thế: xoá dữ liệu hiện tại rồi dùng đúng nội dung file.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Huỷ'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(RestoreMode.replace),
            child: const Text('Thay thế'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(RestoreMode.merge),
            child: const Text('Gộp'),
          ),
        ],
      ),
    );
    if (choice != RestoreMode.replace || !mounted) return choice;
    return await _confirmReplace() ? RestoreMode.replace : null;
  }

  /// Hai hộp thoại liên tiếp trước khi xoá dữ liệu người dùng.
  Future<bool> _confirmReplace() async {
    Future<bool> ask(String title, String body, String yes) async =>
        await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Không, giữ nguyên'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(yes),
              ),
            ],
          ),
        ) ??
        false;
    final first = await ask(
      'Thay thế toàn bộ dữ liệu?',
      'Món tự thêm, tủ lạnh, thực đơn, đi chợ, nhật ký và hồ sơ gia đình hiện '
          'tại sẽ bị xoá và thay bằng nội dung file.',
      'Tiếp tục',
    );
    if (!first || !mounted) return false;
    return ask(
      'Xác nhận lần cuối',
      'Việc này không hoàn tác được. Bạn chắc chắn muốn thay thế toàn bộ dữ liệu?',
      'Thay thế ngay',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sao lưu & khôi phục')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Chưa có đồng bộ qua mạng. Để chuyển dữ liệu sang máy khác, hãy xuất '
            'file sao lưu rồi khôi phục ở máy mới.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sao lưu', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  const Text(
                    'File gồm: món tự thêm / AI đã lưu, món yêu thích, tủ lạnh, '
                    'thực đơn, đi chợ, nhật ký (không kèm ảnh), hồ sơ gia đình và '
                    'model AI. File KHÔNG chứa API Key.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _busy ? null : _export,
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Xuất & chia sẻ file sao lưu'),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Khôi phục', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  const Text(
                    'Chọn file bepnha-backup-….json. Sau khi khôi phục, cần nhập '
                    'lại API Key trên máy mới. Ảnh nhật ký không nằm trong file.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _busy ? null : _restore,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Chọn file sao lưu'),
                  ),
                ],
              ),
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_message != null)
            Card(
              color: _isError
                  ? theme.colorScheme.errorContainer
                  : theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_message!, style: theme.textTheme.bodyLarge),
              ),
            ),
        ],
      ),
    );
  }
}
