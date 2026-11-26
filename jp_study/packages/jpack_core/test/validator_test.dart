import 'dart:convert';

import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

import 'support/fixture.dart';

void main() {
  /// Kỳ vọng có đúng một lỗi chứa [fragment] (kèm vị trí).
  void expectError(PackFixture f, String fragment) {
    final errs = f.errors();
    expect(errs.where((e) => e.contains(fragment)), isNotEmpty, reason: 'lỗi hiện có: $errs');
  }

  test('gói hợp lệ: không lỗi, counts thực tế đúng', () {
    final f = PackFixture();
    final r = f.validate();
    expect(r.errors, isEmpty, reason: r.errors.join('\n'));
    expect(r.content!.counts.vocabs, 1);
    expect(r.content!.counts.questions, 4);
    expect(r.content!.counts.mediaFiles, 3);
  });

  group('manifest', () {
    test('thiếu manifest.json', () {
      final r = validatePack(MapPackFileSystem({}));
      expect(r.errors.single.toString(), 'manifest.json: thiếu file bắt buộc');
      expect(r.content, isNull);
    });

    test('pack_type sai', () {
      final f = PackFixture()..manifest['pack_type'] = 'vocab_kanji_pack';
      expectError(f, 'manifest.json pack_type:');
    });

    test('pack_id sai regex, version không phải semver, level sai, schema lạ', () {
      final f = PackFixture()
        ..manifest['pack_id'] = 'Bad-Id'
        ..manifest['version'] = '1.0'
        ..manifest['jlpt_level'] = 'N6'
        ..manifest['schema_version'] = 2;
      expectError(f, 'manifest.json pack_id:');
      expectError(f, 'manifest.json version:');
      expectError(f, 'manifest.json jlpt_level:');
      expectError(f, 'manifest.json schema_version:');
    });

    test('pack_id chứa "__" bị từ chối (trùng hậu tố thư mục tạm của app)', () {
      final f = PackFixture()..manifest['pack_id'] = 'abc__old';
      expectError(f, 'manifest.json pack_id:');
    });

    test('kiểu dữ liệu sai không ném TypeError', () {
      final f = PackFixture()..manifest['name'] = 123;
      expectError(f, 'manifest.json name: phải là chuỗi');
    });

    test('counts: không khớp bị báo, requireCounts bắt buộc có', () {
      final f = PackFixture();
      expect(f.errors(requireCounts: true), contains('manifest.json counts: gói đã build phải có counts'));
      f.manifest['counts'] = {
        'lessons': 1, 'vocabs': 50, 'kanjis': 1, 'grammars': 1, 'exams': 1, 'questions': 4, 'media_files': 3, //
      };
      expectError(f, 'vocabs: khai báo 50, thực tế 1');
    });
  });

  group('uid & tham chiếu', () {
    test('uid sai regex', () {
      final f = PackFixture()..vocab[0]['uid'] = 'Tp V1';
      expectError(f, 'data/vocab.json [0].uid:');
    });

    test('uid trùng giữa hai loại (vocab và grammar)', () {
      final f = PackFixture()..grammar[0]['uid'] = 'tp_v_1';
      expectError(f, 'data/grammar.json [0].uid: uid "tp_v_1" bị trùng');
    });

    test('lesson_uid không tồn tại', () {
      final f = PackFixture()..vocab[0]['lesson_uid'] = 'tp_l_99';
      expectError(f, 'data/vocab.json [0].lesson_uid:');
    });

    test('audio_ref trỏ file không tồn tại', () {
      final f = PackFixture()..media.remove('media/audio/tp_v_1.mp3');
      expect(f.errors(), contains('data/vocab.json [0].audio_ref: file không tồn tại: media/audio/tp_v_1.mp3'));
    });

    test('ví dụ có audio_ref thiếu file: có đường dẫn lồng', () {
      final f = PackFixture()..media.remove('media/audio/tp_v_1_ex1.mp3');
      expectError(f, 'data/vocab.json [0].examples[0].audio_ref: file không tồn tại');
    });

    test('ref có .. / tuyệt đối / sai thư mục / sai đuôi', () {
      for (final bad in ['media/../secret.mp3', '/etc/passwd.mp3', 'C:/x.mp3', 'audio/a.mp3', r'media\a.mp3', 'media/audio/a.exe']) {
        final f = PackFixture()..vocab[0]['audio_ref'] = bad;
        expectError(f, 'data/vocab.json [0].audio_ref:');
      }
    });

    test('exam_uid / section_id / score_group của câu hỏi sai', () {
      final f = PackFixture()
        ..questions[0]['exam_uid'] = 'tp_exam_9'
        ..questions[1]['section_id'] = 'nope'
        ..questions[2]['score_group'] = 'nope';
      expectError(f, 'data/questions.json questions[0].exam_uid:');
      expectError(f, 'data/questions.json questions[1].section_id:');
      expectError(f, 'data/questions.json questions[2].score_group:');
    });

    test('passage_uid không tồn tại', () {
      final f = PackFixture()..questions[1]['passage_uid'] = 'tp_p_9';
      expectError(f, 'questions[1].passage_uid:');
    });

    test('linked_uids ngoài gói chỉ là cảnh báo', () {
      final f = PackFixture()..questions[0]['linked_uids'] = ['other_v_1'];
      final r = f.validate();
      expect(r.errors, isEmpty);
      expect(r.warnings.single.toString(), contains('questions[0].linked_uids[0]'));
    });
  });

  group('ruby', () {
    test('ruby sai trong ví dụ từ vựng', () {
      final f = PackFixture();
      (f.vocab[0]['examples'] as List<Object?>)[0] = {'jp': '{食|た}べ{ます。', 'vi': 'x'};
      expectError(f, 'data/vocab.json [0].examples[0].jp: ruby không hợp lệ');
    });

    test('phần đọc chứa chữ Hán → lỗi', () {
      final f = PackFixture()..questions[0]['prompt_jp'] = '{学校|学校}へ';
      expectError(f, 'questions[0].prompt_jp: ruby không hợp lệ');
    });
  });

  group('đề thi', () {
    test('tổng max nhóm ≠ 180', () {
      final f = PackFixture();
      ((f.exam['score_groups'] as List<Object?>)[1] as Map<String, Object?>)['max'] = 50;
      expectError(f, 'data/exams.json [0].score_groups: tổng max các nhóm phải bằng 180 (hiện là 170)');
    });

    test('nhóm điểm không có câu nào', () {
      final f = PackFixture()..questions.removeAt(3);
      expectError(f, 'nhóm điểm "listening" không có câu hỏi nào');
    });

    test('cutoff > max, id nhóm trùng', () {
      final f = PackFixture();
      final g = f.exam['score_groups'] as List<Object?>;
      (g[1] as Map<String, Object?>)
        ..['cutoff'] = 99
        ..['id'] = 'lang_reading';
      expectError(f, 'score_groups[1].cutoff:');
      expectError(f, 'score_groups[1].id: id nhóm điểm "lang_reading" bị trùng');
    });

    test('pass_total lệch chuẩn N5 chỉ cảnh báo', () {
      final f = PackFixture()..exam['pass_total'] = 70;
      final r = f.validate();
      expect(r.errors, isEmpty);
      expect(r.warnings.map((w) => w.toString()), anyElement(contains('pass_total')));
    });
  });

  group('câu hỏi', () {
    test('correct_index ngoài phạm vi', () {
      final f = PackFixture()..questions[0]['correct_index'] = 3;
      expectError(f, 'questions[0].correct_index: correct_index 3 nằm ngoài phạm vi 0…2');
    });

    test('số lựa chọn < 2 hoặc > 4', () {
      final f = PackFixture()
        ..questions[0]['options'] = ['a']
        ..questions[1]['options'] = ['a', 'b', 'c', 'd', 'e'];
      expectError(f, 'questions[0].options: phải có 2–4');
      expectError(f, 'questions[1].options: phải có 2–4');
    });

    test('correct_order không phải hoán vị', () {
      for (final bad in [
        [0, 0, 1, 2],
        [0, 1, 2],
        [1, 2, 3, 4],
      ]) {
        final f = PackFixture()..questions[2]['correct_order'] = bad;
        expectError(f, 'questions[2].correct_order: phải là hoán vị');
      }
    });

    test('star_position ngoài 0..3, pieces ≠ 4', () {
      final f = PackFixture()
        ..questions[2]['star_position'] = 4
        ..questions[2]['pieces'] = ['a', 'b', 'c'];
      expectError(f, 'questions[2].star_position:');
      expectError(f, 'questions[2].pieces: phải có đúng 4 mảnh');
    });

    test('question_type lạ, thiếu explanation_vi, points = 0', () {
      final f = PackFixture()
        ..questions[0]['question_type'] = 'essay'
        ..questions[1].remove('explanation_vi')
        ..questions[2]['points'] = 0;
      expectError(f, 'questions[0].question_type: kiểu câu hỏi không hợp lệ');
      expectError(f, 'questions[1].explanation_vi: thiếu trường bắt buộc');
      expectError(f, 'questions[2].points:');
    });

    test('câu thuộc đề nhưng thiếu section/score_group', () {
      final f = PackFixture()
        ..questions[0].remove('section_id')
        ..questions[0].remove('score_group');
      expectError(f, 'questions[0].section_id:');
      expectError(f, 'questions[0].score_group:');
    });

    test('câu luyện tập (exam_uid null) không cần section/score_group', () {
      final f = PackFixture();
      f.questions.add({
        'uid': 'tp_q_p1',
        'exam_uid': null,
        'mondai_index': 1,
        'order_index': 1,
        'question_type': 'mcq',
        'explanation_vi': 'ok',
        'prompt_jp': 'a',
        'options': ['x', 'y'],
        'correct_index': 1,
      });
      expect(f.errors(), isEmpty);
    });

    test('correctAnswer của star_order = mảnh ở ô ★', () {
      final r = PackFixture().validate();
      final star = r.content!.questions.whereType<StarOrderQuestion>().single;
      expect(star.pieces[star.correctAnswer], '書いて');
    });
  });

  group('định dạng file', () {
    test('JSON hỏng được báo theo file', () {
      final fs = PackFixture().toFs()..files['data/vocab.json'] = '{[';
      final r = validatePack(fs);
      expect(r.errors.map((e) => e.toString()), anyElement(startsWith('data/vocab.json: JSON không hợp lệ')));
    });

    test('phần tử không phải object', () {
      final fs = PackFixture().toFs()..files['data/lessons.json'] = jsonEncode([1]);
      final r = validatePack(fs);
      expect(r.errors.first.toString(), startsWith('data/lessons.json [0]: phải là object JSON'));
    });

    test('file dữ liệu vắng = rỗng', () {
      final fs = PackFixture().toFs()
        ..files.remove('data/kanji.json')
        ..files.remove('data/grammar.json');
      expect(validatePack(fs).errors, isEmpty);
    });
  });

  test('fromJson trực tiếp ném PackValidationError (không phải TypeError)', () {
    expect(() => Lesson.fromJson({'uid': 5, 'title': 'x', 'order_index': 1}), throwsA(isA<PackValidationError>()));
    expect(() => Vocab.fromJson({'uid': 'a'}), throwsA(isA<PackValidationError>()));
    final q = Question.fromJson(PackFixture().questions[0]);
    expect(q, isA<McqQuestion>());
    expect(q!.toJson()['correct_index'], 0);
  });
}
