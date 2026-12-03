import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../../core/models/document_ref.dart';
import '../../shared/dialogs.dart';

/// Trích xuất text cơ bản từ các luồng nội dung PDF (hỗ trợ cả FlateDecode)
/// để tìm kiếm nhanh và làm ngữ cảnh cho Trợ lý AI.
/// Trả về chuỗi rỗng nếu PDF là bản scan (khi đó AI sẽ dùng `inlineData` OCR).
Future<String> extractPdfText(
  Uint8List bytes, {
  required String sourceName,
}) async {
  final raw = latin1.decode(bytes);
  final buf = StringBuffer();
  final streamRe = RegExp(r'stream\r?\n([\s\S]*?)\r?\nendstream');

  for (final m in streamRe.allMatches(raw)) {
    final chunk = m.group(1);
    if (chunk == null || chunk.isEmpty) continue;
    final streamBytes = latin1.encode(chunk);
    String decoded;
    try {
      decoded = latin1.decode(zlib.decode(streamBytes));
    } catch (_) {
      decoded = chunk;
    }
    if (!decoded.contains('BT') || !decoded.contains('ET')) continue;
    _extractTextOperators(decoded, buf);
  }
  return buf.toString().trim();
}

void _extractTextOperators(String content, StringBuffer out) {
  final btEt = RegExp(r'BT([\s\S]*?)ET');
  final parenRe = RegExp(r'\(((?:\\.|[^\\)])*)\)');
  for (final block in btEt.allMatches(content)) {
    final body = block.group(1) ?? '';
    var wrote = false;
    for (final s in parenRe.allMatches(body)) {
      final t = _unescapePdfString(s.group(1) ?? '');
      if (t.isNotEmpty) {
        out.write(t);
        wrote = true;
      }
    }
    if (wrote) out.writeln();
  }
}

String _unescapePdfString(String s) {
  final sb = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (ch == r'\' && i + 1 < s.length) {
      final next = s[++i];
      switch (next) {
        case 'n':
          sb.write('\n');
        case 'r':
          sb.write('\r');
        case 't':
          sb.write('\t');
        case '(':
        case ')':
        case r'\':
          sb.write(next);
        default:
          sb.write(next);
      }
    } else {
      sb.write(ch);
    }
  }
  return sb.toString();
}

/// Màn hình đọc PDF offline dùng `pdfx` (Android PdfRenderer):
/// cuộn mượt, pinch-to-zoom, nhảy trang, xem số trang và tích hợp Trợ lý AI.
class PdfViewerPage extends StatefulWidget {
  const PdfViewerPage({
    super.key,
    required this.document,
    required this.bytes,
    this.onOpenAi,
  });

  final DocumentRef document;
  final Uint8List bytes;
  final VoidCallback? onOpenAi;

  @override
  State<PdfViewerPage> createState() => _PdfViewerPageState();
}

class _PdfViewerPageState extends State<PdfViewerPage> {
  late final PdfControllerPinch _pdfController = PdfControllerPinch(
    document: PdfDocument.openData(widget.bytes),
  );
  int _currentPage = 1;
  int _pageCount = 0;

  @override
  void dispose() {
    _pdfController.dispose();
    super.dispose();
  }

  Future<void> _jumpToPage() async {
    if (_pageCount <= 0) return;
    final input = TextEditingController(text: '$_currentPage');
    final target = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đi tới trang'),
        content: TextField(
          controller: input,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: '1 – $_pageCount'),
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
    if (target < 1 || target > _pageCount) {
      showSnack(context, 'Số trang phải từ 1 đến $_pageCount.');
      return;
    }
    _pdfController.jumpToPage(target);
  }

  @override
  Widget build(BuildContext context) {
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
          if (_pageCount > 0)
            TextButton(
              onPressed: _jumpToPage,
              child: Text('$_currentPage/$_pageCount'),
            ),
        ],
      ),
      body: PdfViewPinch(
        controller: _pdfController,
        onDocumentLoaded: (doc) {
          if (mounted) {
            setState(() {
              _pageCount = doc.pagesCount;
              _currentPage = 1;
            });
          }
        },
        onPageChanged: (page) {
          if (mounted) {
            setState(() => _currentPage = page);
          }
        },
        builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
          options: const DefaultBuilderOptions(),
          documentLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          pageLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          errorBuilder: (_, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Không đọc được file PDF: $error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
