import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/data_providers.dart';
import '../../domain/models/book.dart';

/// Nơi cần nhảy tới trong truyện.
class JumpTarget {
  const JumpTarget(this.chapterId, this.paragraph);

  final int chapterId;
  final int paragraph;
}

Future<JumpTarget?> showTocSheet(
  BuildContext context, {
  required Book book,
  required List<ChapterInfo> chapters,
  required List<Arc> arcs,
  required int currentChapterId,
}) {
  return showModalBottomSheet<JumpTarget>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => _TocSheet(
        book: book,
        chapters: chapters,
        arcs: arcs,
        currentChapterId: currentChapterId,
        scrollController: scroll,
      ),
    ),
  );
}

class _TocSheet extends ConsumerStatefulWidget {
  const _TocSheet({
    required this.book,
    required this.chapters,
    required this.arcs,
    required this.currentChapterId,
    required this.scrollController,
  });

  final Book book;
  final List<ChapterInfo> chapters;
  final List<Arc> arcs;
  final int currentChapterId;
  final ScrollController scrollController;

  @override
  ConsumerState<_TocSheet> createState() => _TocSheetState();
}

class _TocSheetState extends ConsumerState<_TocSheet> {
  static const double _kChapterExtent = 52;

  List<Bookmark>? _bookmarks;
  final GlobalKey _currentArcTileKey = GlobalKey();
  bool _scrolledToCurrent = false;

  @override
  void initState() {
    super.initState();
    _loadBookmarks();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
  }

  void _scrollToCurrent() {
    if (_scrolledToCurrent || !mounted) return;
    _scrolledToCurrent = true;
    if (widget.arcs.isEmpty) {
      final idx = widget.chapters.indexWhere(
        (c) => c.id == widget.currentChapterId,
      );
      if (idx <= 0 || !widget.scrollController.hasClients) return;
      final max = widget.scrollController.position.maxScrollExtent;
      final target = (idx * _kChapterExtent - _kChapterExtent * 2).clamp(
        0.0,
        max,
      );
      widget.scrollController.jumpTo(target);
    } else {
      final ctx = _currentArcTileKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, alignment: 0.25);
      }
    }
  }

  Future<void> _loadBookmarks() async {
    final list = await ref
        .read(libraryRepositoryProvider)
        .bookmarks(widget.book.id);
    if (mounted) setState(() => _bookmarks = list);
  }

  Widget _chapterTile(ChapterInfo c, {bool attachArcKey = false}) {
    final current = c.id == widget.currentChapterId;
    final scheme = Theme.of(context).colorScheme;
    final Widget? trailing;
    if (c.finished) {
      trailing = const Icon(Icons.check_circle, size: 18);
    } else if (!c.downloaded) {
      trailing = Icon(
        Icons.cloud_download_outlined,
        size: 18,
        color: scheme.outline,
      );
    } else {
      trailing = null;
    }
    return ListTile(
      key: (attachArcKey && current) ? _currentArcTileKey : null,
      dense: true,
      selected: current,
      selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.45),
      leading: current
          ? Icon(Icons.play_arrow_rounded, size: 18, color: scheme.primary)
          : null,
      title: Text(
        c.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: current ? const TextStyle(fontWeight: FontWeight.w600) : null,
      ),
      trailing: trailing,
      onTap: () => Navigator.pop(context, JumpTarget(c.id, 0)),
    );
  }

  List<Widget> _tocChildren() {
    final used = <int>{};
    final out = <Widget>[];
    for (final arc in widget.arcs) {
      final inArc = widget.chapters
          .where((c) => arc.contains(c.number))
          .toList();
      if (inArc.isEmpty) continue;
      used.addAll(inArc.map((c) => c.id));
      out.add(
        ExpansionTile(
          initiallyExpanded: inArc.any((c) => c.id == widget.currentChapterId),
          title: Text(arc.name),
          subtitle: Text('${inArc.length} chương'),
          children: inArc
              .map((c) => _chapterTile(c, attachArcKey: true))
              .toList(),
        ),
      );
    }
    final rest = widget.chapters.where((c) => !used.contains(c.id)).toList();
    if (rest.isNotEmpty) {
      out.add(
        ExpansionTile(
          initiallyExpanded: rest.any((c) => c.id == widget.currentChapterId),
          title: const Text('Khác'),
          children: rest
              .map((c) => _chapterTile(c, attachArcKey: true))
              .toList(),
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Mục lục'),
              Tab(text: 'Dấu trang'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                if (widget.arcs.isEmpty)
                  ListView.builder(
                    controller: widget.scrollController,
                    itemExtent: _kChapterExtent,
                    itemCount: widget.chapters.length,
                    itemBuilder: (_, i) => _chapterTile(widget.chapters[i]),
                  )
                else
                  ListView(
                    controller: widget.scrollController,
                    children: _tocChildren(),
                  ),
                _bookmarkList(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bookmarkList() {
    final list = _bookmarks;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có dấu trang.\nBấm biểu tượng dấu trang khi đang đọc.',
          textAlign: TextAlign.center,
        ),
      );
    }
    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (context, i) {
        final b = list[i];
        return ListTile(
          leading: const Icon(Icons.bookmark),
          title: Text(b.snippet, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            b.chapterTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: 'Xóa dấu trang',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await ref.read(libraryRepositoryProvider).deleteBookmark(b.id);
              await _loadBookmarks();
            },
          ),
          onTap: () =>
              Navigator.pop(context, JumpTarget(b.chapterId, b.paragraph)),
        );
      },
    );
  }
}
