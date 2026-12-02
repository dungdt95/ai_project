import '../errors.dart';
import '../json_obj.dart';

class ScoreGroup {
  const ScoreGroup({required this.id, required this.title, required this.max, required this.cutoff});

  final String id, title;
  final int max, cutoff;

  static ScoreGroup read(JsonObj r) => ScoreGroup(
        id: r.str('id'),
        title: r.str('title'),
        max: r.integer('max'),
        cutoff: r.integer('cutoff'),
      );

  Map<String, Object?> toJson() => {'id': id, 'title': title, 'max': max, 'cutoff': cutoff};
}

class ExamSection {
  const ExamSection({
    required this.id,
    required this.title,
    required this.durationMinutes,
    required this.orderIndex,
    required this.strictSinglePlay,
  });

  final String id, title;
  final int durationMinutes, orderIndex;

  /// Phần nghe: Thi thật chỉ phát 1 lần, không tua/tạm dừng.
  final bool strictSinglePlay;

  static ExamSection read(JsonObj r) => ExamSection(
        id: r.str('id'),
        title: r.str('title'),
        durationMinutes: r.integer('duration_minutes'),
        orderIndex: r.integer('order_index'),
        strictSinglePlay: r.boolOr('strict_single_play', false),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'duration_minutes': durationMinutes,
        'order_index': orderIndex,
        'strict_single_play': strictSinglePlay,
      };
}

class Exam {
  const Exam({
    required this.uid,
    required this.title,
    required this.jlptLevel,
    required this.passTotal,
    required this.scoreGroups,
    required this.sections,
  });

  final String uid, title;
  final String? jlptLevel;
  final int passTotal;
  final List<ScoreGroup> scoreGroups;
  final List<ExamSection> sections;

  static Exam read(JsonObj r) => Exam(
        uid: r.str('uid'),
        title: r.str('title'),
        jlptLevel: r.strOrNull('jlpt_level'),
        passTotal: r.integer('pass_total'),
        scoreGroups: r.objList('score_groups', required: true).map(ScoreGroup.read).toList(),
        sections: r.objList('sections', required: true).map(ExamSection.read).toList(),
      );

  factory Exam.fromJson(Map<String, Object?> json,
          {String file = 'data/exams.json', String path = '', ErrorSink? sink}) =>
      read(JsonObj(json, file, path, sink ?? ErrorSink(throwOnFirst: true)));

  Map<String, Object?> toJson() => {
        'uid': uid,
        'title': title,
        'jlpt_level': jlptLevel,
        'pass_total': passTotal,
        'score_groups': scoreGroups.map((g) => g.toJson()).toList(),
        'sections': sections.map((s) => s.toJson()).toList(),
      };
}

/// Đoạn văn đọc hiểu, nằm trong `questions.json` → `passages`.
class Passage {
  const Passage({required this.uid, required this.examUid, required this.textJp, required this.textVi});

  final String uid, textJp;
  final String? examUid, textVi;

  static Passage read(JsonObj r) => Passage(
        uid: r.str('uid'),
        examUid: r.strOrNull('exam_uid'),
        textJp: r.str('text_jp'),
        textVi: r.strOrNull('text_vi'),
      );

  Map<String, Object?> toJson() => {'uid': uid, 'exam_uid': examUid, 'text_jp': textJp, 'text_vi': textVi};
}
