import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';

import '../../core/encoding/text_codec.dart';
import '../../core/models/document_ref.dart';
import '../../core/recent/recent_files.dart';
import '../../core/settings/app_settings.dart';
import '../../shared/dialogs.dart';
import '../ai_assistant/document_context_extractor.dart';
import '../editor/document_editor.dart';
import '../editor/editor_shell.dart';
import '../home/open_document.dart';
import 'find_panel.dart';
import 'format_utils.dart';
import 'languages.dart';
import 'selection_toolbar.dart';

/// Trên ngưỡng này file chỉ mở để xem (re_editor vẫn hiển thị được nhưng
/// việc so sánh nội dung mỗi lần gõ và lưu lại sẽ chậm).
const kMaxEditableTextBytes = 5 * 1024 * 1024;

/// Trên ngưỡng này tắt highlight cú pháp (re_highlight xử lý cả file một lần,
/// file lớn mất rất lâu và tốn CPU).
const kMaxHighlightBytes = 512 * 1024;

class TextEditorController extends DocumentEditorController {
  TextEditorController(Uint8List bytes, {this.saveMime = 'text/plain'})
    : decoded = TextCodec.decode(bytes),
      readOnly = bytes.length > kMaxEditableTextBytes {
    _encoding = decoded.encoding;
    _lineEnding = decoded.lineEnding;
    _savedEncoding = _encoding;
    _savedLineEnding = _lineEnding;
    code = CodeLineEditingController.fromText(decoded.text);
    _savedText = decoded.text;
    _savedLines = code.codeLines;
    _lastCheckedLines = _savedLines;
    code.addListener(_onChanged);
  }

  final DecodedText decoded;
  final bool readOnly;
  @override
  final String saveMime;
  late TextEncoding _encoding;
  late LineEnding _lineEnding;
  late TextEncoding _savedEncoding;
  late LineEnding _savedLineEnding;
  late final CodeLineEditingController code;
  late String _savedText;
  late CodeLines _savedLines;
  late CodeLines _lastCheckedLines;
  bool _dirty = false;

  TextEncoding get encoding => _encoding;
  LineEnding get lineEnding => _lineEnding;

  void setEncoding(TextEncoding next) {
    if (_encoding == next) return;
    _encoding = next;
    _recomputeDirty();
  }

  void setLineEnding(LineEnding next) {
    if (_lineEnding == next) return;
    _lineEnding = next;
    _recomputeDirty();
  }

  void _recomputeDirty() {
    final textDirty = !identical(code.codeLines, _savedLines) && code.text != _savedText;
    final metaDirty = _encoding != _savedEncoding || _lineEnding != _savedLineEnding;
    final d = textDirty || metaDirty;
    if (d != _dirty) {
      _dirty = d;
    }
    notifyListeners();
  }

  void _onChanged() {
    // O(1) khi chỉ di chuyển con trỏ / vùng chọn (codeLines giữ nguyên tham chiếu).
    final lines = code.codeLines;
    if (identical(lines, _lastCheckedLines)) return;
    _lastCheckedLines = lines;
    final textDirty = !identical(lines, _savedLines) && code.text != _savedText;
    final metaDirty = _encoding != _savedEncoding || _lineEnding != _savedLineEnding;
    final d = textDirty || metaDirty;
    if (d != _dirty) {
      _dirty = d;
      notifyListeners();
    }
  }

  @override
  bool get isDirty => _dirty;

  @override
  Future<Uint8List> encode() async =>
      TextCodec.encode(code.text, _encoding, _lineEnding);

  @override
  void markSaved() {
    _savedLines = code.codeLines;
    _lastCheckedLines = _savedLines;
    _savedText = code.text;
    _savedEncoding = _encoding;
    _savedLineEnding = _lineEnding;
    _dirty = false;
    notifyListeners();
  }

  @override
  void dispose() {
    code.removeListener(_onChanged);
    code.dispose();
    super.dispose();
  }
}

class TextEditorPage extends StatefulWidget {
  const TextEditorPage({
    super.key,
    required this.document,
    required this.bytes,
    required this.recents,
  });

  final DocumentRef document;
  final Uint8List bytes;
  final RecentFilesStore recents;

  @override
  State<TextEditorPage> createState() => _TextEditorPageState();
}

class _TextEditorPageState extends State<TextEditorPage> {
  late final TextEditorController _controller = TextEditorController(
    widget.bytes,
  );
  late final CodeFindController _find = CodeFindController(_controller.code);
  late final EditorSelectionToolbar _toolbar = EditorSelectionToolbar(
    readOnly: _controller.readOnly,
  );
  bool _wordWrap = true;

  /// re_editor tự xin focus khi khởi tạo (kéo bàn phím lên). Khóa focus cho
  /// tới khi người dùng chạm vào vùng soạn thảo.
  final FocusNode _focusNode = FocusNode(canRequestFocus: false);

  @override
  void initState() {
    super.initState();
    // Mã nguồn thường muốn xem không wrap; văn bản thường thì wrap.
    _wordWrap = languageForExtension(widget.document.extension) == null;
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
          'File không phải UTF-8, đang hiển thị theo ${_controller.encoding.label}. '
          'Có thể đổi bảng mã trong menu ⋮.',
        );
      }
    });
  }

  @override
  void dispose() {
    _find.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _formatStructured() {
    final ext = widget.document.extension;
    final res = ext == 'json'
        ? TextFormatUtils.formatJson(_controller.code.text)
        : TextFormatUtils.formatXml(_controller.code.text);
    if (!res.isOk) {
      showErrorDialog(context, 'Lỗi cú pháp ${ext.toUpperCase()}', res.error!);
      return;
    }
    _controller.code.text = res.formatted!;
    showSnack(context, 'Đã định dạng ${ext.toUpperCase()}.');
  }

  void _validateStructured() {
    final ext = widget.document.extension;
    final res = ext == 'json'
        ? TextFormatUtils.validateJson(_controller.code.text)
        : TextFormatUtils.validateXml(_controller.code.text);
    if (res.isOk) {
      showSnack(context, res.formatted!);
    } else {
      showErrorDialog(context, 'Lỗi cú pháp ${ext.toUpperCase()}', res.error!);
    }
  }

  Future<void> _pickEncoding() async {
    final picked = await showDialog<TextEncoding>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Đổi bảng mã khi lưu'),
        children: [
          for (final enc in TextEncoding.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, enc),
              child: Row(
                children: [
                  Icon(
                    enc == _controller.encoding
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(enc.label),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    _controller.setEncoding(picked);
    showSnack(context, 'Đã chọn bảng mã ${picked.label}.');
  }

  Future<void> _pickLineEnding() async {
    final picked = await showDialog<LineEnding>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Kiểu xuống dòng'),
        children: [
          for (final le in LineEnding.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, le),
              child: Row(
                children: [
                  Icon(
                    le == _controller.lineEnding
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(le.label),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    _controller.setLineEnding(picked);
    showSnack(context, 'Đã chọn kiểu xuống dòng ${picked.label}.');
  }

  Future<void> _pickFontSize() async {
    var current = AppSettings.instance.editorFontSize;
    final picked = await showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Cỡ chữ: ${current.round()} pt'),
          content: Slider(
            value: current,
            min: AppSettings.minEditorFont,
            max: AppSettings.maxEditorFont,
            divisions: (AppSettings.maxEditorFont - AppSettings.minEditorFont)
                .round(),
            label: '${current.round()}',
            onChanged: (v) => setDialogState(() => current = v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, current),
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      ),
    );
    if (picked != null) {
      await AppSettings.instance.setEditorFontSize(picked);
    }
  }

  Future<void> _goToLine() async {
    final total = _controller.code.lineCount;
    final input = TextEditingController();
    final target = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đi tới dòng'),
        content: TextField(
          controller: input,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: '1 – $total'),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v.trim())),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, int.tryParse(input.text.trim())),
            child: const Text('Đi tới'),
          ),
        ],
      ),
    );
    input.dispose();
    if (target == null || !mounted) return;
    if (target < 1 || target > total) {
      showSnack(context, 'Số dòng phải từ 1 đến $total.');
      return;
    }
    _controller.code.selection = CodeLineSelection.collapsed(
      index: target - 1,
      offset: 0,
    );
    _controller.code.makeCursorCenterIfInvisible();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lang = widget.bytes.length > kMaxHighlightBytes
        ? null
        : languageForExtension(widget.document.extension);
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
      ),
      onInsertAiText: _controller.readOnly
          ? null
          : (text) {
              _controller.code.text = '${_controller.code.text}\n\n$text';
            },
      actions: [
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
        const PopupMenuItem(
          value: 'goto',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.format_list_numbered),
            title: Text('Đi tới dòng…'),
          ),
        ),
        const PopupMenuItem(
          value: 'fontSize',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.format_size),
            title: Text('Cỡ chữ…'),
          ),
        ),
        if (!_controller.readOnly) ...[
          const PopupMenuItem(
            value: 'encoding',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.translate),
              title: Text('Đổi bảng mã (Encoding)…'),
            ),
          ),
          const PopupMenuItem(
            value: 'lineEnding',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.keyboard_return),
              title: Text('Kiểu xuống dòng (LF/CRLF)…'),
            ),
          ),
        ],
        if (widget.document.extension == 'json' ||
            widget.document.extension == 'xml') ...[
          const PopupMenuDivider(),
          if (!_controller.readOnly)
            const PopupMenuItem(
              value: 'format',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.auto_fix_high_outlined),
                title: Text('Định dạng đẹp (Format)'),
              ),
            ),
          const PopupMenuItem(
            value: 'validate',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.check_circle_outline),
              title: Text('Kiểm tra cú pháp'),
            ),
          ),
        ],
      ],
      switchViewLabel:
          widget.document.kind == DocumentKind.csv ? 'Mở dạng bảng tính' : null,
      onSwitchView: (doc) => openDocument(context, doc, widget.recents,
          as: DocumentKind.csv, replace: true),
      onMenuSelected: (v) {
        switch (v) {
          case 'wrap':
            setState(() => _wordWrap = !_wordWrap);
          case 'replace':
            _find.replaceMode();
          case 'goto':
            _goToLine();
          case 'fontSize':
            _pickFontSize();
          case 'encoding':
            _pickEncoding();
          case 'lineEnding':
            _pickLineEnding();
          case 'format':
            _formatStructured();
          case 'validate':
            _validateStructured();
        }
      },
      bottomBar: TextEditorStatusBar(controller: _controller, lang: lang?.id),
      child: ListenableBuilder(
        listenable: AppSettings.instance,
        builder: (context, _) {
          final fontSize = AppSettings.instance.editorFontSize;
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) {
              if (!_focusNode.canRequestFocus) _focusNode.canRequestFocus = true;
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
                fontSize: fontSize,
                fontFamily: 'monospace',
                fontHeight: 1.4,
                codeTheme: codeTheme,
                textColor: theme.colorScheme.onSurface,
                backgroundColor: theme.colorScheme.surface,
                cursorColor: theme.colorScheme.primary,
                selectionColor: theme.colorScheme.primary.withValues(alpha: 0.3),
                cursorLineColor: theme.colorScheme.primary.withValues(alpha: 0.06),
              ),
              indicatorBuilder:
                  (context, editingController, chunkController, notifier) {
                    return DefaultCodeLineNumber(
                      controller: editingController,
                      notifier: notifier,
                      textStyle: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: (fontSize - 1).clamp(9, 26),
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.6,
                        ),
                      ),
                      focusedTextStyle: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: (fontSize - 1).clamp(9, 26),
                        color: theme.colorScheme.primary,
                      ),
                    );
                  },
              findBuilder: (context, controller, readOnly) =>
                  FindPanel(controller: controller, readOnly: readOnly),
            ),
          );
        },
      ),
    );
  }
}

/// Thanh dưới: trạng thái (encoding · xuống dòng · ngôn ngữ · dòng:cột)
/// bên trái, nút hoàn tác / làm lại bên phải.
class TextEditorStatusBar extends StatelessWidget {
  const TextEditorStatusBar({super.key, required this.controller, this.lang});

  final TextEditorController controller;
  final String? lang;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([controller, controller.code]),
          builder: (context, _) {
            final code = controller.code;
            final sel = code.selection;
            final parts = [
              controller.encoding.label,
              controller.lineEnding.label,
              ?lang,
              '${code.lineCount} dòng',
              'Dòng ${sel.extentIndex + 1}, Cột ${sel.extentOffset + 1}',
              if (controller.readOnly) 'Chỉ đọc',
            ];
            return SizedBox(
              height: 40,
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        parts.join(' · '),
                        style: style,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (!controller.readOnly) ...[
                    IconButton(
                      tooltip: 'Hoàn tác',
                      icon: const Icon(Icons.undo, size: 20),
                      visualDensity: VisualDensity.compact,
                      onPressed: code.canUndo ? code.undo : null,
                    ),
                    IconButton(
                      tooltip: 'Làm lại',
                      icon: const Icon(Icons.redo, size: 20),
                      visualDensity: VisualDensity.compact,
                      onPressed: code.canRedo ? code.redo : null,
                    ),
                    const SizedBox(width: 4),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
