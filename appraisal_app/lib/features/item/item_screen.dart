import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/utils/money_format.dart';
import '../../data/providers.dart';
import '../../models/check.dart';
import '../home/home_providers.dart';
import '../shared/error_view.dart';
import '../shared/photo_image.dart';
import 'item_edit_dialog.dart';
import 'item_providers.dart';
import 'result_view.dart';
import 'timeline_section.dart';

/// Màn Kết quả / Hồ sơ `/item/:itemId`: kết quả của lần kiểm tra được chọn (mặc định mới nhất),
/// dòng thời gian, kiểm tra lại, hỏi đáp.
class ItemScreen extends ConsumerWidget {
  const ItemScreen({super.key, required this.itemId});

  final String itemId;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    ItemDetail detail,
  ) async {
    final item = detail.item;
    final showPrice = item.categoryId == 'clothing';
    final edit = await showItemEditDialog(
      context,
      item: item,
      showPrice: showPrice,
    );
    if (edit == null || !context.mounted) return;
    await _guard(context, 'Không lưu được thay đổi.', () async {
      final repo = ref.read(itemRepositoryProvider);
      await repo.updateInfo(
        item.id,
        title: edit.title,
        notes: edit.notes,
        tags: item.tags,
      );
      if (showPrice) {
        await repo.setPurchase(
          item.id,
          price: edit.price,
          currency: edit.currency,
        );
      }
      ref.invalidate(itemDetailProvider(item.id));
      ref.invalidate(itemListProvider);
    });
  }

  /// "Kiểm tra lại": mở lại lượt đang dở hoặc tạo lượt mới rồi sang màn Chụp.
  Future<void> _recheck(
    BuildContext context,
    WidgetRef ref,
    ItemDetail detail,
  ) async {
    // Chặn bấm đúp khi đang tạo nháp / đang ở màn Chụp của lượt này.
    final busy = ref.read(recheckBusyProvider.notifier);
    if (!busy.acquire(detail.item.id)) return;
    try {
      Check? check;
      await _guard(context, 'Không tạo được lần kiểm tra mới.', () async {
        check = await ref
            .read(itemRepositoryProvider)
            .startRecheck(detail.item.id);
      });
      final target = check;
      if (target == null || !context.mounted) return;
      ref.invalidate(itemListProvider);
      await context.push(AppRoutes.capture(target.id));
      ref.invalidate(itemDetailProvider(detail.item.id));
      ref.invalidate(itemListProvider);
    } finally {
      busy.release(detail.item.id);
    }
  }

  Future<void> _deleteCheck(
    BuildContext context,
    WidgetRef ref,
    ItemDetail detail,
    String checkId,
  ) async {
    final entry = detail.timeline
        .where((e) => e.checkId == checkId)
        .firstOrNull;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá lần kiểm tra này?'),
        content: Text(
          'Kết quả và ảnh của lần kiểm tra'
          '${entry == null ? '' : ' ngày ${formatDate(entry.createdAt)}'} '
          'sẽ bị xoá vĩnh viễn khỏi máy. Các lần khác không bị ảnh hưởng.',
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
    await _guard(
      context,
      'Không xoá được lần kiểm tra. Hãy thử lại.',
      () async {
        try {
          await ref.read(itemRepositoryProvider).deleteCheck(checkId);
        } finally {
          ref.invalidate(selectedCheckProvider(detail.item.id));
          ref.invalidate(itemDetailProvider(detail.item.id));
          ref.invalidate(itemListProvider);
        }
      },
    );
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
            if (detail.timeline.isNotEmpty)
              IconButton(
                key: const Key('report_button'),
                tooltip: 'Xuất báo cáo PDF',
                icon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: () => context.push(
                  AppRoutes.report(detail.item.id, checkId: detail.check?.id),
                ),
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
        data: (d) => _Body(
          detail: d,
          onViewPhoto: (i) => _viewPhoto(context, d, i),
          onRecheck: () => _recheck(context, ref, d),
          onChat: () => context.push(AppRoutes.chat(d.item.id)),
          onSelect: (id) => ref
              .read(selectedCheckProvider(d.item.id).notifier)
              .select(id == d.item.latestCheckId ? null : id),
          onDeleteCheck: (id) => _deleteCheck(context, ref, d, id),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.detail,
    required this.onViewPhoto,
    required this.onRecheck,
    required this.onChat,
    required this.onSelect,
    required this.onDeleteCheck,
  });

  final ItemDetail detail;
  final void Function(int photoIndex) onViewPhoto;
  final VoidCallback onRecheck;
  final VoidCallback onChat;
  final void Function(String checkId) onSelect;
  final void Function(String checkId) onDeleteCheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = detail.result;
    final check = detail.check;
    final item = detail.item;
    final category = detail.category;
    final hasResult = detail.timeline.isNotEmpty;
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
    final price = item.purchasePrice;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        if (item.notes.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(item.notes, style: theme.textTheme.bodyMedium),
          ),
        if (price != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Giá mua: ${formatMoney(price, item.purchaseCurrency ?? defaultCurrency)}',
              key: const Key('purchase_price_text'),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        if (hasResult)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('recheck_button'),
                  onPressed: onRecheck,
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    detail.pendingCheck == null
                        ? 'Kiểm tra lại'
                        : 'Tiếp tục kiểm tra dở',
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('chat_button'),
                  onPressed: onChat,
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: const Text('Hỏi thêm'),
                ),
              ],
            ),
          ),
        if (!detail.isViewingLatest && check != null)
          Card(
            color: theme.colorScheme.secondaryContainer,
            child: ListTile(
              leading: const Icon(Icons.history),
              title: Text(
                'Đang xem lần kiểm tra ngày ${formatDate(check.createdAt)}',
              ),
              trailing: TextButton(
                key: const Key('view_latest_button'),
                onPressed: () => onSelect(item.latestCheckId ?? check.id),
                child: const Text('Xem mới nhất'),
              ),
            ),
          ),
        content,
        if (hasResult) ...[
          const SizedBox(height: 12),
          TimelineSection(
            entries: detail.timeline,
            selectedCheckId: check?.id,
            onSelect: onSelect,
            onDelete: onDeleteCheck,
          ),
        ],
        if (hasResult && category != null) ...[
          const SizedBox(height: 12),
          SlotHistoryChips(
            itemId: item.id,
            category: category,
            checks: detail.checks,
            photos: detail.allPhotos,
          ),
        ],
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
