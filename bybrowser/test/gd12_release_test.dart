import 'dart:io';
import 'dart:typed_data';

import 'package:bybrowser/core/models/document_ref.dart';
import 'package:bybrowser/features/ai_assistant/ai_settings.dart';
import 'package:bybrowser/features/ai_assistant/document_context_extractor.dart';
import 'package:bybrowser/features/ai_assistant/gemini_client.dart';
import 'package:bybrowser/features/docx_editor/docx/docx_reader.dart';
import 'package:bybrowser/features/pptx_viewer/pptx_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// GĐ12 — bổ sung unit test cho các phần còn thiếu độ phủ.
void main() {
  group('DocumentRef', () {
    test('encode/decode round-trip giữ đủ trường', () {
      final ref = DocumentRef(
        uri: 'content://doc/bao.cao.2026.xlsx',
        name: 'bao.cao.2026.xlsx',
        size: 2048,
        mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        lastOpened: DateTime.utc(2026, 12, 3, 8, 30),
      );
      final back = DocumentRef.decode(ref.encode());
      expect(back, ref);
      expect(back.name, ref.name);
      expect(back.size, 2048);
      expect(back.mime, ref.mime);
      expect(back.lastOpened, ref.lastOpened);
      expect(back.extension, 'xlsx');
      expect(back.kind, DocumentKind.xlsx);
    });

    test('decode chịu được trường thiếu / lastOpened hỏng', () {
      final back = DocumentRef.fromJson({
        'uri': 'content://x',
        'name': 'x',
        'lastOpened': 'không-phải-ngày',
      });
      expect(back.size, isNull);
      expect(back.lastOpened, isNull);
      expect(back.extension, '');
      expect(back.kind, DocumentKind.unsupported);
    });

    test('copyWith và equality theo uri', () {
      const a = DocumentRef(uri: 'content://a', name: 'a.txt');
      final b = a.copyWith(name: 'b.md');
      expect(b, a); // cùng uri
      expect(b.kind, DocumentKind.markdown);
      expect({a, b}.length, 1);
    });

    test('formatFileSize', () {
      expect(formatFileSize(null), '');
      expect(formatFileSize(512), '512 B');
      expect(formatFileSize(2048), '2.0 KB');
      expect(formatFileSize(3 * 1024 * 1024), '3.00 MB');
    });
  });

  group('GeminiClient lỗi mạng & đầu vào', () {
    test('không có API key → GeminiException, không gọi HTTP', () async {
      var called = false;
      final client = GeminiClient(
        httpClient: MockClient((_) async {
          called = true;
          return http.Response('', 200);
        }),
      );
      await expectLater(
        client
            .streamGenerateContent(
              apiKey: '   ',
              model: kDefaultGeminiModel,
              history: const [GeminiMessage(role: 'user', text: 'hi')],
            )
            .toList(),
        throwsA(isA<GeminiException>()),
      );
      expect(called, isFalse);
    });

    test('mất mạng (SocketException) → thông báo tiếng Việt', () async {
      final client = GeminiClient(
        httpClient: MockClient.streaming(
          (_, _) async => throw const SocketException('offline'),
        ),
      );
      await expectLater(
        client
            .streamGenerateContent(
              apiKey: 'k',
              model: kDefaultGeminiModel,
              history: const [GeminiMessage(role: 'user', text: 'hi')],
            )
            .toList(),
        throwsA(isA<GeminiException>()
            .having((e) => e.statusCode, 'statusCode', isNull)
            .having((e) => e.message, 'message', isNotEmpty)),
      );
    });

    test('SSE bỏ qua dòng rác / JSON thiếu candidates', () async {
      final client = GeminiClient(
        httpClient: MockClient.streaming((_, _) async {
          const sse = ': keep-alive\n\n'
              'data: {"candidates":[]}\n\n'
              'data: {"candidates":[{"content":{"parts":[{"text":"OK"}]}}]}\n\n'
              'data: [DONE]\n\n';
          return http.StreamedResponse(Stream.value(sse.codeUnits), 200);
        }),
      );
      final out = await client
          .streamGenerateContent(
            apiKey: 'k',
            model: kDefaultGeminiModel,
            history: const [GeminiMessage(role: 'user', text: 'hi')],
          )
          .join();
      expect(out, 'OK');
    });
  });

  group('DocumentContextExtractor (Word / PPTX / PDF)', () {
    test('fromDocx gồm text và nội dung bảng', () {
      final bytes = File('test/fixtures/mau.docx').readAsBytesSync();
      final docx = DocxReader.read(Uint8List.fromList(bytes));
      const ref = DocumentRef(uri: 'u', name: 'mau.docx');
      final ctx = DocumentContextExtractor.fromDocx(
        ref,
        docx,
        docx.delta.toList().map((op) => op.data is String ? op.data : '').join(),
      );
      expect(ctx.kind, DocumentKind.docx);
      expect(ctx.text, contains('Báo cáo thử nghiệm'));
      expect(ctx.text, contains('[Bảng 1]'));
      expect(ctx.buildSystemInstruction(), contains('mau.docx'));
    });

    test('fromPptx đếm slide và trích text', () {
      final bytes = File('test/fixtures/mau.pptx').readAsBytesSync();
      final pptx = PptxReader.read(Uint8List.fromList(bytes));
      const ref = DocumentRef(uri: 'u', name: 'mau.pptx');
      final ctx = DocumentContextExtractor.fromPptx(ref, pptx);
      expect(ctx.kind, DocumentKind.pptx);
      expect(ctx.note, contains('${pptx.slides.length} slide'));
      expect(ctx.text, contains('Slide 1'));
      expect(
        DocumentContextExtractor.quickActionsFor(DocumentKind.pptx),
        isNotEmpty,
      );
    });

    test('fromPdf: PDF có text dùng text, PDF scan quá 10 MB không gửi inline', () {
      const ref = DocumentRef(uri: 'u', name: 'a.pdf');
      final withText = DocumentContextExtractor.fromPdf(
        ref,
        Uint8List(10),
        extractedText: '--- Trang 1 ---\nNội dung',
      );
      expect(withText.inlinePdfBytes, isNull);
      expect(withText.text, contains('Nội dung'));

      final huge = DocumentContextExtractor.fromPdf(
        ref,
        Uint8List(kMaxInlinePdfBytes + 1),
        extractedText: '',
      );
      expect(huge.inlinePdfBytes, isNull);
      expect(huge.note, contains('10 MB'));
    });
  });
}
