import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:jpack_builder/jpack_builder.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Ghi một gói nguồn tối thiểu hợp lệ vào [dir].
void writeSource(Directory dir, {bool brokenAudioRef = false}) {
  void w(String rel, Object json) {
    final f = File(p.join(dir.path, rel))..createSync(recursive: true);
    f.writeAsStringSync(jsonEncode(json));
  }

  w('manifest.json', {
    'schema_version': 1,
    'pack_id': 'rt',
    'name': 'Gói round-trip',
    'version': '1.2.3',
    'pack_type': 'course_pack',
    'jlpt_level': 'N5',
    'description': 'd',
    'author': 'a',
    'created_at': '2026-11-26T10:00:00Z',
    'min_app_schema': 1,
  });
  w('data/lessons.json', [
    {'uid': 'rt_l_1', 'title': 'Bài 1', 'order_index': 1},
  ]);
  w('data/vocab.json', [
    {
      'uid': 'rt_v_1',
      'lesson_uid': 'rt_l_1',
      'word': '水',
      'reading': 'みず',
      'meaning_vi': 'nước',
      'audio_ref': brokenAudioRef ? 'media/audio/missing.mp3' : 'media/audio/rt_v_1.mp3',
      'examples': [
        {'jp': '{水|みず}を{飲|の}みます。', 'vi': 'Tôi uống nước.'},
      ],
    },
  ]);
  w('data/exams.json', [
    {
      'uid': 'rt_exam_1',
      'title': 'Đề',
      'jlpt_level': 'N5',
      'pass_total': 80,
      'score_groups': [
        {'id': 'lang_reading', 'title': 'A', 'max': 120, 'cutoff': 38},
        {'id': 'listening', 'title': 'B', 'max': 60, 'cutoff': 19},
      ],
      'sections': [
        {'id': 'vocab', 'title': 'Từ vựng', 'duration_minutes': 20, 'order_index': 1},
        {'id': 'listening', 'title': 'Nghe', 'duration_minutes': 30, 'order_index': 2, 'strict_single_play': true},
      ],
    },
  ]);
  Map<String, Object?> q(String uid, String type, String sec, String grp, Map<String, Object?> extra) => {
    'uid': uid,
    'exam_uid': 'rt_exam_1',
    'section_id': sec,
    'mondai_index': 1,
    'order_index': 1,
    'question_type': type,
    'score_group': grp,
    'explanation_vi': 'gt',
    ...extra,
  };
  w('data/questions.json', {
    'passages': [],
    'questions': [
      q('rt_q_1', 'mcq', 'vocab', 'lang_reading', {
        'prompt_jp': '【水】',
        'options': ['みず', 'ひ'],
        'correct_index': 0,
      }),
      q('rt_q_2', 'listening_mcq', 'listening', 'listening', {
        'audio_ref': 'media/audio/rt_q_2.mp3',
        'options': ['a', 'b'],
        'correct_index': 1,
        'script_jp': '女：どうぞ。',
        'script_vi': 'Mời.',
      }),
    ],
  });
  for (final m in ['rt_v_1', 'rt_q_2', 'unused']) {
    File(p.join(dir.path, 'media/audio/$m.mp3'))
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.generate(3000, (i) => (i * 7) % 256));
  }
}

class _Buf implements StringSink {
  final b = StringBuffer();
  @override
  void write(Object? o) => b.write(o);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) => b.writeAll(objects, separator);
  @override
  void writeCharCode(int c) => b.writeCharCode(c);
  @override
  void writeln([Object? o = '']) => b.writeln(o);
  @override
  String toString() => b.toString();
}

void main() {
  late Directory tmp, src, out;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('jpack_builder_test_');
    src = Directory(p.join(tmp.path, 'src'))..createSync();
    out = Directory(p.join(tmp.path, 'dist'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('build → giải nén → validate OK (round-trip), tên file đúng mẫu', () async {
    writeSource(src);
    final srcManifestBefore = File(p.join(src.path, 'manifest.json')).readAsStringSync();
    final res = await buildPack(src.path, out.path);

    expect(p.basename(res.file.path), 'rt_v1.2.3.jpack');
    expect(res.file.existsSync(), isTrue);
    expect(File('${res.file.path}.tmp').existsSync(), isFalse);
    // File nguồn không bị sửa; counts nằm trong manifest của gói.
    expect(File(p.join(src.path, 'manifest.json')).readAsStringSync(), srcManifestBefore);
    final m = readJpackManifest(res.file.path);
    expect(m['counts'], {
      'lessons': 1, 'vocabs': 1, 'kanjis': 0, 'grammars': 0, 'exams': 1, 'questions': 2, 'media_files': 2, //
    });
    // File media 'unused' không được tham chiếu → không vào gói, có cảnh báo.
    expect(res.warnings.single, contains('media/audio/unused.mp3'));

    final dest = Directory(p.join(tmp.path, 'extracted'))..createSync();
    extractJpack(res.file.path, dest.path);
    expect(File(p.join(dest.path, 'media/audio/unused.mp3')).existsSync(), isFalse);
    expect(File(p.join(dest.path, 'media/audio/rt_v_1.mp3')).lengthSync(), 3000);

    final o = _Buf(), e = _Buf();
    expect(
      await runCli(['validate', res.file.path], out: o, err: e),
      0,
      reason: '$e',
    );
    expect(o.toString(), startsWith('OK: rt v1.2.3'));
    expect(
      await runCli(['validate', dest.path], out: o, err: e),
      0,
      reason: '$e',
    );
  });

  test('media lưu STORE, JSON nén DEFLATE', () async {
    writeSource(src);
    final res = await buildPack(src.path, out.path);
    final input = InputFileStream(res.file.path);
    try {
      final archive = ZipDecoder().decodeStream(input);
      for (final f in archive.where((f) => f.isFile)) {
        if (f.name.startsWith('media/')) {
          expect(f.compression, CompressionType.none, reason: f.name);
        } else {
          expect(f.compression, CompressionType.deflate, reason: f.name);
        }
      }
      expect(archive.findFile('manifest.json'), isNotNull);
    } finally {
      input.closeSync();
    }
  });

  /// Ghi thêm data/grammar.json có trường mở rộng M10 (hội thoại có audio, biến đổi, lỗi hay gặp, 3 drill).
  void writeGrammarWithExtras(Directory dir, {Object? drillType = 'cloze', bool withAudioFile = true}) {
    File(p.join(dir.path, 'data/grammar.json')).writeAsStringSync(
      jsonEncode([
        {
          'uid': 'rt_g_1',
          'lesson_uid': 'rt_l_1',
          'pattern': '～を～ます',
          'meaning_vi': 'Làm V đối với N',
          'examples': [
            {'jp': '{水|みず}を{飲|の}みます。', 'vi': 'Tôi uống nước.', 'highlight': 'を'},
          ],
          'dialogue': [
            {
              'speaker': 'A',
              'jp': '{何|なに}を{飲|の}みますか。',
              'vi': 'Bạn uống gì?',
              'highlight': 'を',
              'audio_ref': 'media/audio/rt_g_1_d1.mp3',
            },
            {'speaker': 'B', 'jp': '{水|みず}を{飲|の}みます。', 'vi': 'Tôi uống nước.'},
          ],
          'morph_steps': [
            {
              'label': 'Nhóm I',
              'steps': ['{飲|の}む', '{飲|の}みます'],
            },
          ],
          'common_mistakes': [
            {'wrong_jp': '{水|みず}が{飲|の}みます。', 'right_jp': '{水|みず}を{飲|の}みます。', 'reason_vi': 'Tân ngữ dùng を.'},
          ],
          'mini_drills': [
            {
              'type': 'build',
              'chunks': ['{水|みず}を', '{飲|の}み', 'ます'],
              'vi': 'Tôi uống nước.',
              'explanation_vi': 'N を Vます.',
            },
            {
              'type': drillType,
              'prompt_jp': '{水|みず}（　）{飲|の}みます。',
              'options': ['を', 'が'],
              'correct_index': 0,
              'explanation_vi': 'Tân ngữ dùng を.',
            },
            {
              'type': 'spot_error',
              'sentence_chunks': ['{水|みず}', 'が', '{飲|の}みます。'],
              'error_index': 1,
              'correction': 'を',
              'explanation_vi': 'Tân ngữ dùng を.',
            },
          ],
        },
      ]),
    );
    if (withAudioFile) {
      File(p.join(dir.path, 'media/audio/rt_g_1_d1.mp3')).writeAsBytesSync(List.generate(3000, (i) => (i * 3) % 256));
    }
  }

  test('gói có trường ngữ pháp mở rộng: build, audio hội thoại vào gói, validate OK', () async {
    writeSource(src);
    writeGrammarWithExtras(src);
    final res = await buildPack(src.path, out.path);
    expect(res.content.grammars.single.extras!.miniDrills, hasLength(3));
    expect(res.content.mediaRefs, contains('media/audio/rt_g_1_d1.mp3'));
    final dest = Directory(p.join(tmp.path, 'extracted'))..createSync();
    extractJpack(res.file.path, dest.path);
    expect(File(p.join(dest.path, 'media/audio/rt_g_1_d1.mp3')).lengthSync(), 3000);
    expect(File(p.join(dest.path, 'data/grammar.json')).readAsStringSync(), contains('"mini_drills"'));
    final o = _Buf(), e = _Buf();
    expect(
      await runCli(['validate', res.file.path], out: o, err: e),
      0,
      reason: '$e',
    );
  });

  test('trường mở rộng sai (type lạ / audio thiếu): build exit 1, thông báo có đường dẫn', () async {
    writeSource(src);
    writeGrammarWithExtras(src, drillType: 'match', withAudioFile: false);
    final o = _Buf(), e = _Buf();
    expect(await runCli(['build', src.path, '--out', out.path], out: o, err: e), 1);
    expect(e.toString(), contains('data/grammar.json [0].mini_drills[1].type: loại drill "match" không hợp lệ'));
    expect(e.toString(), contains('data/grammar.json [0].dialogue[0].audio_ref: file không tồn tại'));
    expect(out.existsSync() ? out.listSync() : [], isEmpty);
  });

  test('validate thư mục lỗi: in "<file> <jsonPath>: <lý do>", exit 1', () async {
    writeSource(src, brokenAudioRef: true);
    final o = _Buf(), e = _Buf();
    expect(await runCli(['validate', src.path], out: o, err: e), 1);
    expect(e.toString(), contains('LỖI: data/vocab.json [0].audio_ref: file không tồn tại: media/audio/missing.mp3'));
    expect(e.toString(), contains('Kết quả: 1 lỗi'));
  });

  test('build nguồn lỗi: exit 1 và không tạo file', () async {
    writeSource(src, brokenAudioRef: true);
    final o = _Buf(), e = _Buf();
    expect(await runCli(['build', src.path, '--out', out.path], out: o, err: e), 1);
    expect(out.existsSync() ? out.listSync() : [], isEmpty);
    expect(e.toString(), contains('data/vocab.json [0].audio_ref'));
  });

  test('catalog: ghi catalog.json với md5 và kích thước', () async {
    writeSource(src);
    final o = _Buf(), e = _Buf();
    expect(
      await runCli(['build', src.path, '--out', out.path], out: o, err: e),
      0,
      reason: '$e',
    );
    expect(
      await runCli(['catalog', out.path], out: o, err: e),
      0,
      reason: '$e',
    );
    final cat = jsonDecode(File(p.join(out.path, 'catalog.json')).readAsStringSync()) as Map<String, Object?>;
    final pack = (cat['packs'] as List).single as Map<String, Object?>;
    expect(pack['pack_id'], 'rt');
    expect(pack['file'], 'rt_v1.2.3.jpack');
    expect(pack['size_bytes'], File(p.join(out.path, 'rt_v1.2.3.jpack')).lengthSync());
    expect(pack['md5'], matches(RegExp(r'^[0-9a-f]{32}$')));
  });

  test('zip-slip và symlink bị từ chối khi giải nén', () {
    final evil = File(p.join(tmp.path, 'evil.jpack'));
    final archive = Archive()..add(ArchiveFile.bytes('../evil.txt', utf8.encode('x')));
    evil.writeAsBytesSync(ZipEncoder().encodeBytes(archive));
    final dest = Directory(p.join(tmp.path, 'd'))..createSync();
    expect(() => extractJpack(evil.path, dest.path), throwsA(isA<PackBuildException>()));
    expect(File(p.join(tmp.path, 'evil.txt')).existsSync(), isFalse);

    final link = File(p.join(tmp.path, 'link.jpack'));
    link.writeAsBytesSync(ZipEncoder().encodeBytes(Archive()..add(ArchiveFile.symlink('media/a.mp3', '/etc/passwd'))));
    expect(() => extractJpack(link.path, dest.path), throwsA(isA<PackBuildException>()));
  });

  test('gói đã build bị sửa counts → validate báo lỗi', () async {
    writeSource(src);
    final res = await buildPack(src.path, out.path);
    final dest = Directory(p.join(tmp.path, 'x'))..createSync();
    extractJpack(res.file.path, dest.path);
    final mf = File(p.join(dest.path, 'manifest.json'));
    mf.writeAsStringSync(mf.readAsStringSync().replaceFirst('"vocabs": 1', '"vocabs": 9'));
    final o = _Buf(), e = _Buf();
    expect(await runCli(['validate', dest.path], out: o, err: e), 1);
    expect(e.toString(), contains('manifest.json counts: số lượng không khớp — vocabs: khai báo 9, thực tế 1'));
  });

  test('sai cách dùng → 64', () async {
    final o = _Buf(), e = _Buf();
    expect(await runCli([], out: o, err: e), 64);
    expect(await runCli(['build', src.path], out: o, err: e), 64);
    expect(await runCli(['validate'], out: o, err: e), 64);
    expect(await runCli(['bogus', 'x'], out: o, err: e), 64);
  });
}
