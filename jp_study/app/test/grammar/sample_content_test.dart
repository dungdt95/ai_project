import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/srs/review_card_plan.dart';

import '../support/legacy_pack.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  test('gói mẫu v1.1.0: cả 10 mẫu đủ 4 loại trường, mỗi kiểu drill ≥ 1, mọi ví dụ có highlight', () async {
    final r = validatePack(DirectoryPackFileSystem(sampleSourceDir.path));
    expect(r.errors, isEmpty, reason: r.errors.join('\n'));
    final grammars = r.content!.grammars;
    expect(grammars, hasLength(10));
    for (final g in grammars) {
      final x = g.extras!;
      expect(x.dialogue.length, inInclusiveRange(2, 3), reason: g.uid);
      expect(x.dialogue.every((d) => d.highlight != null && d.audioRef != null), isTrue, reason: g.uid);
      expect(x.morphSteps, isNotEmpty, reason: g.uid);
      expect(x.commonMistakes, isNotEmpty, reason: g.uid);
      expect(x.miniDrills.map((d) => d.type).toSet(), {'build', 'cloze', 'spot_error'}, reason: g.uid);
      expect(g.examples.every((e) => e.highlight != null), isTrue, reason: g.uid);
    }
    expect(r.content!.manifest.version, '1.1.0');
  });

  test('highlight của ví dụ được ưu tiên hơn heuristic khi che cloze ngữ pháp; gói cũ dùng heuristic', () async {
    await env.importer.install(await env.buildSample());
    final withHl = (await ContentRepository(env.content).grammar('n5s_g_0004'))!;
    expect(findGrammarCloze(withHl)!.cloze.answerText, 'を');

    final env2 = TestEnv.create();
    addTearDown(env2.dispose);
    await env2.importer.install(await env2.buildSample(mutate: stripGrammarExtras));
    final legacy = (await ContentRepository(env2.content).grammar('n5s_g_0004'))!;
    expect(findGrammarCloze(legacy)!.cloze.answerText, 'ます', reason: 'heuristic M7 như cũ (mảnh dài nhất)');
  });
}
