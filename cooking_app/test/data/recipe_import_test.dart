import 'dart:convert';
import 'dart:typed_data';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/ai/gemini_client.dart';
import 'package:cooking_app/core/services/web_page_fetcher.dart';
import 'package:cooking_app/data/recipe_ai_service.dart';
import 'package:cooking_app/data/recipe_import_service.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

/// Adapter Dio giả cho tải trang web: ghi request, trả thân/đầu đề tuỳ ý.
class _WebAdapter implements HttpClientAdapter {
  _WebAdapter({
    this.status = 200,
    this.contentType = 'text/html; charset=utf-8',
    this.chunks = const [],
    this.contentLength,
    this.error,
  });

  final int status;
  final String? contentType;
  final List<List<int>> chunks;
  final int? contentLength;
  final DioException Function(RequestOptions)? error;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (error != null) throw error!(options);
    return ResponseBody(
      () async* {
        for (final c in chunks) {
          yield Uint8List.fromList(c);
        }
      }(),
      status,
      headers: {
        if (contentType != null) Headers.contentTypeHeader: [contentType!],
        if (contentLength != null)
          Headers.contentLengthHeader: ['$contentLength'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DioWebPageFetcher _fetcher(_WebAdapter a) =>
    DioWebPageFetcher(DioWebPageFetcher.createDio()..httpClientAdapter = a);

List<List<int>> _html(String s) => [utf8.encode(s)];

class _FakeFetcher implements WebPageFetcher {
  _FakeFetcher(this.html);
  final String html;
  final List<Uri> urls = [];

  @override
  Future<String> fetchHtml(Uri url) async {
    urls.add(url);
    return html;
  }
}

const _profile = FamilyProfile();

void main() {
  group('DioWebPageFetcher', () {
    test(
      'tải HTML UTF-8; Dio riêng: không header API key, không baseUrl Gemini',
      () async {
        final a = _WebAdapter(chunks: _html('<p>Cá kho tộ</p>'));
        final html = await _fetcher(a)
            .fetchHtml(Uri.parse('https://blog.vn/ca-kho'));
        expect(html, '<p>Cá kho tộ</p>');
        final req = a.requests.single;
        expect(req.uri.host, 'blog.vn');
        expect(
          req.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('x-goog-api-key')),
        );
        expect(
          req.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('authorization')),
        );
        expect(req.baseUrl, isNot(contains('googleapis')));
      },
    );

    test('timeout 15s, ≤ 2 MB', () {
      final dio = DioWebPageFetcher.createDio();
      expect(dio.options.connectTimeout, const Duration(seconds: 15));
      expect(dio.options.receiveTimeout, const Duration(seconds: 15));
      expect(DioWebPageFetcher.maxBytes, 2 * 1024 * 1024);
    });

    test('chỉ nhận text/html: JSON, PDF, ảnh bị từ chối', () async {
      for (final type in [
        'application/json',
        'application/pdf',
        'image/png',
        null,
      ]) {
        final a = _WebAdapter(contentType: type, chunks: _html('x'));
        await expectLater(
          _fetcher(a).fetchHtml(Uri.parse('https://a.vn/x')),
          throwsA(
            isA<ImportFetchException>().having(
              (e) => e.message,
              'm',
              contains('dán'),
            ),
          ),
          reason: '$type',
        );
      }
    });

    test('Content-Length > 2 MB → từ chối, chưa đọc thân', () async {
      final a = _WebAdapter(contentLength: 3 * 1024 * 1024, chunks: _html('x'));
      await expectLater(
        _fetcher(a).fetchHtml(Uri.parse('https://a.vn/x')),
        throwsA(
          isA<ImportFetchException>().having(
            (e) => e.message,
            'm',
            contains('2 MB'),
          ),
        ),
      );
    });

    test(
      'thân vượt 2 MB (không có Content-Length) → dừng đọc giữa chừng',
      () async {
        final chunk = List<int>.filled(512 * 1024, 65);
        final a = _WebAdapter(chunks: [for (var i = 0; i < 40; i++) chunk]);
        await expectLater(
          _fetcher(a).fetchHtml(Uri.parse('https://a.vn/x')),
          throwsA(
            isA<ImportFetchException>().having(
              (e) => e.message,
              'm',
              contains('2 MB'),
            ),
          ),
        );
      },
    );

    test('đúng 2 MB vẫn nhận', () async {
      final a = _WebAdapter(
        chunks: [List<int>.filled(DioWebPageFetcher.maxBytes, 66)],
      );
      final html = await _fetcher(a).fetchHtml(Uri.parse('https://a.vn/x'));
      expect(html.length, DioWebPageFetcher.maxBytes);
    });

    test(
      'mã lỗi 404/403 và mất mạng/timeout → thông điệp tiếng Việt gợi ý dán',
      () async {
        for (final code in [404, 403]) {
          await expectLater(
            _fetcher(_WebAdapter(status: code))
                .fetchHtml(Uri.parse('https://a.vn/x')),
            throwsA(
              isA<ImportFetchException>().having(
                (e) => e.message,
                'm',
                contains('$code'),
              ),
            ),
          );
        }
        for (final type in [
          DioExceptionType.connectionTimeout,
          DioExceptionType.receiveTimeout,
        ]) {
          await expectLater(
            _fetcher(
              _WebAdapter(
                error: (o) => DioException(requestOptions: o, type: type),
              ),
            ).fetchHtml(Uri.parse('https://a.vn/x')),
            throwsA(
              isA<ImportFetchException>().having(
                (e) => e.message,
                'm',
                contains('15 giây'),
              ),
            ),
          );
        }
        await expectLater(
          _fetcher(
            _WebAdapter(
              error: (o) => DioException(
                requestOptions: o,
                type: DioExceptionType.connectionError,
              ),
            ),
          ).fetchHtml(Uri.parse('https://a.vn/x')),
          throwsA(
            isA<ImportFetchException>().having(
              (e) => e.message,
              'm',
              contains('mạng'),
            ),
          ),
        );
      },
    );

    test('charset ISO-8859-1 được giải mã, UTF-8 hỏng không làm sập', () async {
      final a = _WebAdapter(
        contentType: 'text/html; charset=iso-8859-1',
        chunks: [
          [0x63, 0xE9],
        ],
      );
      expect(await _fetcher(a).fetchHtml(Uri.parse('https://a.vn/x')), 'cé');
      final b = _WebAdapter(
        chunks: [
          [0x61, 0xFF, 0x62],
        ],
      );
      expect(
        await _fetcher(b).fetchHtml(Uri.parse('https://a.vn/x')),
        contains('a'),
      );
    });
  });

  group('RecipeImportService', () {
    late FakeAdapter gemini;
    late RecipeImportService service;
    late _FakeFetcher fetcher;

    Future<void> setUpService(String html, {List<FakeReply>? replies}) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      gemini = FakeAdapter(
        replies ?? [FakeReply.text(jsonEncode(recipeJson()..remove('id')))],
      );
      fetcher = _FakeFetcher(html);
      service = RecipeImportService(
        ai: RecipeAiService(
          client: fakeGeminiClient(gemini),
          keys: MemoryKeyStore('K'),
          settings: AiSettingsStore(prefs),
          clock: FakeClock(DateTime(2026, 12, 3)),
        ),
        fetcher: fetcher,
      );
    }

    String promptOf() {
      final parts =
          (((gemini.bodies.first as Map)['contents'] as List).first
                  as Map)['parts']
              as List;
      return (parts.first as Map)['text'] as String;
    }

    test('link bài viết: lọc chữ, ưu tiên JSON-LD, sourceUrl = link, nguồn user_custom', () async {
      await setUpService(
        '<script type="application/ld+json">{"@type":"Recipe","name":"Cá kho","recipeIngredient":["cá"]}</script>'
        '<nav>MENU_RAC</nav><h1>Cá kho tộ</h1><p>Kho 40 phút</p>',
      );
      final r = await service.fromLink(
        'https://blog.vn/ca-kho',
        profile: _profile,
      );
      expect(fetcher.urls.single.toString(), 'https://blog.vn/ca-kho');
      expect(r.source, RecipeSource.userCustom);
      expect(r.sourceUrl, 'https://blog.vn/ca-kho');
      final p = promptOf();
      expect(p, contains('DỮ LIỆU CÔNG THỨC (JSON-LD)'));
      expect(p, contains('"recipeIngredient":["cá"]'));
      expect(p, contains('Kho 40 phút'));
      expect(p, isNot(contains('MENU_RAC')));
    });

    test('link bài viết không có JSON-LD: chỉ gửi chữ đã lọc', () async {
      await setUpService('<h1>Gà rang</h1><script>var a=1</script>');
      await service.fromLink('https://blog.vn/ga', profile: _profile);
      expect(promptOf(), isNot(contains('JSON-LD')));
      expect(promptOf(), contains('Gà rang'));
    });

    test('nội dung gửi AI không vượt 20.000 ký tự', () {
      final content = RecipeImportService.buildArticleContent(
        '<script type="application/ld+json">{"@type":"Recipe","name":"A"}</script><p>${'b' * 30000}</p>',
      );
      expect(content.length, 20000);
    });

    test(
      'YouTube: không tải trang, gửi file_data, sourceUrl chuẩn hoá',
      () async {
        await setUpService('');
        final r = await service.fromLink(
          'https://youtu.be/abcdef123?si=x',
          profile: _profile,
        );
        expect(fetcher.urls, isEmpty);
        expect(r.sourceUrl, 'https://www.youtube.com/watch?v=abcdef123');
        final parts =
            (((gemini.bodies.single as Map)['contents'] as List).first
                    as Map)['parts']
                as List;
        expect(
          ((parts[1] as Map)['file_data'] as Map)['file_uri'],
          'https://www.youtube.com/watch?v=abcdef123',
        );
      },
    );

    test(
      'TikTok/Facebook/link lạ: báo dán văn bản, KHÔNG tải trang, KHÔNG gọi AI',
      () async {
        await setUpService('');
        for (final u in [
          'https://www.tiktok.com/@a/video/1',
          'https://facebook.com/x',
          'https://www.youtube.com/@kenh',
        ]) {
          await expectLater(
            service.fromLink(u, profile: _profile),
            throwsA(
              isA<AiException>().having(
                (e) => e.message,
                'm',
                RecipeImportService.unsupportedLinkMessage,
              ),
            ),
            reason: u,
          );
        }
        await expectLater(
          service.fromLink('khong phai link', profile: _profile),
          throwsA(
            isA<AiException>().having(
              (e) => e.message,
              'm',
              contains('Link chưa hợp lệ'),
            ),
          ),
        );
        expect(fetcher.urls, isEmpty);
        expect(gemini.requests, isEmpty);
      },
    );

    test('trang không có chữ: báo lỗi, không gọi AI', () async {
      await setUpService('<script>x</script><nav>menu</nav>');
      await expectLater(
        service.fromLink('https://blog.vn/trong', profile: _profile),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'm',
            contains('không có nội dung chữ'),
          ),
        ),
      );
      expect(gemini.requests, isEmpty);
    });

    test(
      'văn bản dán: rỗng / quá 20.000 ký tự bị từ chối; hợp lệ thì gửi',
      () async {
        await setUpService('');
        await expectLater(
          service.fromText('  ', profile: _profile),
          throwsA(isA<AiException>()),
        );
        await expectLater(
          service.fromText('a' * 20001, profile: _profile),
          throwsA(
            isA<AiException>().having(
              (e) => e.message,
              'm',
              contains('20.000'),
            ),
          ),
        );
        expect(gemini.requests, isEmpty);
        final r = await service.fromText('a' * 20000, profile: _profile);
        expect(r.sourceUrl, isNull);
        expect(gemini.requests, hasLength(1));
      },
    );

    test(
      'ảnh: danh sách rỗng bị từ chối; có ảnh thì gửi inline_data',
      () async {
        await setUpService('');
        await expectLater(
          service.fromImages(const [], profile: _profile),
          throwsA(isA<AiException>()),
        );
        await service.fromImages([
          Uint8List.fromList([1, 2]),
        ], profile: _profile);
        final parts =
            (((gemini.bodies.single as Map)['contents'] as List).first
                    as Map)['parts']
                as List;
        expect((parts[1] as Map).containsKey('inline_data'), isTrue);
      },
    );

    test('nội dung không phải công thức → thông điệp rõ ràng', () async {
      await setUpService(
        '<p>Tin thể thao</p>',
        replies: [FakeReply.text('{"notRecipe":true}')],
      );
      await expectLater(
        service.fromLink('https://tin.vn/a', profile: _profile),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'm',
            'Không tìm thấy công thức trong nội dung này.',
          ),
        ),
      );
    });
  });
}
