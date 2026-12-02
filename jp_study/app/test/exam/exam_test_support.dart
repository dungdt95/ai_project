import 'dart:async';

import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/core/wakelock_service.dart';
import 'package:jpstudy/data/audio/exam_audio_player.dart';
import 'package:jpstudy/data/exam/exam_data.dart';

/// Bản giả của ExamAudioPlayer: ghi lại thao tác, cho phép test bơm vị trí/độ dài.
class FakeExamAudioPlayer implements ExamAudioPlayer {
  final loaded = <String>[];
  final seeks = <Duration>[];
  final speeds = <double>[];
  var playCalls = 0, pauseCalls = 0, stopCalls = 0;
  var disposed = false;

  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration?>.broadcast();
  final _playing = StreamController<bool>.broadcast();
  final _done = StreamController<bool>.broadcast();

  void emitPosition(Duration d) => _pos.add(d);
  void emitDuration(Duration d) => _dur.add(d);
  void emitCompleted() {
    _playing.add(false);
    _done.add(true);
  }

  @override
  Future<void> load(String absolutePath) async => loaded.add(absolutePath);

  @override
  Future<void> play() async {
    playCalls++;
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _playing.add(false);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _playing.add(false);
  }

  @override
  Future<void> seek(Duration position) async => seeks.add(position);

  @override
  Future<void> setSpeed(double speed) async => speeds.add(speed);

  @override
  Stream<Duration> get positionStream => _pos.stream;

  @override
  Stream<Duration?> get durationStream => _dur.stream;

  @override
  Stream<bool> get playingStream => _playing.stream;

  @override
  Stream<bool> get completedStream => _done.stream;

  @override
  Future<void> dispose() async => disposed = true;
}

class FakeWakelock implements WakelockService {
  var enabled = false;
  var enableCalls = 0, disableCalls = 0;

  @override
  Future<void> enable() async {
    enabled = true;
    enableCalls++;
  }

  @override
  Future<void> disable() async {
    enabled = false;
    disableCalls++;
  }
}

Question mcqQ(String uid, String section, String group, int order, {int correct = 0, int? linked}) =>
    Question.fromJson({
      'uid': uid,
      'exam_uid': 'ex1',
      'section_id': section,
      'mondai_index': 1,
      'order_index': order,
      'question_type': 'mcq',
      'score_group': group,
      'points': 1,
      'explanation_vi': 'Giải thích $uid',
      'linked_uids': <String>[],
      'prompt_jp': 'Đề $uid',
      'options': ['a', 'b', 'c', 'd'],
      'correct_index': correct,
    })!;

Question starQ(String uid, String section, String group, int order) => Question.fromJson({
  'uid': uid,
  'exam_uid': 'ex1',
  'section_id': section,
  'mondai_index': 2,
  'order_index': order,
  'question_type': 'star_order',
  'score_group': group,
  'points': 1,
  'explanation_vi': 'Giải thích $uid',
  'linked_uids': <String>[],
  'prompt_prefix': 'A',
  'prompt_suffix': 'Z',
  'pieces': ['p0', 'p1', 'p2', 'p3'],
  'star_position': 2,
  'correct_order': [1, 0, 3, 2], // mảnh ở ô ★ (vị trí 2) = 3
})!;

Question listenQ(String uid, String section, int order, {int correct = 1, String? image}) => Question.fromJson({
  'uid': uid,
  'exam_uid': 'ex1',
  'section_id': section,
  'mondai_index': 1,
  'order_index': order,
  'question_type': 'listening_mcq',
  'score_group': 'listening',
  'points': 1,
  'explanation_vi': 'Giải thích $uid',
  'linked_uids': <String>[],
  'audio_ref': 'media/audio/$uid.mp3',
  'image_ref': image,
  'prompt_jp': null,
  'options': ['a', 'b', 'c'],
  'correct_index': correct,
  'script_jp': 'スクリプト $uid',
  'script_vi': 'Lời thoại $uid',
})!;

Question readingQ(String uid, String section, int order, String passage) => Question.fromJson({
  'uid': uid,
  'exam_uid': 'ex1',
  'section_id': section,
  'mondai_index': 3,
  'order_index': order,
  'question_type': 'reading_mcq',
  'score_group': 'lang_reading',
  'points': 1,
  'explanation_vi': 'Giải thích $uid',
  'linked_uids': <String>[],
  'passage_uid': passage,
  'prompt_jp': 'Hỏi $uid',
  'options': ['a', 'b'],
  'correct_index': 0,
})!;

Exam examOf({
  String uid = 'ex1',
  String level = 'N5',
  int passTotal = 80,
  List<Map<String, Object?>>? groups,
  List<Map<String, Object?>>? sections,
}) => Exam.fromJson({
  'uid': uid,
  'title': 'Đề thử $uid',
  'jlpt_level': level,
  'pass_total': passTotal,
  'score_groups':
      groups ??
      [
        {'id': 'lang_reading', 'title': 'Kiến thức ngôn ngữ · Đọc hiểu', 'max': 120, 'cutoff': 38},
        {'id': 'listening', 'title': 'Nghe hiểu', 'max': 60, 'cutoff': 19},
      ],
  'sections':
      sections ??
      [
        {'id': 's1', 'title': 'Từ vựng', 'duration_minutes': 20, 'order_index': 1},
        {'id': 's2', 'title': 'Ngữ pháp · Đọc hiểu', 'duration_minutes': 40, 'order_index': 2},
        {'id': 's3', 'title': 'Nghe hiểu', 'duration_minutes': 30, 'order_index': 3, 'strict_single_play': true},
      ],
});

/// Đề 3 phần (20/40/30 phút): s1 = 3 mcq, s2 = 1 mcq + 1 star + 2 reading, s3 = 3 câu nghe.
ExamData sampleExamData() => ExamData(
  exam: examOf(),
  packId: 'p1',
  mediaDir: 'p1',
  questions: [
    mcqQ('q1', 's1', 'lang_reading', 1),
    mcqQ('q2', 's1', 'lang_reading', 2),
    mcqQ('q3', 's1', 'lang_reading', 3, correct: 2),
    mcqQ('q4', 's2', 'lang_reading', 4),
    starQ('q5', 's2', 'lang_reading', 5),
    readingQ('q6', 's2', 6, 'pa'),
    readingQ('q7', 's2', 7, 'pa'),
    listenQ('q8', 's3', 8),
    listenQ('q9', 's3', 9),
    listenQ('q10', 's3', 10),
  ],
  passages: [const Passage(uid: 'pa', examUid: 'ex1', textJp: '{私|わたし}は{学生|がくせい}です。', textVi: 'Tôi là sinh viên.')],
);
