import 'dart:io';
import 'dart:typed_data';

import 'package:bybrowser/core/encoding/text_codec.dart';
import 'package:bybrowser/core/models/document_ref.dart';
import 'package:bybrowser/core/recent/recent_files.dart';
import 'package:bybrowser/features/docx_editor/docx/docx_reader.dart';
import 'package:bybrowser/features/excel_editor/excel_controller.dart';
import 'package:bybrowser/features/excel_editor/xlsx/xlsx_reader.dart';
import 'package:bybrowser/features/excel_editor/xlsx/xlsx_writer.dart';
import 'package:bybrowser/features/home/file_templates.dart';
import 'package:bybrowser/features/html_viewer/html_viewer_page.dart';
import 'package:bybrowser/features/markdown_editor/markdown_editor_page.dart';
import 'package:bybrowser/features/pptx_viewer/pptx_reader.dart';
import 'package:bybrowser/features/text_editor/format_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('DocumentRef.kind', () {
    test('nhận diện các định dạng mới theo đuôi và MIME', () {
      expect(
        const DocumentRef(uri: 'u', name: 'readme.md').kind,
        DocumentKind.markdown,
      );
      expect(
        const DocumentRef(uri: 'u', name: 'doc.pdf').kind,
        DocumentKind.pdf,
      );
      expect(
        const DocumentRef(uri: 'u', name: 'index.html').kind,
        DocumentKind.html,
      );
      expect(
        const DocumentRef(uri: 'u', name: 'deck.pptx').kind,
        DocumentKind.pptx,
      );
      expect(
        const DocumentRef(uri: 'u', name: 'noext', mime: 'application/pdf').kind,
        DocumentKind.pdf,
      );
      expect(
        const DocumentRef(uri: 'u', name: 'noext', mime: 'text/markdown').kind,
        DocumentKind.markdown,
      );
    });
  });

  group('PptxReader', () {
    test('đọc được fixture mau.pptx', () {
      final bytes = File('test/fixtures/mau.pptx').readAsBytesSync();
      final doc = PptxReader.read(Uint8List.fromList(bytes));
      expect(doc.slides, isNotEmpty);
      expect(doc.toPlainText(), contains('Slide 1'));
    });

    test('ném PptxFormatException với dữ liệu hỏng', () {
      expect(
        () => PptxReader.read(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<PptxFormatException>()),
      );
    });
  });

  group('Markdown & HTML helpers', () {
    test('extractMarkdownHeadings bỏ qua code fence', () {
      const md = '''
# Tiêu đề 1
```
# Không phải tiêu đề
```
## Mục 2
### Mục 3
''';
      final headings = extractMarkdownHeadings(md);
      expect(headings.map((h) => (h.level, h.title)).toList(), [
        (1, 'Tiêu đề 1'),
        (2, 'Mục 2'),
        (3, 'Mục 3'),
      ]);
    });

    test('sanitizeHtmlForOfflinePreview loại bỏ script/iframe/link', () {
      const html =
          '<html><head><link rel="stylesheet" href="https://x/a.css">'
          '<script>alert(1)</script></head>'
          '<body><h1>Xin chào</h1><iframe src="https://x"></iframe></body></html>';
      final clean = sanitizeHtmlForOfflinePreview(html);
      expect(clean, contains('<h1>Xin chào</h1>'));
      expect(clean, isNot(contains('<script')));
      expect(clean, isNot(contains('<iframe')));
      expect(clean, isNot(contains('<link')));
    });
  });

  group('TextFormatUtils (JSON / XML)', () {
    test('format & validate JSON hợp lệ và lỗi', () {
      final ok = TextFormatUtils.formatJson('{"a":1,"b":[2,3]}');
      expect(ok.isOk, isTrue);
      expect(ok.formatted, contains('\n  "a": 1'));
      expect(TextFormatUtils.validateJson('{bad').isOk, isFalse);
    });

    test('format & validate XML hợp lệ và lỗi', () {
      final ok = TextFormatUtils.formatXml('<root><item>1</item></root>');
      expect(ok.isOk, isTrue);
      expect(ok.formatted, contains('\n  <item>1</item>'));
      expect(TextFormatUtils.validateXml('<root><unclosed></root>').isOk, isFalse);
    });
  });

  group('FileTemplates & Excel sheet management', () {
    test('blankXlsx đọc lại được và thêm/đổi tên/xóa sheet round-trip', () {
      final bytes = FileTemplates.blankXlsx(sheetName: 'Chính');
      final wb = XlsxReader.read(bytes);
      expect(wb.sheets.length, 1);
      expect(wb.sheets.first.name, 'Chính');

      final ctrl = ExcelController(wb);
      ctrl.addSheet('Phụ');
      expect(wb.sheets.length, 2);
      ctrl.renameSheet(1, 'Tổng hợp');
      expect(wb.sheets[1].name, 'Tổng hợp');
      ctrl.setCellInput(0, 0, 'Xin chào');

      final out = XlsxWriter.write(wb);
      final wb2 = XlsxReader.read(out);
      expect(wb2.sheets.map((s) => s.name).toList(), ['Chính', 'Tổng hợp']);
      expect(wb2.sheets[1].cellAt(0, 0)?.raw, 'Xin chào');

      expect(ctrl.deleteSheet(0), isTrue);
      final out2 = XlsxWriter.write(wb);
      final wb3 = XlsxReader.read(out2);
      expect(wb3.sheets.length, 1);
      expect(wb3.sheets.first.name, 'Tổng hợp');
    });

    test('blankDocx đọc lại được bằng DocxReader', () {
      final bytes = FileTemplates.blankDocx();
      final doc = DocxReader.read(bytes);
      expect(doc.delta, isNotEmpty);
    });
  });

  group('Windows-1258 / Windows-1252 decoding', () {
    test('tự nhận Windows-1258 từ fixture mau_win1258.csv', () {
      final bytes = File('test/fixtures/mau_win1258.csv').readAsBytesSync();
      final d = TextCodec.decode(Uint8List.fromList(bytes));
      expect(d.encoding, TextEncoding.windows1258);
      expect(d.text.trim(), isNotEmpty);
    });

    test('tự nhận Windows-1252 từ fixture mau_win1252.csv', () {
      final bytes = File('test/fixtures/mau_win1252.csv').readAsBytesSync();
      final d = TextCodec.decode(Uint8List.fromList(bytes));
      expect(
        d.encoding == TextEncoding.windows1252 || d.encoding == TextEncoding.latin1,
        isTrue,
      );
    });
  });

  group('RecentFilesStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('touch, remove, restoreAt và clearAll', () async {
      final store = RecentFilesStore();
      await store.load();
      const a = DocumentRef(uri: 'content://a', name: 'a.txt', size: 10);
      const b = DocumentRef(uri: 'content://b', name: 'b.md', size: 20);
      await store.touch(a);
      await store.touch(b);
      expect(store.items.map((e) => e.uri).toList(), ['content://b', 'content://a']);

      await store.remove('content://b');
      expect(store.items.length, 1);

      await store.restoreAt(0, b);
      expect(store.items.first.uri, 'content://b');

      await store.clearAll();
      expect(store.items, isEmpty);
    });
  });
}
