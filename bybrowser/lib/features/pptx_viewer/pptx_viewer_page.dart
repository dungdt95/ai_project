import 'package:flutter/material.dart';

import '../../core/models/document_ref.dart';
import 'pptx_reader.dart';

/// Màn hình xem bài trình chiếu PowerPoint (`.pptx`) ở chế độ chỉ đọc.
class PptxViewerPage extends StatefulWidget {
  const PptxViewerPage({
    super.key,
    required this.document,
    required this.pptx,
    this.onOpenAi,
  });

  final DocumentRef document;
  final PptxDocument pptx;
  final VoidCallback? onOpenAi;

  @override
  State<PptxViewerPage> createState() => _PptxViewerPageState();
}

class _PptxViewerPageState extends State<PptxViewerPage> {
  final _searchController = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PptxSlide> get _visibleSlides {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.pptx.slides;
    return widget.pptx.slides.where((s) {
      return s.toPlainText().toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final slides = _visibleSlides;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.document.name, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.onOpenAi != null)
            IconButton(
              tooltip: 'Trợ lý AI',
              icon: const Icon(Icons.auto_awesome_outlined),
              onPressed: widget.onOpenAi,
            ),
          IconButton(
            tooltip: 'Tìm trong slide',
            icon: Icon(_searching ? Icons.search_off : Icons.search),
            onPressed: () {
              setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _query = '';
                  _searchController.clear();
                }
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_searching)
            Material(
              color: scheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Tìm nội dung trong ${widget.pptx.slides.length} slide…',
                    isDense: true,
                    filled: true,
                    border: const OutlineInputBorder(borderSide: BorderSide.none),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ),
          Expanded(
            child: slides.isEmpty
                ? const Center(child: Text('Không tìm thấy slide phù hợp.'))
                : SelectionArea(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 48),
                      itemCount: slides.length,
                      itemBuilder: (context, i) => _SlideCard(
                        slide: slides[i],
                        total: widget.pptx.slides.length,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SlideCard extends StatelessWidget {
  const _SlideCard({required this.slide, required this.total});

  final PptxSlide slide;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Slide ${slide.index} / $total',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (slide.title != null && slide.title!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                slide.title!,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            for (final p in slide.paragraphs) ...[
              const SizedBox(height: 6),
              Text(p, style: theme.textTheme.bodyMedium),
            ],
            for (final img in slide.images) ...[
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    img,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
            if (slide.notes != null && slide.notes!.isNotEmpty) ...[
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                dense: true,
                title: Text(
                  'Ghi chú diễn giả',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      slide.notes!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
