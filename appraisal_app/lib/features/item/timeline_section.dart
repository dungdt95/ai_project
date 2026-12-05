import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/category.dart';
import '../../models/check.dart';
import '../../models/check_photo.dart';
import '../../models/timeline.dart';
import '../shared/photo_image.dart';
import 'extra_cards.dart';
import 'result_cards.dart';

String formatDate(int ms) =>
    DateFormat('dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(ms));

/// Dòng thời gian các lần kiểm tra (mới nhất ở trên): ngày, nhãn trạng thái/hạng và
/// xu hướng (mũi tên + chữ). Chạm để xem kết quả lần đó; có thể xoá khi còn ≥ 2 lần.
class TimelineSection extends StatelessWidget {
  const TimelineSection({
    super.key,
    required this.entries,
    required this.selectedCheckId,
    required this.onSelect,
    required this.onDelete,
  });

  final List<TimelineEntry> entries;
  final String? selectedCheckId;
  final void Function(String checkId) onSelect;
  final void Function(String checkId) onDelete;

  @override
  Widget build(BuildContext context) {
    final newestFirst = entries.reversed.toList();
    return ResultCard(
      icon: Icons.timeline,
      title: 'Dòng thời gian (${entries.length} lần)',
      children: [
        for (final e in newestFirst)
          _TimelineTile(
            entry: e,
            isFirst: identical(e, entries.first),
            selected: e.checkId == selectedCheckId,
            canDelete: entries.length > 1,
            onTap: () => onSelect(e.checkId),
            onDelete: () => onDelete(e.checkId),
          ),
      ],
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({
    required this.entry,
    required this.isFirst,
    required this.selected,
    required this.canDelete,
    required this.onTap,
    required this.onDelete,
  });

  final TimelineEntry entry;
  final bool isFirst;
  final bool selected;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = entry.trend;
    final label = !entry.isReadable
        ? 'Kết quả không đọc được'
        : entry.statusLabel ?? 'Không đủ dữ liệu';
    return ListTile(
      key: Key('timeline_${entry.checkId}'),
      contentPadding: EdgeInsets.zero,
      selected: selected,
      selectedTileColor: theme.colorScheme.primaryContainer.withValues(
        alpha: 0.4,
      ),
      onTap: onTap,
      title: Text(formatDate(entry.createdAt)),
      subtitle: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label),
          if (trend != null)
            ToneChip(label: trendText(trend), tone: trendTone(trend))
          else
            Text(
              isFirst ? 'Lần đầu' : 'Chưa so sánh',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
      trailing: canDelete
          ? IconButton(
              tooltip: 'Xoá lần kiểm tra này',
              icon: const Icon(Icons.delete_outline),
              onPressed: onDelete,
            )
          : null,
    );
  }
}

/// Chip từng ô có ảnh ở ≥ 2 lần kiểm tra; chạm để vuốt xem ảnh qua các lần.
class SlotHistoryChips extends StatelessWidget {
  const SlotHistoryChips({
    super.key,
    required this.itemId,
    required this.category,
    required this.checks,
    required this.photos,
  });

  final String itemId;
  final Category category;
  final List<Check> checks;
  final List<CheckPhoto> photos;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];
    for (final slot in category.slots) {
      final history = slotHistory(slot.id, checks: checks, photos: photos);
      if (history.length < 2) continue;
      chips.add(
        ActionChip(
          key: Key('slot_history_${slot.id}'),
          avatar: const Icon(Icons.collections_outlined, size: 18),
          label: Text('${slot.title} (${history.length})'),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => SlotHistoryDialog(
              itemId: itemId,
              title: slot.title,
              history: history,
            ),
          ),
        ),
      );
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return ResultCard(
      icon: Icons.photo_library_outlined,
      title: 'Ảnh cùng ô qua các lần',
      children: [Wrap(spacing: 8, runSpacing: 8, children: chips)],
    );
  }
}

/// Vuốt ngang xem ảnh cùng một ô theo thời gian, kèm ngày chụp.
class SlotHistoryDialog extends StatefulWidget {
  const SlotHistoryDialog({
    super.key,
    required this.itemId,
    required this.title,
    required this.history,
  });

  final String itemId;
  final String title;
  final List<SlotPhoto> history;

  @override
  State<SlotHistoryDialog> createState() => _SlotHistoryDialogState();
}

class _SlotHistoryDialogState extends State<SlotHistoryDialog> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.history.length;
    final current = widget.history[_page];
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          leading: IconButton(
            tooltip: 'Đóng',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '${formatDate(current.checkCreatedAt)} · lần ${_page + 1}/$total',
                key: const Key('slot_history_caption'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: total,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => InteractiveViewer(
                  child: PhotoImage(
                    itemId: widget.itemId,
                    fileName: widget.history[i].photo.fileName,
                    fit: BoxFit.contain,
                    cacheWidth: 1200,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Vuốt ngang để xem các lần khác',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
