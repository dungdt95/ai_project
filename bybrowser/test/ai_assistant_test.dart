import 'dart:convert';
import 'dart:typed_data';

import 'package:bybrowser/core/models/document_ref.dart';
import 'package:bybrowser/core/recent/recent_files.dart';
import 'package:bybrowser/features/ai_assistant/ai_assistant_sheet.dart';
import 'package:bybrowser/features/ai_assistant/ai_settings.dart';
import 'package:bybrowser/features/ai_assistant/document_context_extractor.dart';
import 'package:bybrowser/features/ai_assistant/gemini_client.dart';
import 'package:bybrowser/features/home/file_templates.dart';
import 'package:bybrowser/features/markdown_editor/markdown_editor_page.dart';
import 'package:bybrowser/features/excel_editor/xlsx/xlsx_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemSecureStore implements SecureKeyStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AiSettings', () {
    test('lưu/đọc API key an toàn, model mặc định và cờ quyền riêng tư', () async {
      final store = _MemSecureStore();
      final settings = AiSettings(secureStore: store);
      await settings.load();
      expect(settings.hasApiKey, isFalse);
      expect(settings.model, kDefaultGeminiModel);
      expect(settings.hasAcceptedPrivacy, isFalse);

      await settings.setApiKey('test-key-123');
      await settings.setModel('gemini-flash-lite-latest');
      await settings.acceptPrivacy();

      final reloaded = AiSettings(secureStore: store);
      await reloaded.load();
      expect(reloaded.apiKey, 'test-key-123');
      expect(reloaded.hasApiKey, isTrue);
      expect(reloaded.hasAcceptedPrivacy, isTrue);

      await reloaded.clearApiKey();
      expect(reloaded.hasApiKey, isFalse);
    });
  });

  group('GeminiClient (Mock HTTP/SSE)', () {
    test('streamGenerateContent parse SSE và gửi header x-goog-api-key', () async {
      String? capturedKey;
      Uri? capturedUri;
      final mock = MockClient.streaming((req, _) async {
        capturedKey = req.headers['x-goog-api-key'];
        capturedUri = req.url;
        final sse = [
          'data: ${jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Xin chào '},
                  ],
                },
              },
            ],
          })}\n\n',
          'data: ${jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'ByBrowser!'},
                  ],
                },
              },
            ],
          })}\n\n',
          'data: [DONE]\n\n',
        ].join();
        return http.StreamedResponse(
          Stream.value(utf8.encode(sse)),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final client = GeminiClient(httpClient: mock);
      final chunks = await client
          .streamGenerateContent(
            apiKey: 'secret-key',
            model: kDefaultGeminiModel,
            history: const [GeminiMessage(role: 'user', text: 'Tóm tắt')],
            systemInstruction: 'Ngữ cảnh tài liệu',
          )
          .toList();

      expect(capturedKey, 'secret-key');
      expect(capturedUri.toString(), contains('gemini-flash-lite-latest:streamGenerateContent'));
      expect(chunks.join(), 'Xin chào ByBrowser!');
    });

    test('ánh xạ lỗi HTTP 403 và 429 sang tiếng Việt rõ ràng', () async {
      final mock403 = MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          Stream.value(utf8.encode('{"error":{"message":"Forbidden"}}')),
          403,
        ),
      );
      final c403 = GeminiClient(httpClient: mock403);
      await expectLater(
        c403
            .streamGenerateContent(
              apiKey: 'bad',
              model: kDefaultGeminiModel,
              history: const [GeminiMessage(role: 'user', text: 'hi')],
            )
            .toList(),
        throwsA(isA<GeminiException>().having((e) => e.statusCode, 'code', 403)),
      );

      final mock429 = MockClient(
        (_) async => http.Response('{"error":{"message":"Quota"}}', 429),
      );
      final c429 = GeminiClient(httpClient: mock429);
      await expectLater(
        c429.testConnection(apiKey: 'k', model: kDefaultGeminiModel),
        throwsA(isA<GeminiException>().having((e) => e.statusCode, 'code', 429)),
      );
    });
  });

  group('DocumentContextExtractor', () {
    test('rút gọn thông minh văn bản dài và xử lý PDF scan inline', () {
      const ref = DocumentRef(uri: 'u', name: 'long.txt');
      final longText = 'A' * 500;
      final ctx = DocumentContextExtractor.fromText(ref, longText, maxChars: 100);
      expect(ctx.truncated, isTrue);
      expect(ctx.text, contains('đã lược bỏ'));

      const pdfRef = DocumentRef(uri: 'u', name: 'scan.pdf');
      final smallPdf = Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
      final pdfCtx = DocumentContextExtractor.fromPdf(
        pdfRef,
        smallPdf,
        extractedText: '',
      );
      expect(pdfCtx.inlinePdfBytes, isNotNull);
      expect(pdfCtx.isEmpty, isFalse);
    });

    test('trích xuất Workbook thành ngữ cảnh bảng', () {
      final wb = XlsxReader.read(FileTemplates.blankXlsx(sheetName: 'DoanhThu'));
      wb.sheets.first.ensureCell(0, 0)
        ..raw = 'Tháng'
        ..type = wb.sheets.first.ensureCell(0, 0).type;
      const ref = DocumentRef(uri: 'u', name: 'dt.xlsx');
      final ctx = DocumentContextExtractor.fromWorkbook(ref, wb);
      expect(ctx.text, contains('DoanhThu'));
      expect(
        DocumentContextExtractor.quickActionsFor(DocumentKind.xlsx)
            .any((a) => a.label.contains('Phân tích')),
        isTrue,
      );
    });
  });

  group('Widget tests: MarkdownEditorPage & AiAssistantSheet', () {
    testWidgets('MarkdownEditorPage chuyển Preview ↔ Chỉnh sửa và mở Mục lục', (tester) async {
      final recents = RecentFilesStore();
      await tester.pumpWidget(
        MaterialApp(
          home: MarkdownEditorPage(
            document: const DocumentRef(uri: 'content://md', name: 'note.md'),
            bytes: Uint8List.fromList(utf8.encode('# Chương 1\n\nNội dung **đậm**')),
            recents: recents,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mặc định ở chế độ xem trước.
      expect(find.byTooltip('Chỉnh sửa mã nguồn'), findsOneWidget);
      expect(find.byTooltip('Mục lục'), findsOneWidget);

      // Mở Mục lục.
      await tester.tap(find.byTooltip('Mục lục'));
      await tester.pumpAndSettle();
      expect(find.text('Chương 1'), findsWidgets);
      Navigator.of(tester.element(find.text('Mục lục (1)'))).pop();
      await tester.pumpAndSettle();

      // Chuyển sang Chỉnh sửa.
      await tester.tap(find.byTooltip('Chỉnh sửa mã nguồn'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Xem trước Markdown'), findsOneWidget);
    });

    testWidgets('AiAssistantSheet chạy Quick Action và hiển thị phản hồi SSE', (tester) async {
      final settings = AiSettings(secureStore: _MemSecureStore());
      await settings.load();
      await settings.setApiKey('mock-key');
      await settings.acceptPrivacy();

      final mockClient = GeminiClient(
        httpClient: MockClient.streaming((_, _) async {
          final sse =
              'data: ${jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {'text': 'Tóm tắt mẫu từ Gemini.'},
                      ],
                    },
                  },
                ],
              })}\n\n';
          return http.StreamedResponse(Stream.value(utf8.encode(sse)), 200);
        }),
      );

      String? inserted;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiAssistantSheet(
              settings: settings,
              client: mockClient,
              loadContext: () async => const DocumentAiContext(
                title: 'bao_cao.md',
                kind: DocumentKind.markdown,
                text: '# Báo cáo\nDoanh thu tăng 20%.',
              ),
              onInsertText: (v) => inserted = v,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tóm tắt ngắn'), findsOneWidget);
      await tester.tap(find.text('Tóm tắt ngắn'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tóm tắt mẫu từ Gemini.'), findsOneWidget);
      expect(find.text('Chèn vào file'), findsOneWidget);
      await tester.tap(find.text('Chèn vào file'));
      await tester.pumpAndSettle();
      expect(inserted, 'Tóm tắt mẫu từ Gemini.');
    });
  });
}
