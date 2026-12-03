import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/document_ref.dart';
import '../../core/recent/recent_files.dart';
import '../../shared/dialogs.dart';
import '../ai_assistant/document_context_extractor.dart';
import '../editor/editor_shell.dart';
import '../text_editor/find_panel.dart';
import '../text_editor/languages.dart';
import '../text_editor/selection_toolbar.dart';
import '../text_editor/text_editor_page.dart';

/// Một mục trong mục lục Markdown (trích từ tiêu đề `#`, `##`, `###`).
class MarkdownHeading {
  const MarkdownHeading({
    required this.level,
    required this.title,
    required this.lineIndex,
  });

  final int level;
  final String title;
  final int lineIndex;
}

/// Trích danh sách tiêu đề H1–H3 từ nội dung Markdown (bỏ qua code fence).
List<MarkdownHeading> extractMarkdownHeadings(String text) {
  final headings = <MarkdownHeading>[];
  final lines = text.split('\n');
  var inFence = false;
  final re = RegExp(r'^(#{1,3})\s+(.+?)\s*#*$');
  for (var i = 0; i < lines.length; i++) {
    final trimmed = lines[i].trimLeft();
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    final m = re.firstMatch(trimmed);
    if (m != null) {
      headings.add(
        MarkdownHeading(
          level: m.group(1)!.length,
          title: m.group(2)!.trim(),
          lineIndex: i,
        ),
      );
    }
  }
  return headings;
}

/// Màn hình xem trước & chỉnh sửa Markdown (`.md`, `.markdown`).
///
/// Mở mặc định ở chế độ Xem trước GFM; nút trên AppBar chuyển tức thì sang
/// Chỉnh sửa mã nguồn mà vẫn giữ nguyên `TextEditorController` (undo/dirty).
class MarkdownEditorPage extends StatefulWidget {
  const MarkdownEditorPage({
    super.key,
    required this.document,
    required this.bytes,
    required this.recents,
    this.initialPreview = true,
  });

  final DocumentRef document;
  final Uint8List bytes;
  final RecentFilesStore recents;
  final bool initialPreview;

  @override
  State<MarkdownEditorPage> createState() => _MarkdownEditorPageState();
}

class _MarkdownEditorPageState extends State<MarkdownEditorPage> {
  late final TextEditorController _controller = TextEditorController(
    widget.bytes,
    saveMime: 'text/markdown',
  );
  late final CodeFindController _find = CodeFindController(_controller.code);
  late final EditorSelectionToolbar _toolbar = EditorSelectionToolbar(
    readOnly: _controller.readOnly,
  );
  final FocusNode _focusNode = FocusNode(canRequestFocus: false);
  final ScrollController _previewScroll = ScrollController();

  late bool _preview = widget.initialPreview;
  bool _wordWrap = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_controller.readOnly) {
        showSnack(
          context,
          'File lớn hơn ${formatFileSize(kMaxEditableTextBytes)} — chỉ xem, không sửa.',
        );
      } else if (_controller.decoded.hadMalformedBytes) {
        showSnack(
          context,
          'File không phải UTF-8, đang hiển thị theo ${_controller.encoding.label}.',
        );
      }
    });
  }

  @override
  void dispose() {
    _find.dispose();
    _focusNode.dispose();
    _previewScroll.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _toggleMode() {
    setState(() {
      _preview = !_preview;
      if (_preview) {
        _find.close();
        _focusNode.unfocus();
      }
    });
  }

  Future<void> _showToc() async {
    final headings = extractMarkdownHeadings(_controller.code.text);
    if (headings.isEmpty) {
      showSnack(context, 'Tài liệu không có tiêu đề (# H1–H3).');
      return;
    }
    final picked = await showModalBottomSheet<MarkdownHeading>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: headings.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'Mục lục (${headings.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              );
            }
            final h = headings[i - 1];
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.only(
                left: 16.0 + (h.level - 1) * 16.0,
                right: 16,
              ),
              title: Text(
                h.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight:
                      h.level == 1 ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              trailing: Text(
                'Dòng ${h.lineIndex + 1}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              onTap: () => Navigator.pop(ctx, h),
            );
          },
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (_preview) {
      // Ước lượng vị trí cuộn theo tỷ lệ số dòng trong chế độ Preview.
      final totalLines = _controller.code.lineCount.clamp(1, 1 << 20);
      final ratio = picked.lineIndex / totalLines;
      if (_previewScroll.hasClients) {
        final target =
            (ratio * _previewScroll.position.maxScrollExtent).clamp(
              0.0,
              _previewScroll.position.maxScrollExtent,
            );
        await _previewScroll.animateTo(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } else {
      final line = picked.lineIndex.clamp(0, _controller.code.lineCount - 1);
      _controller.code.selection = CodeLineSelection.collapsed(
        index: line,
        offset: 0,
      );
      _controller.code.makeCursorCenterIfInvisible();
    }
  }

  Future<void> _openLink(String? href) async {
    if (href == null || href.isEmpty) return;
    final uri = Uri.tryParse(href);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https' && uri.scheme != 'mailto')) {
      showSnack(context, 'Liên kết không hỗ trợ: $href');
      return;
    }
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showSnack(context, 'Không mở được liên kết: $href');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lang = widget.bytes.length > kMaxHighlightBytes
        ? null
        : languageForExtension('md');
    final codeTheme = CodeHighlightTheme(
      languages: lang == null
          ? {}
          : {lang.id: CodeHighlightThemeMode(mode: lang.mode)},
      theme: isDark ? githubDarkTheme : githubTheme,
    );

    return EditorShell(
      document: widget.document,
      controller: _controller,
      recents: widget.recents,
      aiContextLoader: () async => DocumentContextExtractor.fromText(
        widget.document,
        _controller.code.text,
        kindOverride: DocumentKind.markdown,
      ),
      onInsertAiText: _controller.readOnly
          ? null
          : (text) {
              _controller.code.text = '${_controller.code.text}\n\n$text';
            },
      actions: [
        IconButton(
          tooltip: 'Mục lục',
          icon: const Icon(Icons.toc),
          onPressed: _showToc,
        ),
        IconButton(
          tooltip: _preview ? 'Chỉnh sửa mã nguồn' : 'Xem trước Markdown',
          icon: Icon(_preview ? Icons.edit_outlined : Icons.visibility_outlined),
          onPressed: _toggleMode,
        ),
        if (!_preview)
          IconButton(
            tooltip: 'Tìm kiếm',
            icon: const Icon(Icons.search),
            onPressed: () {
              if (_find.value == null) {
                _find.findMode();
              } else {
                _find.close();
              }
            },
          ),
      ],
      menuItems: [
        if (!_preview) ...[
          CheckedPopupMenuItem(
            value: 'wrap',
            checked: _wordWrap,
            child: const Text('Tự xuống dòng'),
          ),
          if (!_controller.readOnly)
            const PopupMenuItem(
              value: 'replace',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.find_replace),
                title: Text('Tìm và thay thế'),
              ),
            ),
        ],
      ],
      onMenuSelected: (v) {
        switch (v) {
          case 'wrap':
            setState(() => _wordWrap = !_wordWrap);
          case 'replace':
            _find.replaceMode();
        }
      },
      bottomBar: _preview
          ? null
          : TextEditorStatusBar(controller: _controller, lang: lang?.id),
      child: _preview
          ? ListenableBuilder(
              listenable: _controller.code,
              builder: (context, _) => Markdown(
                controller: _previewScroll,
                data: _controller.code.text,
                selectable: true,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                onTapLink: (_, href, _) => _openLink(href),
              ),
            )
          : Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                if (!_focusNode.canRequestFocus) {
                  _focusNode.canRequestFocus = true;
                }
              },
              child: CodeEditor(
                focusNode: _focusNode,
                controller: _controller.code,
                findController: _find,
                toolbarController: _toolbar,
                readOnly: _controller.readOnly,
                autofocus: false,
                wordWrap: _wordWrap,
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 200),
                style: CodeEditorStyle(
                  fontSize: 14,
                  fontFamily: 'monospace',
                  fontHeight: 1.4,
                  codeTheme: codeTheme,
                  textColor: theme.colorScheme.onSurface,
                  backgroundColor: theme.colorScheme.surface,
                  cursorColor: theme.colorScheme.primary,
                  selectionColor:
                      theme.colorScheme.primary.withValues(alpha: 0.3),
                  cursorLineColor:
                      theme.colorScheme.primary.withValues(alpha: 0.06),
                ),
                indicatorBuilder:
                    (context, editingController, chunkController, notifier) {
                      return DefaultCodeLineNumber(
                        controller: editingController,
                        notifier: notifier,
                        textStyle: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.6),
                        ),
                        focusedTextStyle: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: theme.colorScheme.primary,
                        ),
                      );
                    },
                findBuilder: (context, controller, readOnly) =>
                    FindPanel(controller: controller, readOnly: readOnly),
              ),
            ),
    );
  }
}
