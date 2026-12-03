import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';

import '../../core/models/document_ref.dart';
import '../../core/recent/recent_files.dart';
import '../../shared/dialogs.dart';
import '../ai_assistant/document_context_extractor.dart';
import '../editor/editor_shell.dart';
import '../text_editor/find_panel.dart';
import '../text_editor/languages.dart';
import '../text_editor/selection_toolbar.dart';
import '../text_editor/text_editor_page.dart';

/// Factory chặn mọi yêu cầu tải tài nguyên mạng ngoài (http/https) khi xem
/// trước HTML để đảm bảo chế độ đọc 100% offline.
class _OfflineHtmlWidgetFactory extends WidgetFactory {
  @override
  Widget? buildImageWidget(BuildTree tree, ImageSource src) {
    final url = src.url.trim().toLowerCase();
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('//')) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off, size: 16),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                'Ảnh từ internet bị chặn ở chế độ xem offline',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }
    return super.buildImageWidget(tree, src);
  }
}

/// Loại bỏ `<script>` và `<style>` nguy hại / không cần thiết trước khi render.
String sanitizeHtmlForOfflinePreview(String html) {
  return html
      .replaceAll(
        RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'<iframe\b[^>]*>[\s\S]*?</iframe>', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'<link\b[^>]*>', caseSensitive: false),
        '',
      );
}

/// Màn hình xem trước HTML offline & chỉnh sửa mã nguồn HTML.
class HtmlViewerPage extends StatefulWidget {
  const HtmlViewerPage({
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
  State<HtmlViewerPage> createState() => _HtmlViewerPageState();
}

class _HtmlViewerPageState extends State<HtmlViewerPage> {
  late final TextEditorController _controller = TextEditorController(
    widget.bytes,
    saveMime: 'text/html',
  );
  late final CodeFindController _find = CodeFindController(_controller.code);
  late final EditorSelectionToolbar _toolbar = EditorSelectionToolbar(
    readOnly: _controller.readOnly,
  );
  final FocusNode _focusNode = FocusNode(canRequestFocus: false);

  late bool _preview = widget.initialPreview;
  bool _wordWrap = false;

  @override
  void dispose() {
    _find.dispose();
    _focusNode.dispose();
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lang = widget.bytes.length > kMaxHighlightBytes
        ? null
        : languageForExtension('html');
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
        kindOverride: DocumentKind.html,
      ),
      actions: [
        IconButton(
          tooltip: _preview ? 'Chỉnh sửa mã nguồn HTML' : 'Xem trước offline',
          icon: Icon(_preview ? Icons.code : Icons.visibility_outlined),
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
              builder: (context, _) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                child: SelectionArea(
                  child: HtmlWidget(
                    sanitizeHtmlForOfflinePreview(_controller.code.text),
                    factoryBuilder: _OfflineHtmlWidgetFactory.new,
                    onTapUrl: (url) {
                      showSnack(context, 'Liên kết: $url');
                      return true;
                    },
                  ),
                ),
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
