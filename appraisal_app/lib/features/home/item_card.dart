import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/item_repository.dart';
import '../shared/photo_image.dart';
import '../shared/status_tone.dart';

/// Tên hiển thị: tên hồ sơ, hoặc "Bản nháp – (tên danh mục)" khi chưa đặt tên.
String itemDisplayTitle(ItemSummary s, String? categoryName) {
  final title = s.item.title.trim();
  if (title.isNotEmpty) return title;
  final name = categoryName ?? 'Hồ sơ';
  final check = s.latestCheck;
  return check == null || check.isDraftLike ? 'Bản nháp – $name' : name;
}

/// Thẻ hồ sơ trong lưới: ảnh đại diện, tên, ngày; chạm để mở, nhấn giữ để thao tác.
class ItemCard extends StatelessWidget {
  const ItemCard({
    super.key,
    required this.summary,
    required this.title,
    required this.categoryIcon,
    required this.onTap,
    required this.onMenu,
  });

  final ItemSummary summary;
  final String title;
  final IconData categoryIcon;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = summary.item;
    final cover = summary.coverPhoto;
    final isDraft = summary.latestCheck?.isDraftLike ?? true;
    final date = DateFormat('dd/MM/yyyy')
        .format(DateTime.fromMillisecondsSinceEpoch(item.updatedAt));
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onMenu,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cover != null)
                    PhotoImage(itemId: item.id, fileName: cover.fileName)
                  else
                    ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: Icon(
                        categoryIcon,
                        size: 40,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (isDraft)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: _Badge(
                        text: 'Bản nháp',
                        color: scheme.tertiaryContainer,
                        onColor: scheme.onTertiaryContainer,
                      ),
                    ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton(
                      tooltip: 'Thao tác',
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.surface.withValues(alpha: 0.7),
                      ),
                      icon: const Icon(Icons.more_vert, size: 20),
                      onPressed: onMenu,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (item.isFavorite)
                        Icon(Icons.star, size: 16, color: scheme.primary),
                    ],
                  ),
                  _StatusLine(label: item.statusLabel, date: date),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.color,
    required this.onColor,
  });

  final String text;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: onColor)),
    );
  }
}

/// Dòng nhãn trạng thái (biểu tượng + chữ + màu) kèm ngày kiểm tra gần nhất.
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.label, required this.date});

  final String? label;
  final String date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = this.label;
    if (label == null) {
      return Text(
        date,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    final style = toneStyle(context, toneForStatusLabel(label));
    return Row(
      children: [
        Icon(style.icon, size: 14, color: style.foreground),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            '$label · $date',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: style.foreground),
          ),
        ),
      ],
    );
  }
}

/// Thẻ cho dòng hồ sơ bị hỏng dữ liệu: chỉ cho phép xoá (sau khi xác nhận).
class BrokenItemCard extends StatelessWidget {
  const BrokenItemCard({
    super.key,
    required this.message,
    required this.onDelete,
  });

  final String message;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(height: 8),
            Text(
              'Hồ sơ bị lỗi dữ liệu',
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Text(
                message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Xoá'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
