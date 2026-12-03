import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';

import '../../core/models/document_ref.dart';
import '../../core/recent/recent_files.dart';
import '../../core/saf/saf_service.dart';
import '../../shared/dialogs.dart';
import '../ai_assistant/document_context_extractor.dart';
import '../editor/document_editor.dart';
import '../editor/editor_shell.dart';
import 'docx/docx_model.dart';
import 'docx/docx_writer.dart';
import 'docx_embeds.dart';

Uint8List _writeDocx((DocxDocument, Delta) args) =>
    DocxWriter.write(args.$1, args.$2);

class DocxController extends DocumentEditorController {
  DocxController(this.doc)
      : quill = QuillController(
          document: Document.fromDelta(doc.delta),
          selection: const TextSelection.collapsed(offset: 0),
        ) {
    _sub = quill.document.changes.listen((change) {
      if (change.source == ChangeSource.local && !_dirty) {
        _dirty = true;
        notifyListeners();
      }
    });
  }

  final DocxDocument doc;
  final QuillController quill;
  late final StreamSubscription<DocChange> _sub;
  bool _dirty = false;

  @override
  bool get isDirty => _dirty;

  @override
  String get saveMime =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

  @override
  Future<Uint8List> encode() =>
      compute(_writeDocx, (doc, quill.document.toDelta()));

  @override
  void markSaved() {
    _dirty = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    quill.dispose();
    super.dispose();
  }
}

class DocxEditorPage extends StatefulWidget {
  const DocxEditorPage({
    super.key,
    required this.document,
    required this.doc,
    required this.recents,
  });

  final DocumentRef document;
  final DocxDocument doc;
  final RecentFilesStore recents;

  @override
  State<DocxEditorPage> createState() => _DocxEditorPageState();
}

class _DocxEditorPageState extends State<DocxEditorPage> {
  late final DocxController _controller = DocxController(widget.doc);
  final _focus = FocusNode();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.doc.warnings.isNotEmpty) {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Lưu ý khi sửa file này'),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Nếu bạn lưu, các thành phần sau sẽ bị mất hoặc đổi:'),
                  const SizedBox(height: 8),
                  for (final w in widget.doc.warnings) Text('• $w'),
                ],
              ),
            ),
            actions: [
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu')),
            ],
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Chèn ảnh mới vào vị trí con trỏ: thêm part `word/media/`, relationship và
  /// `<w:drawing>` inline để khi lưu được nhúng trực tiếp vào file `.docx`.
  Future<void> _insertImage() async {
    DocumentRef? ref;
    Uint8List bytes;
    try {
      ref = await SafService.openDocument(mimeTypes: const ['image/png', 'image/jpeg', 'image/webp']);
      if (ref == null) return;
      bytes = await SafService.readBytes(ref.uri);
    } on SafException catch (e) {
      if (mounted) await showErrorDialog(context, 'Không chèn được ảnh', e.message);
      return;
    }
    if (bytes.isEmpty || !mounted) return;

    final ext = switch (ref.extension) {
      'jpg' || 'jpeg' => 'jpeg',
      'webp' => 'webp',
      _ => 'png',
    };
    final contentType = 'image/$ext';

    // Tìm tên media & rId chưa dùng.
    var mediaIdx = 1;
    while (widget.doc.parts.containsKey('word/media/bybrowser_img_$mediaIdx.$ext')) {
      mediaIdx++;
    }
    final mediaName = 'bybrowser_img_$mediaIdx.$ext';
    final mediaPath = 'word/media/$mediaName';
    widget.doc.parts[mediaPath] = bytes;

    // Cập nhật word/_rels/document.xml.rels.
    final relsPath = 'word/_rels/document.xml.rels';
    var relsXml = widget.doc.parts[relsPath] == null
        ? '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"></Relationships>'
        : utf8.decode(widget.doc.parts[relsPath]!, allowMalformed: true);
    var maxId = 0;
    for (final m in RegExp(r'Id="rId(\d+)"').allMatches(relsXml)) {
      final n = int.tryParse(m.group(1)!) ?? 0;
      if (n > maxId) maxId = n;
    }
    final rId = 'rId${maxId + 1}';
    relsXml = relsXml.replaceFirst(
      '</Relationships>',
      '<Relationship Id="$rId" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
      'Target="media/$mediaName"/></Relationships>',
    );
    widget.doc.parts[relsPath] = utf8.encode(relsXml);

    // Đảm bảo [Content_Types].xml có phần mở rộng ảnh.
    final ctRaw = widget.doc.parts['[Content_Types].xml'];
    if (ctRaw != null) {
      var ctXml = utf8.decode(ctRaw, allowMalformed: true);
      if (!ctXml.contains('Extension="$ext"')) {
        ctXml = ctXml.replaceFirst(
          '</Types>',
          '<Default Extension="$ext" ContentType="$contentType"/></Types>',
        );
        widget.doc.parts['[Content_Types].xml'] = utf8.encode(ctXml);
      }
    }

    // Dựng XML `<w:drawing>` chuẩn (kích thước mặc định ~12cm × 8cm).
    const cx = 4320000;
    const cy = 2880000;
    final docPrId = 1000 + widget.doc.inlineRaws.length;
    final drawingXml =
        '<w:drawing>'
        '<wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing">'
        '<wp:extent cx="$cx" cy="$cy"/>'
        '<wp:docPr id="$docPrId" name="Image $docPrId"/>'
        '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
        '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:nvPicPr><pic:cNvPr id="$docPrId" name="$mediaName"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill>'
        '<a:blip xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" r:embed="$rId"/>'
        '<a:stretch><a:fillRect/></a:stretch>'
        '</pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
        '</pic:pic>'
        '</a:graphicData>'
        '</a:graphic>'
        '</wp:inline>'
        '</w:drawing>';

    final embedId = 'ins_${DateTime.now().microsecondsSinceEpoch}';
    widget.doc.inlineRaws[embedId] = InlineRaw(
      xml: drawingXml,
      label: ref.name,
      imageBytes: bytes,
    );

    final sel = _controller.quill.selection;
    final index = sel.isValid ? sel.baseOffset : (_controller.quill.document.length - 1).clamp(0, _controller.quill.document.length);
    _controller.quill.document.insert(
      index,
      BlockEmbed.custom(CustomBlockEmbed(kEmbedImage, embedId)),
    );
    showSnack(context, 'Đã chèn ảnh "${ref.name}".');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return EditorShell(
      document: widget.document,
      controller: _controller,
      recents: widget.recents,
      aiContextLoader: () async => DocumentContextExtractor.fromDocx(
        widget.document,
        widget.doc,
        _controller.quill.document.toPlainText(),
      ),
      onInsertAiText: (text) {
        final len = _controller.quill.document.length;
        final pos = (len - 1).clamp(0, len);
        _controller.quill.document.insert(pos, '\n$text\n');
      },
      menuItems: const [
        PopupMenuItem(
          value: 'insertImage',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.add_photo_alternate_outlined),
            title: Text('Chèn ảnh…'),
          ),
        ),
        PopupMenuItem(
          value: 'limits',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.info_outline),
            title: Text('Giới hạn hỗ trợ Word'),
          ),
        ),
      ],
      onMenuSelected: (v) {
        if (v == 'insertImage') {
          _insertImage();
        } else if (v == 'limits') {
          showErrorDialog(
            context,
            'Giới hạn hỗ trợ Word',
            'Sửa được: văn bản, đậm/nghiêng/gạch chân/gạch ngang, màu chữ, nền, cỡ chữ, '
                'heading 1-6, danh sách, căn lề, thụt lề, liên kết, chèn ảnh mới.\n\n'
                'Giữ nguyên nhưng chỉ xem: bảng, ảnh cũ, hộp văn bản, biểu đồ, công thức toán, '
                'header/footer, khổ giấy.\n\n'
                'Sẽ mất khi lưu: chú thích cuối trang, bình luận, trường (field) tự động, '
                'theo dõi thay đổi.',
          );
        }
      },
      bottomBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _WordCountBar(controller: _controller.quill),
          _Toolbar(controller: _controller.quill),
        ],
      ),
      child: Container(
        color: theme.colorScheme.surface,
        child: QuillEditor.basic(
          controller: _controller.quill,
          focusNode: _focus,
          scrollController: _scroll,
          config: QuillEditorConfig(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 200),
            autoFocus: false,
            expands: true,
            placeholder: 'Tài liệu trống',
            embedBuilders: [
              DocxImageEmbedBuilder(widget.doc.inlineRaws),
              DocxBlockEmbedBuilder(widget.doc.blockRaws),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thanh đếm từ / ký tự gọn phía trên toolbar Word.
class _WordCountBar extends StatelessWidget {
  const _WordCountBar({required this.controller});
  final QuillController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final plain = controller.document.toPlainText().trim();
        final chars = plain.length;
        final words =
            plain.isEmpty ? 0 : plain.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        return Container(
          width: double.infinity,
          color: scheme.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          child: Text(
            '$words từ · $chars ký tự',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
      },
    );
  }
}

/// Thanh định dạng rút gọn cho mobile: một hàng cuộn ngang, nằm sát bàn phím.
class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.controller});
  final QuillController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: QuillSimpleToolbar(
          controller: controller,
          config: const QuillSimpleToolbarConfig(
            multiRowsDisplay: false,
            toolbarSize: 44,
            showFontFamily: false,
            showFontSize: true,
            showBoldButton: true,
            showItalicButton: true,
            showUnderLineButton: true,
            showStrikeThrough: true,
            showInlineCode: false,
            showColorButton: true,
            showBackgroundColorButton: true,
            showClearFormat: true,
            showAlignmentButtons: true,
            showJustifyAlignment: true,
            showHeaderStyle: true,
            showListNumbers: true,
            showListBullets: true,
            showListCheck: false,
            showCodeBlock: false,
            showQuote: false,
            showIndent: true,
            showLink: true,
            showUndo: true,
            showRedo: true,
            showDirection: false,
            showSearchButton: true,
            showSubscript: false,
            showSuperscript: false,
            showSmallButton: false,
            showLineHeightButton: false,
            showDividers: false,
          ),
        ),
      ),
    );
  }
}
