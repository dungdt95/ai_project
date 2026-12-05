import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

Future<Object?> call(GeminiClient c) => c.generateStructured<Object?>(
  apiKey: 'K',
  model: 'm',
  prompt: 'p',
  schema: const {'type': 'OBJECT'},
  parse: (j) => j,
);

void main() {
  GeminiClient client(FakeAdapter a, List<Duration> delays) => GeminiClient(
    (GeminiClient.createDio())..httpClientAdapter = a,
    delay: (d) async => delays.add(d),
  );

  test('503 tự thử lại đúng 1 lần sau ~3 giây rồi thành công', () async {
    final adapter = FakeAdapter([
      const FakeReply(503, '{}'),
      FakeReply.text('{"ok":true}'),
    ]);
    final delays = <Duration>[];
    expect(await call(client(adapter, delays)), {'ok': true});
    expect(adapter.requests, hasLength(2));
    expect(delays, [const Duration(seconds: 3)]);
  });

  test('503 liên tiếp: chỉ thử lại 1 lần rồi báo máy chủ bận', () async {
    final adapter = FakeAdapter([const FakeReply(503, '{}')]);
    final delays = <Duration>[];
    await expectLater(
      call(client(adapter, delays)),
      throwsA(
        isA<AiException>().having((e) => e.message, 'm', contains('bận')),
      ),
    );
    expect(adapter.requests, hasLength(2));
    expect(delays, hasLength(1));
  });

  test('429 không tự thử lại', () async {
    final adapter = FakeAdapter([
      const FakeReply(429, '{}'),
      FakeReply.text('{"ok":true}'),
    ]);
    final delays = <Duration>[];
    await expectLater(
      call(client(adapter, delays)),
      throwsA(
        isA<AiException>().having((e) => e.message, 'm', contains('429')),
      ),
    );
    expect(adapter.requests, hasLength(1));
    expect(delays, isEmpty);
  });

  test('500/401 không thử lại', () async {
    for (final status in [500, 401]) {
      final adapter = FakeAdapter([FakeReply(status, '{}')]);
      final c = client(adapter, []);
      await expectLater(call(c), throwsA(isA<AiException>()));
      expect(adapter.requests, hasLength(1), reason: '$status');
    }
  });

  test('retry 503 tách biệt với retry JSON hỏng (tối đa 4 request)', () async {
    final adapter = FakeAdapter([
      const FakeReply(503, '{}'),
      FakeReply.text('không phải json'),
      const FakeReply(503, '{}'),
      FakeReply.text('{"ok":true}'),
    ]);
    expect(await call(client(adapter, [])), {'ok': true});
    expect(adapter.requests, hasLength(4));
  });
}
