import 'dart:typed_data';

import '../../core/models/document_ref.dart';
import '../docx_editor/docx/docx_model.dart';
import '../excel_editor/xlsx/number_format.dart';
import '../excel_editor/xlsx/xlsx_model.dart';
import '../pptx_viewer/pptx_reader.dart';

/// Giới hạn ký tự ngữ cảnh mặc định gửi cho Gemini Flash Lite (~30k token).
const kMaxAiContextChars = 120000;

/// Giới hạn kích thước PDF scan gửi trực tiếp qua `inlineData` (10 MB).
const kMaxInlinePdfBytes = 10 * 1024 * 1024;

class AiQuickAction {
  const AiQuickAction({
    required this.label,
    required this.prompt,
  });

  final String label;
  final String prompt;
}

class DocumentAiContext {
  const DocumentAiContext({
    required this.title,
    required this.kind,
    required this.text,
    this.extension = '',
    this.inlinePdfBytes,
    this.truncated = false,
    this.note,
  });

  final String title;
  final DocumentKind kind;
  final String text;
  final String extension;
  final Uint8List? inlinePdfBytes;
  final bool truncated;
  final String? note;

  bool get isEmpty => text.trim().isEmpty && inlinePdfBytes == null;

  String buildSystemInstruction() {
    final buf = StringBuffer()
      ..writeln(
        'Bạn là trợ lý AI phân tích tài liệu tích hợp trong ứng dụng ByBrowser. '
        'Hãy trả lời rõ ràng, chính xác bằng tiếng Việt (trừ khi người dùng yêu cầu ngôn ngữ khác), '
        'chỉ dựa trên nội dung tài liệu được cung cấp và định dạng kết quả bằng Markdown dễ đọc.',
      )
      ..writeln('Tệp đang mở: "$title" (${kind.label}).');
    if (note != null && note!.isNotEmpty) {
      buf.writeln('Ghi chú ngữ cảnh: $note');
    }
    if (text.trim().isNotEmpty) {
      buf.writeln('\n--- NỘI DUNG TÀI LIỆU ---');
      buf.writeln(text);
      buf.writeln('--- HẾT NỘI DUNG TÀI LIỆU ---');
    } else if (inlinePdfBytes != null) {
      buf.writeln(
        'Tài liệu PDF đính kèm ở dạng tệp gốc (PDF scan). Hãy đọc trực tiếp nội dung trong tệp PDF.',
      );
    }
    return buf.toString();
  }
}

/// Trích xuất & chuẩn hóa ngữ cảnh tài liệu cho mọi định dạng của ByBrowser.
class DocumentContextExtractor {
  DocumentContextExtractor._();

  static DocumentAiContext fromText(
    DocumentRef doc,
    String content, {
    DocumentKind? kindOverride,
    int maxChars = kMaxAiContextChars,
  }) {
    final (trimmed, truncated) = _truncateSmart(content, maxChars);
    return DocumentAiContext(
      title: doc.name,
      kind: kindOverride ?? doc.kind,
      extension: doc.extension,
      text: trimmed,
      truncated: truncated,
      note: truncated
          ? 'Tài liệu dài, đã trích phần đầu và phần cuối (tối đa $maxChars ký tự).'
          : null,
    );
  }

  static DocumentAiContext fromWorkbook(
    DocumentRef doc,
    Workbook workbook, {
    int maxRowsPerSheet = 200,
    int maxCols = 30,
    int maxChars = kMaxAiContextChars,
  }) {
    final buf = StringBuffer();
    buf.writeln('Tổng số sheet: ${workbook.sheets.length}');
    var truncated = false;

    for (final ws in workbook.sheets) {
      final totalRows = ws.maxRow + 1;
      final totalCols = ws.maxCol + 1;
      buf.writeln('\n### Sheet: ${ws.name} ($totalRows dòng × $totalCols cột)');
      final rowLimit = totalRows < maxRowsPerSheet ? totalRows : maxRowsPerSheet;
      final colLimit = totalCols < maxCols ? totalCols : maxCols;
      if (totalRows > maxRowsPerSheet || totalCols > maxCols) {
        truncated = true;
      }
      for (var r = 0; r < rowLimit; r++) {
        final rowCells = <String>[];
        var hasData = false;
        for (var c = 0; c < colLimit; c++) {
          final cell = ws.cellAt(r, c);
          if (cell == null || cell.isEmpty) {
            rowCells.add('');
          } else {
            hasData = true;
            final disp = XlsxNumberFormat.display(cell, workbook.styles);
            final formulaSuffix =
                cell.formula != null ? ' [=${cell.formula}]' : '';
            rowCells.add(
              '$disp$formulaSuffix'.replaceAll('\n', ' ').replaceAll('\t', ' '),
            );
          }
        }
        if (hasData) {
          buf.writeln('R${r + 1}\t${rowCells.join('\t')}');
        }
      }
    }

    final (finalText, charTruncated) = _truncateSmart(buf.toString(), maxChars);
    final isTrunc = truncated || charTruncated;
    return DocumentAiContext(
      title: doc.name,
      kind: doc.kind,
      extension: doc.extension,
      text: finalText,
      truncated: isTrunc,
      note: isTrunc
          ? 'Bảng tính lớn, đã trích tối đa $maxRowsPerSheet dòng và $maxCols cột mỗi sheet.'
          : null,
    );
  }

  static DocumentAiContext fromDocx(
    DocumentRef doc,
    DocxDocument docx,
    String plainText, {
    int maxChars = kMaxAiContextChars,
  }) {
    final buf = StringBuffer(plainText.trim());
    var tableIdx = 0;
    for (final raw in docx.blockRaws.values) {
      final rows = raw.tableRows;
      if (rows == null || rows.isEmpty) continue;
      tableIdx++;
      buf.writeln('\n\n[Bảng $tableIdx]');
      for (final r in rows) {
        buf.writeln(r.map((c) => c.replaceAll('\n', ' ')).join(' | '));
      }
    }
    final (trimmed, truncated) = _truncateSmart(buf.toString().trim(), maxChars);
    return DocumentAiContext(
      title: doc.name,
      kind: DocumentKind.docx,
      extension: doc.extension,
      text: trimmed,
      truncated: truncated,
      note: truncated ? 'Tài liệu Word dài, đã rút gọn ngữ cảnh.' : null,
    );
  }

  static DocumentAiContext fromPptx(
    DocumentRef doc,
    PptxDocument pptx, {
    int maxChars = kMaxAiContextChars,
  }) {
    final (trimmed, truncated) = _truncateSmart(pptx.toPlainText(), maxChars);
    return DocumentAiContext(
      title: doc.name,
      kind: DocumentKind.pptx,
      extension: doc.extension,
      text: trimmed,
      truncated: truncated,
      note: '${pptx.slides.length} slide${truncated ? ' (đã rút gọn)' : ''}',
    );
  }

  static DocumentAiContext fromPdf(
    DocumentRef doc,
    Uint8List bytes, {
    required String extractedText,
    int maxChars = kMaxAiContextChars,
  }) {
    if (extractedText.trim().isNotEmpty) {
      final (trimmed, truncated) = _truncateSmart(extractedText, maxChars);
      return DocumentAiContext(
        title: doc.name,
        kind: DocumentKind.pdf,
        extension: doc.extension,
        text: trimmed,
        truncated: truncated,
        note: truncated ? 'PDF nhiều trang, đã rút gọn ngữ cảnh.' : null,
      );
    }
    // PDF scan không có lớp text → gửi trực tiếp file PDF nếu <= 10 MB.
    if (bytes.length <= kMaxInlinePdfBytes) {
      return DocumentAiContext(
        title: doc.name,
        kind: DocumentKind.pdf,
        extension: doc.extension,
        text: '',
        inlinePdfBytes: bytes,
        note: 'PDF scan — gửi trực tiếp tệp PDF cho Gemini OCR & phân tích.',
      );
    }
    return DocumentAiContext(
      title: doc.name,
      kind: DocumentKind.pdf,
      extension: doc.extension,
      text: '',
      note:
          'PDF dạng ảnh scan lớn hơn 10 MB nên chưa thể gửi trực tiếp lên Gemini.',
    );
  }

  static List<AiQuickAction> quickActionsFor(
    DocumentKind kind, {
    String extension = '',
  }) {
    final isCode = _codeExtensions.contains(extension.toLowerCase());
    if (kind == DocumentKind.xlsx || kind == DocumentKind.csv) {
      return const [
        AiQuickAction(
          label: 'Phân tích số liệu',
          prompt:
              'Hãy phân tích tổng quan bảng dữ liệu này: các chỉ số chính, xu hướng nổi bật và kết luận quan trọng.',
        ),
        AiQuickAction(
          label: 'Tìm bất thường',
          prompt:
              'Kiểm tra bảng dữ liệu này và chỉ ra các giá trị bất thường, ô trống quan trọng hoặc khả năng sai lệch dữ liệu.',
        ),
        AiQuickAction(
          label: 'Giải thích công thức',
          prompt:
              'Giải thích các công thức và logic tính toán đang có trong bảng tính này một cách dễ hiểu.',
        ),
        AiQuickAction(
          label: 'Tóm tắt ngắn',
          prompt: 'Tóm tắt ngắn gọn nội dung bảng dữ liệu này thành 3–5 gạch đầu dòng.',
        ),
      ];
    }
    if (isCode) {
      return const [
        AiQuickAction(
          label: 'Giải thích mã nguồn',
          prompt:
              'Giải thích mục đích, cấu trúc và luồng hoạt động chính của file mã nguồn/cấu hình này.',
        ),
        AiQuickAction(
          label: 'Tìm lỗi & tối ưu',
          prompt:
              'Review mã nguồn này, chỉ ra lỗi tiềm ẩn, rủi ro bảo mật hoặc điểm có thể tối ưu.',
        ),
        AiQuickAction(
          label: 'Tóm tắt ngắn',
          prompt: 'Tóm tắt ngắn gọn file này làm gì.',
        ),
      ];
    }
    return const [
      AiQuickAction(
        label: 'Tóm tắt ngắn',
        prompt:
            'Hãy tóm tắt ngắn gọn nội dung chính của tài liệu này theo cấu trúc rõ ràng.',
      ),
      AiQuickAction(
        label: 'Ý chính & Việc cần làm',
        prompt:
            'Trích xuất các ý chính quan trọng nhất và danh sách việc cần làm (Action Items) nếu có trong tài liệu.',
      ),
      AiQuickAction(
        label: 'Dịch Việt ↔ Anh',
        prompt:
            'Nếu tài liệu là tiếng Anh hãy dịch tóm tắt và các phần chính sang tiếng Việt; nếu là tiếng Việt hãy dịch sang tiếng Anh tự nhiên.',
      ),
    ];
  }

  static (String, bool) _truncateSmart(String input, int maxChars) {
    if (input.length <= maxChars) return (input, false);
    final headLen = (maxChars * 0.75).floor();
    final tailLen = maxChars - headLen;
    final head = input.substring(0, headLen);
    final tail = input.substring(input.length - tailLen);
    return (
      '$head\n\n...[đã lược bỏ ${input.length - maxChars} ký tự ở giữa]...\n\n$tail',
      true,
    );
  }

  static const _codeExtensions = <String>{
    'json', 'xml', 'yaml', 'yml', 'toml', 'ini', 'sql',
    'dart', 'js', 'ts', 'jsx', 'tsx', 'py', 'java', 'kt', 'kts',
    'c', 'h', 'cpp', 'hpp', 'cs', 'go', 'rs', 'php', 'rb', 'sh', 'ps1',
    'css', 'scss', 'html', 'htm',
  };
}
