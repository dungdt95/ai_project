import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/content_db/content_database.dart';
import 'package:jpstudy/data/packs/pack_importer.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:path/path.dart' as p;

import '../support/content_v1_fixture.dart';
import '../support/legacy_pack.dart';
import '../support/pack_fixtures.dart';

Future<int> _userVersion(ContentDatabase db) async =>
    (await db.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version');

Future<List<String>> _columns(ContentDatabase db, String table) async => [
  for (final r in await db.customSelect('PRAGMA table_info($table)').get()) r.read<String>('name'),
];

Future<List<Map<String, Object?>>> _dump(ContentDatabase db, String table) async => [
  for (final r in await db.customSelect('SELECT * FROM $table ORDER BY 1').get()) Map<String, Object?>.of(r.data),
];

void main() {
  late TestEnv env;
  late Directory tmp;

  setUp(() {
    env = TestEnv.create();
    tmp = Directory.systemTemp.createTempSync('jpstudy_cmig_');
  });
  tearDown(() async {
    await env.dispose();
    tmp.deleteSync(recursive: true);
  });

  group('content.db v1 -> v2 (M10.3)', () {
    test('DB v1 dựng thật: user_version = 1, grammars không có extras_json, có dữ liệu', () async {
      final f = await createContentV1File(File(p.join(tmp.path, 'c1.db')));
      final db = ContentDatabaseV1(NativeDatabase(f));
      addTearDown(db.close);
      expect(await _userVersion(db), 1);
      expect(await _columns(db, 'grammars'), isNot(contains('extras_json')));
      expect(await _dump(db, 'grammars'), hasLength(2));
    });

    test('mở bằng app v2: dữ liệu cũ nguyên vẹn, thêm cột extras_json = NULL', () async {
      final f = await createContentV1File(File(p.join(tmp.path, 'c1.db')));
      final old = ContentDatabaseV1(NativeDatabase(f));
      final before = {
        for (final t in ['packs', 'lessons', 'grammars']) t: await _dump(old, t),
      };
      await old.close();

      final db = ContentDatabase(NativeDatabase(f));
      addTearDown(db.close);
      await db.allPacks(); // kích hoạt mở + migration
      expect(await _userVersion(db), 2);
      expect(await _columns(db, 'grammars'), contains('extras_json'));
      for (final t in ['packs', 'lessons']) {
        expect(await _dump(db, t), before[t], reason: 'bảng $t không đổi');
      }
      final after = await _dump(db, 'grammars');
      expect(after, hasLength(2));
      for (var i = 0; i < after.length; i++) {
        expect(after[i]['extras_json'], isNull);
        final old = Map<String, Object?>.of(before['grammars']![i]);
        expect(after[i]..remove('extras_json'), old, reason: 'các cột cũ nguyên vẹn');
      }
    });

    test('sau migration repository đọc mẫu cũ với extras = null, ví dụ vẫn đủ', () async {
      final f = await createContentV1File(File(p.join(tmp.path, 'c1.db')));
      final db = ContentDatabase(NativeDatabase(f));
      addTearDown(db.close);
      final g = (await ContentRepository(db).grammar('n5s_g_0001'))!;
      expect(g.extras, isNull);
      expect(g.examples.single.vi, 'Tôi là sinh viên.');
      expect(g.row.pattern, '～は～です');
    });

    test('cài gói v1.1.0 (có extras) lên DB đã migrate: extras ghi đúng, srs_cards giữ nguyên', () async {
      final f = await createContentV1File(File(p.join(tmp.path, 'c1.db')));
      final db = ContentDatabase(NativeDatabase(f));
      addTearDown(db.close);
      // Thẻ ôn của người dùng (progress.db) tồn tại trước khi cập nhật gói.
      final srs = SrsRepository(progress: env.progress, clock: env.clock);
      await srs.addCard('n5s_g_0001', 'grammar');
      final cardBefore = await env.progress.getSrsCard('n5s_g_0001');

      final importer = PackImporter(storage: env.storage, content: db, clock: env.clock);
      final res = await importer.install(await env.buildSample());
      expect(res.isUpdate, isTrue);

      final g = (await ContentRepository(db).grammar('n5s_g_0009'))!;
      final x = g.extras!;
      expect(x.dialogue, hasLength(2));
      expect(x.morphSteps, isNotEmpty);
      expect(x.commonMistakes, isNotEmpty);
      expect(x.miniDrills.map((d) => d.type).toSet(), {'build', 'cloze', 'spot_error'});
      expect(g.examples.first.highlight, '撮ってもいいですか');
      expect(await env.progress.getSrsCard('n5s_g_0001'), cardBefore, reason: 'cập nhật gói không đụng srs_cards');
    });
  });

  group('importer / repository với extras (M10.3)', () {
    test('gói có extras: cả 10 mẫu có extras_json hợp lệ, giống nội dung nguồn', () async {
      await env.importer.install(await env.buildSample());
      final rows = await env.content.customSelect('SELECT uid, extras_json FROM grammars ORDER BY uid').get();
      expect(rows, hasLength(10));
      for (final r in rows) {
        expect(r.read<String?>('extras_json'), isNotNull, reason: r.read<String>('uid'));
      }
      final repo = ContentRepository(env.content);
      final src = validatePack(DirectoryPackFileSystem(sampleSourceDir.path)).content!;
      for (final g in src.grammars) {
        final got = (await repo.grammar(g.uid))!.extras!;
        expect(got.toJson(), g.extras!.toJson(), reason: g.uid);
      }
    });

    test('gói cũ (không có trường mới): extras_json NULL, extras = null, ví dụ không có highlight', () async {
      await env.importer.install(await env.buildSample(mutate: stripGrammarExtras));
      final rows = await env.content.customSelect('SELECT extras_json FROM grammars').get();
      expect(rows.every((r) => r.read<String?>('extras_json') == null), isTrue);
      final g = (await ContentRepository(env.content).grammar('n5s_g_0001'))!;
      expect(g.extras, isNull);
      expect(g.examples.every((e) => e.highlight == null), isTrue);
    });

    test('extras_json hỏng trong DB → extras = null (không crash, lùi về 3 tab)', () async {
      await env.importer.install(await env.buildSample());
      await env.content.customStatement(
        "UPDATE grammars SET extras_json = '{khong phai json' WHERE uid = 'n5s_g_0001'",
      );
      await env.content.customStatement(
        "UPDATE grammars SET extras_json = '{\"mini_drills\":[{\"type\":\"lạ\"}]}' WHERE uid = 'n5s_g_0002'",
      );
      final repo = ContentRepository(env.content);
      expect((await repo.grammar('n5s_g_0001'))!.extras, isNull);
      expect((await repo.grammar('n5s_g_0002'))!.extras, isNull);
      expect((await repo.grammar('n5s_g_0003'))!.extras, isNotNull);
    });

    test('cập nhật gói cũ → gói có extras: srs_cards giữ nguyên, extras xuất hiện', () async {
      await env.importer.install(await env.buildSample(version: '1.0.0', mutate: stripGrammarExtras));
      await SrsRepository(progress: env.progress, clock: env.clock).addCard('n5s_g_0003', 'grammar');
      final before = await env.progress.getSrsCard('n5s_g_0003');
      expect((await ContentRepository(env.content).grammar('n5s_g_0003'))!.extras, isNull);

      final res = await env.importer.install(await env.buildSample(version: '1.1.0'));
      expect(res.isUpdate, isTrue);
      expect((await ContentRepository(env.content).grammar('n5s_g_0003'))!.extras, isNotNull);
      expect(await env.progress.getSrsCard('n5s_g_0003'), before);
    });
  });
}
