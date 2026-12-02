import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/packs/pack_importer.dart';
import 'package:jpstudy/data/packs/pack_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:path/path.dart' as p;

import 'support/pack_fixtures.dart';

Future<int> countRows(TestEnv env, String table, {String? packId}) async {
  final rows = await env.content
      .customSelect(
        'SELECT COUNT(*) AS c FROM $table${packId == null ? '' : ' WHERE pack_id = ?'}',
        variables: [if (packId != null) Variable<String>(packId)],
      )
      .get();
  return rows.single.read<int>('c');
}

void main() {
  late TestEnv env;
  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  group('cài gói mẫu', () {
    test('cài từ file: đủ dữ liệu, media, dòng packs; không còn staging/old', () async {
      final jpack = await env.buildSample();
      final stages = <InstallStage>[];
      final res = await env.importer.install(jpack, onProgress: (p) => stages.add(p.stage));

      expect(res.packId, 'n5_sample');
      expect(res.version, '1.1.0');
      expect(res.isUpdate, isFalse);
      expect(stages, [
        InstallStage.checkingFile,
        InstallStage.readingManifest,
        InstallStage.extracting,
        InstallStage.validating,
        InstallStage.writingDb,
        InstallStage.swapping,
        InstallStage.done,
      ]);

      final row = (await env.content.getPack('n5_sample'))!;
      expect(row.name, contains('N5'));
      expect(row.packType, 'course_pack');
      expect(row.jlptLevel, 'N5');
      expect(row.isEnabled, isTrue);
      expect(row.source, 'local');
      expect(row.md5, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(row.sizeBytes, greaterThan(1000));
      expect(row.installedAt, env.clock.value.millisecondsSinceEpoch);

      final manifest = jsonDecode(File(p.join(env.storage.packDir('n5_sample').path, 'manifest.json')).readAsStringSync())
          as Map<String, Object?>;
      final counts = manifest['counts'] as Map<String, Object?>;
      expect(await countRows(env, 'lessons'), counts['lessons']);
      expect(await countRows(env, 'vocabs'), counts['vocabs']);
      expect(await countRows(env, 'kanjis'), counts['kanjis']);
      expect(await countRows(env, 'grammars'), counts['grammars']);
      expect(await countRows(env, 'exams'), counts['exams']);
      expect(await countRows(env, 'questions'), counts['questions']);
      expect(await countRows(env, 'passages'), greaterThan(0));

      // Audio của từ nằm đúng chỗ.
      final v = await (env.content.select(env.content.vocabs)..limit(1)).getSingle();
      expect(env.storage.mediaFile('n5_sample', v.audioPath!).existsSync(), isTrue);
      expect(env.packsRootEntries(), ['n5_sample']);
    });

    test('deleteSourceFile xoá file tạm sau khi cài', () async {
      final jpack = await env.buildSample();
      final tmpCopy = jpack.copySync(p.join(env.storage.cacheDir.path, 'dl.jpack'));
      await env.importer.install(tmpCopy, deleteSourceFile: true);
      expect(tmpCopy.existsSync(), isFalse);
      expect(jpack.existsSync(), isTrue);
    });
  });

  group('cập nhật gói', () {
    test('v1.0.1 (sửa nghĩa 2 từ, bớt 1 từ): nội dung mới, từ bị bớt mất, srs_cards nguyên vẹn', () async {
      final v100 = await env.buildSample(version: '1.0.0');
      await env.importer.install(v100);
      await env.content.setPackEnabled('n5_sample', false); // trạng thái bật/tắt phải được giữ

      // Người dùng đã ôn: thẻ cho từ sẽ sửa nghĩa, từ sẽ bị bớt, và một từ không đổi.
      final now = env.clock.value.millisecondsSinceEpoch;
      for (final uid in ['n5s_v_0001', 'n5s_v_0002', 'n5s_v_0003']) {
        await env.progress.addSrsCardIfAbsent(
          SrsCardsCompanion.insert(itemUid: uid, itemType: 'vocab', dueAt: now, createdAt: now),
        );
      }
      await env.progress.setSetting('show_furigana', '1');
      final oldMeaning1 = (await (env.content.select(env.content.vocabs)..where((t) => t.uid.equals('n5s_v_0001'))).getSingle()).meaningVi;
      final vocabsBefore = await countRows(env, 'vocabs');

      final v101 = await env.buildSample(
        version: '1.0.1',
        mutate: (src) => editJson(src, 'data/vocab.json', (json) {
          final list = (json as List).cast<Map<String, Object?>>();
          list.firstWhere((e) => e['uid'] == 'n5s_v_0001')['meaning_vi'] = 'tôi (sửa 1)';
          list.firstWhere((e) => e['uid'] == 'n5s_v_0002')['meaning_vi'] = 'học sinh (sửa 2)';
          list.removeWhere((e) => e['uid'] == 'n5s_v_0003');
          return list;
        }),
      );
      env.clock.value = DateTime.utc(2026, 11, 27);
      final res = await env.importer.install(v101);

      expect(res.isUpdate, isTrue);
      expect(res.previousVersion, '1.0.0');
      final row = (await env.content.getPack('n5_sample'))!;
      expect(row.version, '1.0.1');
      expect(row.isEnabled, isFalse, reason: 'giữ trạng thái bật/tắt khi cập nhật');
      expect(row.installedAt, DateTime.utc(2026, 11, 27).millisecondsSinceEpoch);

      Future<String?> meaning(String uid) async => (await (env.content.select(env.content.vocabs)..where((t) => t.uid.equals(uid))).getSingleOrNull())?.meaningVi;
      expect(oldMeaning1, isNot('tôi (sửa 1)'));
      expect(await meaning('n5s_v_0001'), 'tôi (sửa 1)');
      expect(await meaning('n5s_v_0002'), 'học sinh (sửa 2)');
      expect(await meaning('n5s_v_0003'), isNull, reason: 'từ bị bớt phải biến mất');
      expect(await countRows(env, 'vocabs'), vocabsBefore - 1);
      expect(await countRows(env, 'vocabs', packId: 'n5_sample'), vocabsBefore - 1);

      // Tiến độ nguyên vẹn, kể cả thẻ của từ đã bị bớt (item mồ côi bị ẩn, không xoá).
      expect(await env.progress.countSrsCards(), 3);
      expect((await env.progress.getSrsCard('n5s_v_0003')), isNotNull);
      expect((await env.progress.getSrsCard('n5s_v_0001'))!.dueAt, now);
      expect(await env.progress.getSetting('show_furigana'), '1');

      // Thư mục: chỉ còn bản mới, không rác.
      expect(env.packsRootEntries(), ['n5_sample']);
      expect(env.storage.mediaFile('n5_sample', 'media/audio/n5s_v_0003.mp3').existsSync(), isFalse,
          reason: 'audio của từ bị bớt không còn trong gói mới');
    });
  });

  group('gói hỏng → từ chối, rollback, không rác', () {
    Future<void> expectRejected(File jpack, {String? contains}) async {
      await expectLater(
        env.importer.install(jpack),
        throwsA(isA<PackImportException>().having((e) => e.toString(), 'message', contains == null ? anything : stringContainsInOrder([contains]))),
      );
      expect(await env.content.allPacks(), isEmpty);
      for (final t in ['lessons', 'vocabs', 'kanjis', 'grammars', 'exams', 'passages', 'questions']) {
        expect(await countRows(env, t), 0, reason: t);
      }
      expect(env.packsRootEntries(), isEmpty, reason: 'không còn staging/old/thư mục gói');
    }

    test('JSON lỗi', () async {
      final entries = readZip(await env.buildSample());
      entries['data/vocab.json'] = utf8.encode('[ {"uid": ');
      await expectRejected(env.writeZip('badjson.jpack', entries), contains: 'data/vocab.json');
    });

    test('thiếu media', () async {
      final src = await env.buildSample();
      final entries = readZip(src)..remove('media/audio/n5s_v_0001.mp3');
      await expectRejected(env.writeZip('nomedia.jpack', entries), contains: 'n5s_v_0001.mp3');
    });

    test('zip-slip', () async {
      final src = await env.buildSample();
      final entries = readZip(src)..['../evil.txt'] = utf8.encode('x');
      await expectRejected(env.writeZip('slip.jpack', entries), contains: 'zip-slip');
      expect(File(p.join(env.tmp.path, 'evil.txt')).existsSync(), isFalse);
      expect(File(p.join(env.storage.packsRoot.path, 'evil.txt')).existsSync(), isFalse);
    });

    test('pack_id trong manifest cố thoát thư mục', () async {
      final src = await env.buildSample();
      final entries = readZip(src);
      final m = jsonDecode(utf8.decode(entries['manifest.json']!)) as Map<String, Object?>;
      m['pack_id'] = '../escape';
      entries['manifest.json'] = utf8.encode(jsonEncode(m));
      await expectRejected(env.writeZip('escape.jpack', entries), contains: 'pack_id');
    });

    test('pack_id chứa "__" bị từ chối, không làm mất gói đang cài', () async {
      final src = await env.buildSample();
      await env.importer.install(src);
      final entries = readZip(src);
      final m = jsonDecode(utf8.decode(entries['manifest.json']!)) as Map<String, Object?>;
      m['pack_id'] = 'n5_sample__old';
      entries['manifest.json'] = utf8.encode(jsonEncode(m));
      await expectLater(
        env.importer.install(env.writeZip('dunder.jpack', entries)),
        throwsA(isA<PackImportException>().having((e) => e.message, 'message', contains('pack_id'))),
      );
      expect((await env.content.allPacks()).map((x) => x.packId), ['n5_sample']);
      expect(Directory(p.join(env.storage.packsRoot.path, 'n5_sample')).existsSync(), isTrue);
      expect(env.packsRootEntries(), ['n5_sample']);
    });

    test('không phải file zip', () async {
      final junk = File(p.join(env.tmp.path, 'junk.jpack'))..writeAsBytesSync(List.generate(400, (i) => i % 251));
      await expectRejected(junk);
    });

    test('MD5 không khớp (Drive) → từ chối và xoá file tạm', () async {
      final src = await env.buildSample();
      final tmp = src.copySync(p.join(env.storage.cacheDir.path, 'dl.jpack'));
      await expectLater(
        env.importer.install(tmp, expectedMd5: '0' * 32, deleteSourceFile: true),
        throwsA(isA<PackImportException>().having((e) => e.message, 'message', contains('MD5'))),
      );
      expect(tmp.existsSync(), isFalse);
      expect(await env.content.allPacks(), isEmpty);
      expect(env.packsRootEntries(), isEmpty);
    });

    test('MD5 khớp thì cài được và lưu driveFileId', () async {
      final src = await env.buildSample();
      final md5 = (await env.importer.install(src, source: 'drive', driveFileId: 'F1')).packId;
      final row = (await env.content.getPack(md5))!;
      final again = await env.importer.install(src, source: 'drive', driveFileId: 'F1', expectedMd5: row.md5);
      expect(again.isUpdate, isTrue);
      expect((await env.content.getPack('n5_sample'))!.driveFileId, 'F1');
    });

    test('uid thuộc gói khác → từ chối, gói đang cài nguyên vẹn', () async {
      await env.importer.install(await env.buildSample());
      final vocabsBefore = await countRows(env, 'vocabs');
      final clone = await env.buildSample(packId: 'other_pack');
      await expectLater(
        env.importer.install(clone),
        throwsA(isA<PackImportException>().having((e) => e.toString(), 'message', allOf(contains('thuộc gói khác'), contains('n5_sample')))),
      );
      expect(await env.content.getPack('other_pack'), isNull);
      expect(await countRows(env, 'vocabs'), vocabsBefore);
      expect(await countRows(env, 'vocabs', packId: 'n5_sample'), vocabsBefore);
      expect(env.packsRootEntries(), ['n5_sample'], reason: 'staging của other_pack đã bị xoá');
    });

    test('lỗi giữa chừng khi ghi DB (cài mới) → rollback toàn bộ', () async {
      final jpack = await env.buildSample();
      await expectLater(
        env.importer.install(jpack, onProgress: (p) {
          if (p.stage == InstallStage.writingDb) throw StateError('mô phỏng lỗi ghi');
        }),
        throwsA(isA<PackImportException>()),
      );
      expect(await env.content.allPacks(), isEmpty);
      expect(await countRows(env, 'vocabs'), 0);
      expect(await countRows(env, 'questions'), 0);
      expect(env.packsRootEntries(), isEmpty);
    });

    test('lỗi giữa chừng khi cập nhật → bản cũ nguyên vẹn (DB + media)', () async {
      await env.importer.install(await env.buildSample(version: '1.0.0'));
      final v101 = await env.buildSample(
        version: '1.0.1',
        mutate: (src) => editJson(src, 'data/vocab.json', (j) => (j as List)..removeLast()),
      );
      await expectLater(
        env.importer.install(v101, onProgress: (p) {
          if (p.stage == InstallStage.writingDb) throw StateError('mô phỏng lỗi ghi');
        }),
        throwsA(isA<PackImportException>()),
      );
      expect((await env.content.getPack('n5_sample'))!.version, '1.0.0');
      expect(await countRows(env, 'vocabs'), 50);
      expect(env.storage.mediaFile('n5_sample', 'media/audio/n5s_v_0050.mp3').existsSync(), isTrue);
      expect(env.packsRootEntries(), ['n5_sample']);
    });
  });

  group('dọn rác khi khởi động', () {
    test('xoá __staging/__old mồ côi và file trong cache', () async {
      File(p.join(env.storage.cacheDir.path, 'a.jpack')).writeAsStringSync('x');
      File(p.join(env.storage.cacheDir.path, 'b.jpack.part')).writeAsStringSync('x');
      Directory(p.join(env.storage.packsRoot.path, 'ghost__staging', 'data')).createSync(recursive: true);
      Directory(p.join(env.storage.packsRoot.path, 'ghost__old')).createSync();
      await env.importer.cleanupLeftovers();
      expect(env.packsRootEntries(), isEmpty);
      expect(env.cacheEntries(), isEmpty);
    });

    test('không đụng gói đang dùng; __old được xoá khi bản đang dùng còn nguyên', () async {
      await env.importer.install(await env.buildSample());
      Directory(p.join(env.storage.packsRoot.path, 'n5_sample__old')).createSync();
      Directory(p.join(env.storage.packsRoot.path, 'n5_sample__staging')).createSync();
      await env.importer.cleanupLeftovers();
      expect(env.packsRootEntries(), ['n5_sample']);
      expect((await env.content.getPack('n5_sample')), isNotNull);
    });

    test('crash giữa 2 lần đổi tên (mất bản đang dùng, còn __old) → khôi phục từ __old', () async {
      await env.importer.install(await env.buildSample());
      env.storage.packDir('n5_sample').renameSync(env.storage.oldDir('n5_sample').path);
      await env.importer.cleanupLeftovers();
      expect(env.packsRootEntries(), ['n5_sample']);
      expect(env.storage.mediaFile('n5_sample', 'media/audio/n5s_v_0001.mp3').existsSync(), isTrue);
    });

    test('crash giữa COMMIT và đổi thư mục → khởi động lại hoàn tất việc đổi tên', () async {
      await env.importer.install(await env.buildSample());
      final v101 = await env.buildSample(
        version: '1.0.1',
        mutate: (src) => editJson(src, 'data/vocab.json', (j) => (j as List)..removeLast()),
      );
      // Mô phỏng crash đúng sau COMMIT: ném ngay khi báo giai đoạn "swapping".
      await expectLater(
        env.importer.install(v101, onProgress: (p) {
          if (p.stage == InstallStage.swapping) throw StateError('crash');
        }),
        throwsA(isA<PackImportException>()),
      );
      expect((await env.content.getPack('n5_sample'))!.version, '1.0.1');
      expect(env.packsRootEntries(), ['n5_sample', 'n5_sample__staging']);

      await env.importer.cleanupLeftovers();
      expect(env.packsRootEntries(), ['n5_sample']);
      final manifest = jsonDecode(File(p.join(env.storage.packDir('n5_sample').path, 'manifest.json')).readAsStringSync())
          as Map<String, Object?>;
      expect(manifest['version'], '1.0.1');
      expect(env.storage.mediaFile('n5_sample', 'media/audio/n5s_v_0050.mp3').existsSync(), isFalse);
    });
  });

  group('PackRepository', () {
    test('bật/tắt; xoá gói xoá content + media nhưng giữ nguyên progress.db', () async {
      await env.importer.install(await env.buildSample());
      final repo = PackRepository(content: env.content, storage: env.storage);
      final now = env.clock.value.millisecondsSinceEpoch;
      await env.progress.addSrsCardIfAbsent(SrsCardsCompanion.insert(itemUid: 'n5s_v_0001', itemType: 'vocab', dueAt: now, createdAt: now));

      await repo.setEnabled('n5_sample', false);
      expect(await env.content.enabledPackIds(), isEmpty);
      await repo.setEnabled('n5_sample', true);
      expect(await env.content.enabledPackIds(), ['n5_sample']);

      await repo.remove('n5_sample');
      expect(await env.content.allPacks(), isEmpty);
      for (final t in ['lessons', 'vocabs', 'kanjis', 'grammars', 'exams', 'passages', 'questions']) {
        expect(await countRows(env, t), 0, reason: t);
      }
      expect(env.packsRootEntries(), isEmpty);
      expect(await env.progress.countSrsCards(), 1);
      expect(await env.progress.getSrsCard('n5s_v_0001'), isNotNull);

      // Cài lại được sau khi xoá.
      await env.importer.install(await env.buildSample());
      expect(await env.content.allPacks(), hasLength(1));
    });
  });
}

