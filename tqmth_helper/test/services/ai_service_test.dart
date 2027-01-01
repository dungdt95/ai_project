import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tqmth_helper/data/database/app_database.dart';
import 'package:tqmth_helper/data/repositories/settings_repository.dart';
import 'package:tqmth_helper/services/ai/ai_client.dart';
import 'package:tqmth_helper/services/ai/ai_config_service.dart';
import 'package:tqmth_helper/services/ai/ai_game_assistant.dart';
import 'package:tqmth_helper/services/ai/gemini_client.dart';

class _FakeSecretStore implements SecretStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('GeminiClient', () {
    test('sends API key in header (not URL) and parses fenced JSON on 200',
        () async {
      late http.Request captured;
      final fakeHttp = MockClient((req) async {
        captured = req;
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '```json\n{"ok": true, "name": "Lưu Bị"}\n```'},
                ],
              },
            },
          ],
        };
        return http.Response(
          jsonEncode(payload),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final client = GeminiClient(
        apiKey: 'fake-test-key-123',
        httpClient: fakeHttp,
      );
      final res = await client.generateJson('test', {'type': 'OBJECT'});

      expect(res['ok'], isTrue);
      expect(res['name'], 'Lưu Bị');
      expect(captured.headers['x-goog-api-key'], 'fake-test-key-123');
      expect(captured.url.toString(), isNot(contains('fake-test-key-123')));
    });

    test(
        'maps 401/403 to invalidKey, 429 to quota, malformed JSON to badResponse',
        () async {
      final client401 = GeminiClient(
        apiKey: 'bad',
        httpClient: MockClient((_) async => http.Response('Unauthorized', 401)),
      );
      await expectLater(
        client401.generateJson('p', {}),
        throwsA(isA<AiException>()
            .having((e) => e.code, 'code', AiErrorCode.invalidKey)),
      );

      final client429 = GeminiClient(
        apiKey: 'ok',
        httpClient: MockClient((_) async => http.Response('Rate limit', 429)),
      );
      await expectLater(
        client429.generateJson('p', {}),
        throwsA(isA<AiException>()
            .having((e) => e.code, 'code', AiErrorCode.quota)),
      );

      final clientBadJson = GeminiClient(
        apiKey: 'ok',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'not-valid-json'},
                    ],
                  },
                },
              ],
            }),
            200,
          ),
        ),
      );
      await expectLater(
        clientBadJson.generateJson('p', {}),
        throwsA(isA<AiException>()
            .having((e) => e.code, 'code', AiErrorCode.badResponse)),
      );
    });

    test('handles timeout cleanly', () async {
      final slowClient = GeminiClient(
        apiKey: 'ok',
        timeout: const Duration(milliseconds: 20),
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          return http.Response('{}', 200);
        }),
      );
      await expectLater(
        slowClient.generateJson('p', {}),
        throwsA(isA<AiException>()
            .having((e) => e.code, 'code', AiErrorCode.timeout)),
      );
    });
  });

  group('AiGameAssistant & AiConfigService', () {
    test('scans battle report screenshot JSON safely', () async {
      final fakeHttp = MockClient((_) async {
        final jsonText = jsonEncode({
          'myTeam': 'Đào Viên',
          'enemyTeam': 'Tào-Viên-Mã Siêu',
          'enemyPlayer': 'KenTien',
          'result': 'win',
          'myTroopsLeft': 22400,
          'enemyTroopsLeft': 0,
          'merit': 3120,
          'lesson': 'Lưu Bị Mặc Giáp trụ vững 8 hiệp.',
        });
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': jsonText},
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final assistant = AiGameAssistant(
        GeminiClient(apiKey: 'fake', httpClient: fakeHttp),
      );
      final result = await assistant.scanScreenshot(
        Uint8List.fromList([1, 2, 3]),
        ScanImageType.battleReport,
      );
      expect(result.battleReport, isNotNull);
      expect(result.battleReport!.enemyPlayer, 'KenTien');
      expect(result.battleReport!.merit, 3120);
    });

    test('AiConfigService blocks client creation when disabled or missing key',
        () async {
      final db = AppDatabase.forTesting();
      final cfg = AiConfigService(
        settings: SettingsRepository(appDb: db),
        secrets: _FakeSecretStore(),
      );
      expect(await cfg.isReady(), isFalse);
      await expectLater(
        cfg.createClient(),
        throwsA(isA<AiException>()
            .having((e) => e.code, 'code', AiErrorCode.disabled)),
      );

      await cfg.setEnabled(true);
      await cfg.setApiKey('test-secret');
      expect(await cfg.isReady(), isTrue);
      expect(await cfg.createClient(), isA<GeminiClient>());
      await db.close();
    });
  });
}
