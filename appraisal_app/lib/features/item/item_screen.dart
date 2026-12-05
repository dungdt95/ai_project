import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/providers.dart';
import '../../models/check.dart';
import '../home/home_providers.dart';
import '../shared/error_view.dart';
import '../shared/photo_image.dart';
import 'item_providers.dart';
import 'result_view.dart';

/// Màn Kết quả / Hồ sơ `/item/:itemId` (M2: chưa có so sánh, giá, hỏi đáp, dòng thời gian).
class ItemScreen extends ConsumerWidget {
  const ItemScreen({super.key, required this.itemId});

  final String itemId;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    ItemDetail detail,
  ) async {
    final item = detail.item;
    final title = TextEditingController(text: item.title);
    final notes = TextEditingController(text: item.notes);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Sửa tên và ghi chú'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('edit_title'),
                  controller: title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Tên hồ sơ'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('edit_notes'),
                  controller: notes,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Ghi chú'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Lưu'),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      await _guard(context, 'Không lưu được thay đổi.', () async {
        await ref
            .read(itemRepositoryProvider)
            .updateInfo(
              item.id,
              title: title.text,
              notes: notes.text.trim(),
              tags: item.tags,
            );
        ref.invalidate(itemDetailProvider(item.id));
        ref.invalidate(itemListProvider);
      });
    } finally {
      title.dispose();
      notes.dispose();
    }
  }

  Future<void> _toggleFavorite(
    BuildContext context,
    WidgetRef ref,
    ItemDetail detail,
  ) => _guard(context, 'Không cập nhật được hồ sơ.', () async {
    await ref
        .read(itemRepositoryProvider)
        .setFavorite(detail.item.id, !detail.item.isFavorite);
    ref.invalidate(itemDetailProvider(detail.item.id));
    ref.invalidate(itemListProvider);
  });

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ItemDetail detail,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá hồ sơ?'),
        content: const Text(
          'Hồ sơ cùng toàn bộ ảnh và kết quả sẽ bị xoá vĩnh viễn khỏi máy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    var deleted = false;
    await _guard(context, 'Không xoá được hồ sơ. Hãy thử lại.', () async {
      try {
        await ref.read(itemRepositoryProvider).deleteItem(detail.item.id);
        deleted = true;
      } finally {
        ref.invalidate(itemListProvider);
      }
    });
    if (deleted && context.mounted) context.go(AppRoutes.home);
  }

  Future<void> _guard(
    BuildContext context,
    String failMessage,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } on Object catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, fallback: failMessage))),
      );
    }
  }

  void _viewPhoto(BuildContext context, ItemDetail detail, int photoIndex) {
    final result = detail.result;
    final photo = detail.photoById(result?.photoIdAt(photoIndex));
    if (photo == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InteractiveViewer(
                child: PhotoImage(
                  itemId: detail.item.id,
                  fileName: photo.fileName,
                  fit: BoxFit.contain,
                  cacheWidth: 1200,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(itemDetailProvider(itemId));
    final detail = async.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          detail == null || detail.item.title.trim().isEmpty
              ? 'Hồ sơ chi tiết'
              : detail.item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (detail != null) ...[
            IconButton(
              tooltip: detail.item.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích',
              icon: Icon(
                detail.item.isFavorite ? Icons.star : Icons.star_border,
              ),
              onPressed: () => _toggleFavorite(context, ref, detail),
            ),
            PopupMenuButton<String>(
              tooltip: 'Thao tác khác',
              onSelected: (v) {
                if (v == 'edit') _edit(context, ref, detail);
                if (v == 'delete') _delete(context, ref, detail);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Sửa tên / ghi chú')),
                PopupMenuItem(value: 'delete', child: Text('Xoá hồ sơ')),
              ],
            ),
          ],
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: friendlyError(e, fallback: 'Không mở được hồ sơ này.'),
          onRetry: () => ref.invalidate(itemDetailProvider(itemId)),
        ),
        data: (d) =>
            _Body(detail: d, onViewPhoto: (i) => _viewPhoto(context, d, i)),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.detail, required this.onViewPhoto});

  final ItemDetail detail;
  final void Function(int photoIndex) onViewPhoto;

  @override
  Widget build(BuildContext context) {
    final result = detail.result;
    final check = detail.check;
    final Widget content;
    if (detail.resultError != null) {
      content = ErrorView(message: detail.resultError ?? '');
    } else if (result == null) {
      content = _NoResult(check: check);
    } else {
      content = ResultView(
        detail: detail,
        result: result,
        onViewPhoto: onViewPhoto,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        if (detail.item.notes.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              detail.item.notes,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        content,
      ],
    );
  }
}

class _NoResult extends StatelessWidget {
  const _NoResult({required this.check});

  final Check? check;

  @override
  Widget build(BuildContext context) {
    final check = this.check;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(Icons.hourglass_empty, size: 48),
          const SizedBox(height: 12),
          const Text(
            'Hồ sơ này chưa có kết quả phân tích.',
            textAlign: TextAlign.center,
          ),
          if (check != null) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.push(AppRoutes.capture(check.id)),
              child: const Text('Mở màn chụp'),
            ),
          ],
        ],
      ),
    );
  }
}
