import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/services/ai/ai_assistant_service.dart';
import 'package:quanlynhatro/services/ai/ai_config_service.dart';
import 'package:quanlynhatro/services/ai/assistant_tools.dart';
import 'package:quanlynhatro/services/ai/gemini_client.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

http.Response resp(List<Map<String, dynamic>> parts) => http.Response.bytes(
    utf8.encode(jsonEncode({
      'candidates': [
        {
          'content': {'role': 'model', 'parts': parts}
        }
      ]
    })),
    200);

Map<String, dynamic> callPart(String name, Map<String, dynamic> args) => {
      'functionCall': {'name': name, 'args': args},
      'thoughtSignature': 'sig-$name',
    };

Map<String, dynamic> textPart(String t) => {'text': t};

GeminiClient clientWith(MockClient mc) => GeminiClient(
    client: mc, delay: (_) async {}, timeout: const Duration(seconds: 30));

const decls = [
  {
    'name': 'getUnpaidInvoices',
    'description': 'x',
    'parameters': {'type': 'OBJECT', 'properties': {}}
  }
];

Future<GeminiToolResult> run(GeminiClient c, GeminiToolExecutor ex,
    {int maxRounds = 5, List<String> models = const ['m1', 'm2']}) {
  return c.generateWithTools(
    apiKey: 'KEY-GIA',
    models: models,
    systemPrompt: 'SYS',
    contents: [
      {
        'role': 'user',
        'parts': [
          {'text': 'Ai chưa đóng tiền?'}
        ]
      }
    ],
    functionDeclarations: decls.map((e) => Map<String, dynamic>.from(e)).toList(),
    executor: ex,
    maxRounds: maxRounds,
  );
}

void main() {
  group('generateWithTools', () {
    test('model gọi hàm -> app trả kết quả -> model trả lời', () async {
      final bodies = <Map<String, dynamic>>[];
      final mc = MockClient((req) async {
        expect(req.headers['x-goog-api-key'], 'KEY-GIA');
        expect(req.url.toString().contains('KEY-GIA'), isFalse);
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        bodies.add(body);
        if (bodies.length == 1) {
          return resp([
            callPart('getUnpaidInvoices', {'month': 12, 'year': 2026})
          ]);
        }
        return resp([textPart('Phòng 201 còn nợ 3.000.000đ.')]);
      });
      final executed = <String>[];
      final r = await run(clientWith(mc), (name, args) async {
        executed.add('$name:${args['month']}');
        return {'unpaidCount': 1};
      });

      expect(r.text, 'Phòng 201 còn nợ 3.000.000đ.');
      expect(r.model, 'm1');
      expect(executed, ['getUnpaidInvoices:12']);
      expect(r.calls.single.name, 'getUnpaidInvoices');
      expect(r.calls.single.args['year'], 2026);

      // Lượt 1: có system_instruction + tools khai báo hàm.
      expect(bodies[0]['system_instruction']['parts'][0]['text'], 'SYS');
      expect(bodies[0]['tools'][0]['functionDeclarations'][0]['name'],
          'getUnpaidInvoices');
      expect(bodies[0].containsKey('toolConfig'), isFalse);
      // Lượt 2: có lượt gọi hàm của model (giữ thoughtSignature) + kết quả hàm.
      final contents = bodies[1]['contents'] as List;
      expect(contents.length, 3);
      expect(contents[1]['role'], 'model');
      expect(contents[1]['parts'][0]['thoughtSignature'], 'sig-getUnpaidInvoices');
      expect(contents[2]['role'], 'user');
      final fr = contents[2]['parts'][0]['functionResponse'];
      expect(fr['name'], 'getUnpaidInvoices');
      expect(fr['response'], {'unpaidCount': 1});
      // hội thoại trả về gồm cả câu trả lời cuối
      expect(r.contents.length, 4);
      expect(r.contents.last['role'], 'model');
    });

    test('nhiều hàm trong một lượt + gọi nhiều vòng', () async {
      var n = 0;
      final mc = MockClient((req) async {
        n++;
        if (n == 1) {
          return resp([
            callPart('a', {}),
            callPart('b', {'x': 1})
          ]);
        }
        if (n == 2) return resp([callPart('c', {})]);
        return resp([textPart('xong')]);
      });
      final names = <String>[];
      final r = await run(clientWith(mc), (name, args) async {
        names.add(name);
        return {'ok': true};
      });
      expect(names, ['a', 'b', 'c']);
      expect(r.calls.length, 3);
      expect(r.text, 'xong');
    });

    test('giới hạn 5 lượt: lượt thứ 6 cấm gọi hàm (mode NONE) để AI trả lời',
        () async {
      var n = 0;
      final modes = <String?>[];
      final mc = MockClient((req) async {
        n++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        modes.add(body['toolConfig']?['functionCallingConfig']?['mode']);
        if (n <= 5) return resp([callPart('loop', {})]);
        return resp([textPart('Tóm tắt cuối')]);
      });
      var executedCount = 0;
      final r = await run(clientWith(mc), (name, args) async {
        executedCount++;
        return {};
      });
      expect(n, 6);
      expect(executedCount, 5);
      expect(modes.take(5).every((m) => m == null), isTrue);
      expect(modes[5], 'NONE');
      expect(r.text, 'Tóm tắt cuối');
    });

    test('AI cứ gọi hàm dù đã cấm -> lỗi tạm thời tiếng Việt, không lặp vô hạn',
        () async {
      var n = 0;
      final mc = MockClient((req) async {
        n++;
        return resp([callPart('loop', {})]);
      });
      Object? err;
      try {
        await run(clientWith(mc), (name, args) async => {}, models: ['m1']);
      } catch (e) {
        err = e;
      }
      expect(err, isA<GeminiException>());
      expect((err as GeminiException).kind, GeminiErrorKind.temporary);
      expect(err.message, isNot(contains('Ảnh'))); // thông báo không nhắc ảnh
      expect(n, lessThan(20));
    });

    test('hàm không tồn tại: executor trả error, model vẫn trả lời được',
        () async {
      var n = 0;
      Map<String, dynamic>? sentBack;
      final mc = MockClient((req) async {
        n++;
        if (n == 1) return resp([callPart('hamKhongCo', {})]);
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        sentBack = body['contents'][2]['parts'][0]['functionResponse']['response']
            as Map<String, dynamic>;
        return resp([textPart('Mình không tra cứu được việc đó.')]);
      });
      final r = await run(clientWith(mc), (name, args) async {
        return {'error': 'Không có hàm "$name".'};
      });
      expect(sentBack!['error'], contains('hamKhongCo'));
      expect(r.text, contains('không tra cứu'));
    });

    test('executor ném lỗi -> gửi error cho model, không sập', () async {
      var n = 0;
      final mc = MockClient((req) async {
        n++;
        if (n == 1) return resp([callPart('boom', {})]);
        return resp([textPart('ok')]);
      });
      final r = await run(clientWith(mc), (name, args) async {
        throw StateError('hỏng');
      });
      expect(r.text, 'ok');
    });

    test('chuỗi model dự phòng: 503 ở m1 -> m2 trả lời; lượt sau ưu tiên m2',
        () async {
      final seen = <String>[];
      var n = 0;
      final mc = MockClient((req) async {
        final model = RegExp(r'models/([^:]+):generateContent')
            .firstMatch(req.url.path)!
            .group(1)!;
        seen.add(model);
        if (model == 'm1') return http.Response('overload', 503);
        n++;
        if (n == 1) return resp([callPart('a', {})]);
        return resp([textPart('xong')]);
      });
      final r = await run(clientWith(mc), (name, args) async => {});
      expect(r.model, 'm2');
      // m1 thử 2 lần ở lượt 1; lượt 2 đi thẳng m2
      expect(seen, ['m1', 'm1', 'm2', 'm2']);
    });

    test('key sai (403) dừng ngay', () async {
      final mc = MockClient((req) async => http.Response('no', 403));
      expect(
          () => run(clientWith(mc), (n, a) async => {}),
          throwsA(isA<GeminiException>()
              .having((e) => e.kind, 'kind', GeminiErrorKind.invalidKey)));
    });

    test('phản hồi rác -> sang model kế rồi báo lỗi', () async {
      final mc = MockClient(
          (req) async => http.Response('{"candidates":[]}', 200));
      expect(
          () => run(clientWith(mc), (n, a) async => {}),
          throwsA(isA<GeminiException>()
              .having((e) => e.kind, 'kind', GeminiErrorKind.temporary)));
    });

    test('bỏ qua phần suy luận (thought) khi ghép câu trả lời', () async {
      final mc = MockClient((req) async => resp([
            {'text': 'đang nghĩ...', 'thought': true},
            textPart('Trả lời thật.')
          ]));
      final r = await run(clientWith(mc), (n, a) async => {});
      expect(r.text, 'Trả lời thật.');
    });
  });

  group('AiAssistantService (DB + MockClient)', () {
    late Database db;
    late AppState app;

    setUpAll(initFfi);

    setUp(() async {
      db = await DatabaseHelper.openWithFactory(
          databaseFactory, inMemoryDatabasePath);
      DatabaseHelper.instance.setDatabaseForTest(db);
      await db.insert('locations', {'name': 'Nhà A'});
      app = AppState();
      await app.loadAll();
      await app.roomRepo
          .insert(Room(locationId: 1, roomNumber: '201', baseRent: 3000000));
    });

    tearDown(() async {
      DatabaseHelper.instance.setDatabaseForTest(null);
      await db.close();
    });

    test('hỏi -> gọi hàm thật trên DB -> trả lời; lịch sử nối sang câu sau',
        () async {
      final config = _FakeConfig(app.settingsRepo);
      var n = 0;
      final mc = MockClient((req) async {
        n++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (n == 1) {
          expect(body['system_instruction']['parts'][0]['text'],
              kAssistantSystemPrompt);
          expect((body['tools'][0]['functionDeclarations'] as List).length, 5);
          return resp([callPart('getExpiringContracts', {'days': 30})]);
        }
        if (n == 2) {
          final fr = body['contents'][2]['parts'][0]['functionResponse'];
          expect(fr['name'], 'getExpiringContracts');
          expect(fr['response']['count'], 0); // DB không có hợp đồng sắp hết
          return resp([textPart('Không có hợp đồng nào sắp hết hạn.')]);
        }
        // Câu hỏi thứ 2: lịch sử câu 1 được gửi kèm (4 phần tử + câu mới)
        expect((body['contents'] as List).length, 5);
        return resp([textPart('Vẫn không có.')]);
      });
      final service = AiAssistantService(
        client: clientWith(mc),
        tools: AssistantTools(app),
        config: config,
      );
      final a = await service.ask('Hợp đồng nào sắp hết hạn?');
      expect(a.text, 'Không có hợp đồng nào sắp hết hạn.');
      expect(a.calls.map((c) => c.name), ['getExpiringContracts']);
      expect(service.historyLength, 4);
      final b = await service.ask('Còn nữa không?');
      expect(b.text, 'Vẫn không có.');
      service.clear();
      expect(service.historyLength, 0);
    });

    test('chưa có API key -> notConfigured, không gọi mạng', () async {
      var called = false;
      final mc = MockClient((req) async {
        called = true;
        return http.Response('', 500);
      });
      final service = AiAssistantService(
        client: clientWith(mc),
        tools: AssistantTools(app),
        config: _FakeConfig(app.settingsRepo, key: null),
      );
      expect(
          () => service.ask('x'),
          throwsA(isA<GeminiException>().having(
              (e) => e.kind, 'kind', GeminiErrorKind.notConfigured)));
      expect(called, isFalse);
    });

    test('lỗi mạng -> lịch sử không bị thêm câu hỏi dở', () async {
      final mc = MockClient((req) async => http.Response('x', 503));
      final service = AiAssistantService(
        client: clientWith(mc),
        tools: AssistantTools(app),
        config: _FakeConfig(app.settingsRepo),
      );
      await expectLater(service.ask('x'), throwsA(isA<GeminiException>()));
      expect(service.historyLength, 0);
    });
  });
}

class _FakeConfig extends AiConfigService {
  final String? key;
  _FakeConfig(super.settings, {this.key = 'KEY-GIA'})
      : super(secure: const FlutterSecureStorage());

  @override
  Future<String?> getApiKey() async => key;

  @override
  Future<List<String>> getModels() async => ['m1'];
}
