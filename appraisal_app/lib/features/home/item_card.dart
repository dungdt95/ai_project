import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/item_repository.dart';
import '../shared/photo_image.dart';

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
                  Text(
                    item.statusLabel == null
                        ? date
                        : '${item.statusLabel} · $date',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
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
