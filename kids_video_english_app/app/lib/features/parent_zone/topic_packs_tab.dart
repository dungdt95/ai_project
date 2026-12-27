import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/pack_installer.dart';
import '../../domain/models/video_topic.dart';
import '../common/topic_icon.dart';

/// Tab "Chủ đề": nạp gói từ file, xem và gỡ các gói đã nạp.
class TopicPacksTab extends ConsumerStatefulWidget {
  const TopicPacksTab({super.key});

  @override
  ConsumerState<TopicPacksTab> createState() => _TopicPacksTabState();
}

class _TopicPacksTabState extends ConsumerState<TopicPacksTab> {
  /// Đang nạp/gỡ: chặn thao tác đồng thời.
  bool _busy = false;

  Future<void> _install() async {
    if (_busy) return;
    setState(() => _busy = true);
    final picker = ref.read(packFilePickerProvider);
    final messenger = ScaffoldMessenger.of(context);
    var dialogOpen = false;
    try {
      final String? path;
      try {
        path = await picker.pickPackFile();
      } catch (e) {
        debugPrint('Lỗi mở bộ chọn file: $e');
        if (mounted) await _showError('Không mở được bộ chọn file.');
        return;
      }
      if (path == null) return; // Hủy chọn (hoặc không lấy được đường dẫn).
      if (path.isEmpty) {
        if (mounted) {
          await _showError('Không đọc được file đã chọn. Hãy thử lại.');
        }
        return;
      }
      if (!mounted) return;

      final installer = await ref.read(packInstallerProvider.future);
      final installedBefore = {
        for (final t in await installer.listInstalled()) t.id,
      };
      final builtInBefore = {
        for (final t
            in ref.read(topicsProvider).asData?.value.topics ??
                const <VideoTopic>[])
          if (t.origin == TopicOrigin.builtIn) t.id,
      };
      if (!mounted) return;

      dialogOpen = true;
      _showProgress();
      final VideoTopic topic;
      try {
        topic = await installer.installFromFile(path);
      } finally {
        if (mounted && dialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
        }
        dialogOpen = false;
      }
      bumpDataVersion(ref);
      final note = installedBefore.contains(topic.id)
          ? ' (đã ghi đè gói cũ cùng mã)'
          : builtInBefore.contains(topic.id)
          ? ' (đã thay bản có sẵn)'
          : '';
      messenger.showSnackBar(
        SnackBar(content: Text('Đã nạp chủ đề ${_title(topic)}$note')),
      );
    } on PackException catch (e) {
      if (mounted) await _showError(e.message);
    } catch (e) {
      debugPrint('Lỗi nạp gói: $e');
      if (mounted) {
        await _showError(
          'Không nạp được chủ đề. Hãy kiểm tra file rồi thử lại.',
        );
      }
    } finally {
      await picker.clearTemporaryFiles();
      if (mounted) setState(() => _busy = false);
    }
  }

  // Hộp thoại tiến trình không thể đóng; đóng bằng pop sau khi cài xong.
  void _showProgress() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Expanded(child: Text('Đang nạp chủ đề...')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showError(String message) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.error_outline_rounded),
        title: const Text('Không nạp được chủ đề'),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  Future<void> _uninstall(VideoTopic topic) async {
    if (_busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa chủ đề ${_title(topic)}?'),
        content: const Text(
          'Chủ đề sẽ bị gỡ khỏi máy. Tiến độ của bé vẫn được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final installer = await ref.read(packInstallerProvider.future);
      await installer.uninstall(topic.id);
      bumpDataVersion(ref);
      messenger.showSnackBar(
        SnackBar(content: Text('Đã xóa chủ đề ${_title(topic)}')),
      );
    } catch (e) {
      debugPrint('Lỗi xóa gói: $e');
      if (mounted) await _showError('Không xóa được chủ đề. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final installed = ref.watch(installedPacksProvider);
    final issues =
        ref.watch(topicsProvider).asData?.value.issues ?? const <String>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          onPressed: _busy ? null : _install,
          icon: const Icon(Icons.file_open_rounded),
          label: const Text('Nạp chủ đề từ file (.kvpack/.zip)'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
        ),
        const SizedBox(height: 8),
        Text(
          'Chép file .kvpack vào điện thoại (Tải về/Download) rồi bấm Nạp.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (issues.isNotEmpty) ...[
          const SizedBox(height: 16),
          _IssuesBox(issues: issues),
        ],
        const SizedBox(height: 16),
        Text(
          'Chủ đề đã nạp',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        installed.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) {
            debugPrint('Lỗi đọc danh sách gói: $e');
            return Column(
              children: [
                const Text('Chưa đọc được danh sách chủ đề đã nạp.'),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(installedPacksProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                ),
              ],
            );
          },
          data: (list) {
            if (list.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Chưa nạp chủ đề nào.'),
              );
            }
            return Column(
              children: [
                for (final t in list)
                  _PackTile(
                    topic: t,
                    onDelete: _busy ? null : () => _uninstall(t),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

String _title(VideoTopic t) => t.titleVi.isEmpty ? t.titleEn : t.titleVi;

class _PackTile extends StatelessWidget {
  const _PackTile({required this.topic, required this.onDelete});

  final VideoTopic topic;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final hasVideo = topic.video != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: SizedBox(
          width: 44,
          height: 44,
          child: TopicIcon(topic: topic, size: 44),
        ),
        title: Text(
          _title(topic),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${topic.id}\n${topic.words.length} từ - '
          '${hasVideo ? 'có video' : 'không có video'}',
        ),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: 'Xóa ${_title(topic)}',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: onDelete,
        ),
      ),
    );
  }
}

class _IssuesBox extends StatelessWidget {
  const _IssuesBox({required this.issues});

  final List<String> issues;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Gói bị lỗi, không hiển thị cho bé',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final i in issues)
            Text('- $i', style: TextStyle(color: scheme.onErrorContainer)),
        ],
      ),
    );
  }
}
