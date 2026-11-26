import 'dart:convert';

import 'package:jpack_core/jpack_core.dart';

/// Gói tối thiểu hợp lệ trong bộ nhớ; test sửa các map rồi gọi [validate].
class PackFixture {
  PackFixture() {
    manifest = {
      'schema_version': 1,
      'pack_id': 'tp',
      'name': 'Gói thử',
      'version': '1.0.0',
      'pack_type': 'course_pack',
      'jlpt_level': 'N5',
      'description': 'd',
      'author': 'a',
      'created_at': '2026-11-26T10:00:00Z',
      'min_app_schema': 1,
    };
    lessons = [
      {'uid': 'tp_l_1', 'title': 'Bài 1', 'order_index': 1},
    ];
    vocab = [
      {
        'uid': 'tp_v_1',
        'lesson_uid': 'tp_l_1',
        'word': '食べる',
        'reading': 'たべる',
        'pitch': 2,
        'han_viet': 'THỰC',
        'meaning_vi': 'ăn',
        'pos': 'Động từ',
        'audio_ref': 'media/audio/tp_v_1.mp3',
        'examples': [
          {'jp': '{毎朝|まいあさ}パンを{食|た}べます。', 'vi': 'Mỗi sáng tôi ăn bánh mì.', 'audio_ref': 'media/audio/tp_v_1_ex1.mp3'},
        ],
      },
    ];
    kanji = [
      {
        'uid': 'tp_k_1',
        'lesson_uid': 'tp_l_1',
        'character': '食',
        'han_viet': 'THỰC',
        'onyomi': ['ショク'],
        'kunyomi': ['た.べる'],
        'strokes': 9,
        'radicals': ['食'],
        'meaning_vi': 'ăn',
        'mnemonic_vi': 'x',
        'svg_ref': null,
      },
    ];
    grammar = [
      {
        'uid': 'tp_g_1',
        'lesson_uid': 'tp_l_1',
        'pattern': '～てもいいです',
        'structure': 'Vて + もいいです',
        'meaning_vi': 'Làm … cũng được',
        'examples': [
          {'jp': 'ここで{写真|しゃしん}を{撮|と}ってもいいですか。', 'vi': 'Tôi chụp ảnh ở đây được không?'},
        ],
      },
    ];
    exams = [
      {
        'uid': 'tp_exam_1',
        'title': 'Đề thử',
        'jlpt_level': 'N5',
        'pass_total': 80,
        'score_groups': [
          {'id': 'lang_reading', 'title': 'Ngôn ngữ · Đọc hiểu', 'max': 120, 'cutoff': 38},
          {'id': 'listening', 'title': 'Nghe hiểu', 'max': 60, 'cutoff': 19},
        ],
        'sections': [
          {'id': 'vocab', 'title': 'Từ vựng', 'duration_minutes': 20, 'order_index': 1},
          {'id': 'listening', 'title': 'Nghe hiểu', 'duration_minutes': 30, 'order_index': 2, 'strict_single_play': true},
        ],
      },
    ];
    passages = [
      {'uid': 'tp_p_1', 'exam_uid': 'tp_exam_1', 'text_jp': '{私|わたし}は{学生|がくせい}です。'},
    ];
    questions = [
      _q('tp_q_1', 'mcq', 'vocab', 'lang_reading', {
        'prompt_jp': '【学校】へ行きます。',
        'options': ['がっこう', 'がくこう', 'かっこう'],
        'correct_index': 0,
      }),
      _q('tp_q_2', 'reading_mcq', 'vocab', 'lang_reading', {
        'passage_uid': 'tp_p_1',
        'prompt_jp': 'この{人|ひと}は{何|なん}ですか。',
        'options': ['学生', '先生'],
        'correct_index': 0,
      }),
      _q('tp_q_3', 'star_order', 'vocab', 'lang_reading', {
        'prompt_prefix': 'ここに',
        'prompt_suffix': 'ください。',
        'pieces': ['を', '名前', '書いて', 'x'],
        'star_position': 2,
        'correct_order': [1, 0, 2, 3],
      }),
      _q('tp_q_4', 'listening_mcq', 'listening', 'listening', {
        'audio_ref': 'media/audio/tp_q_4.mp3',
        'options': ['水', 'お茶', 'パン'],
        'correct_index': 1,
        'script_jp': '女：お茶をください。',
        'script_vi': 'Cho tôi trà.',
      }),
    ];
    media = {
      'media/audio/tp_v_1.mp3',
      'media/audio/tp_v_1_ex1.mp3',
      'media/audio/tp_q_4.mp3',
    };
  }

  static Map<String, Object?> _q(String uid, String type, String section, String group, Map<String, Object?> extra) => {
        'uid': uid,
        'exam_uid': 'tp_exam_1',
        'section_id': section,
        'mondai_index': 1,
        'order_index': 1,
        'question_type': type,
        'score_group': group,
        'points': 1,
        'explanation_vi': 'Giải thích.',
        'linked_uids': <String>[],
        ...extra,
      };

  late Map<String, Object?> manifest;
  late List<Map<String, Object?>> lessons, vocab, kanji, grammar, exams, passages, questions;
  late Set<String> media;

  /// Truy cập nhanh phần tử lồng nhau, vd `f.exam['score_groups']`.
  Map<String, Object?> get exam => exams.first;

  MapPackFileSystem toFs() => MapPackFileSystem({
        'manifest.json': jsonEncode(manifest),
        'data/lessons.json': jsonEncode(lessons),
        'data/vocab.json': jsonEncode(vocab),
        'data/kanji.json': jsonEncode(kanji),
        'data/grammar.json': jsonEncode(grammar),
        'data/exams.json': jsonEncode(exams),
        'data/questions.json': jsonEncode({'passages': passages, 'questions': questions}),
        for (final m in media) m: 'x',
      });

  ValidationResult validate({bool requireCounts = false}) => validatePack(toFs(), requireCounts: requireCounts);

  /// Danh sách lỗi dạng chuỗi `<file> <jsonPath>: <lý do>`.
  List<String> errors({bool requireCounts = false}) =>
      validate(requireCounts: requireCounts).errors.map((e) => e.toString()).toList();
}
