import '../errors.dart';
import '../json_obj.dart';

const questionTypes = {'mcq', 'star_order', 'reading_mcq', 'listening_mcq'};

/// Câu hỏi: 4 kiểu `mcq`, `star_order`, `reading_mcq`, `listening_mcq`.
sealed class Question {
  const Question({
    required this.uid,
    required this.examUid,
    required this.sectionId,
    required this.mondaiIndex,
    required this.orderIndex,
    required this.scoreGroup,
    required this.points,
    required this.explanationVi,
    required this.linkedUids,
  });

  final String uid;

  /// `null` = câu luyện tập / bài tập ngữ pháp (không thuộc đề nào).
  final String? examUid, sectionId, scoreGroup;
  final int mondaiIndex, orderIndex, points;
  final String explanationVi;
  final List<String> linkedUids;

  String get type;

  /// Chỉ số đáp án đúng: vào `options` (mcq/reading/listening) hoặc vào `pieces` (star_order:
  /// mảnh nằm ở ô ★). `-1` nếu dữ liệu không hợp lệ.
  int get correctAnswer;

  /// Đọc câu hỏi theo `question_type`; kiểu lạ → ghi lỗi và trả `null`.
  static Question? read(JsonObj r) {
    final type = r.str('question_type');
    switch (type) {
      case 'mcq':
        return McqQuestion._read(r);
      case 'star_order':
        return StarOrderQuestion._read(r);
      case 'reading_mcq':
        return ReadingMcqQuestion._read(r);
      case 'listening_mcq':
        return ListeningMcqQuestion._read(r);
    }
    if (type.isNotEmpty) {
      r.error('question_type', 'kiểu câu hỏi không hợp lệ "$type" (cho phép: ${questionTypes.join(', ')})');
    }
    return null;
  }

  static Question? fromJson(Map<String, Object?> json,
          {String file = 'data/questions.json', String path = '', ErrorSink? sink}) =>
      read(JsonObj(json, file, path, sink ?? ErrorSink(throwOnFirst: true)));

  Map<String, Object?> toJson() => {
        'uid': uid,
        'exam_uid': examUid,
        'section_id': sectionId,
        'mondai_index': mondaiIndex,
        'order_index': orderIndex,
        'question_type': type,
        'score_group': scoreGroup,
        'points': points,
        'explanation_vi': explanationVi,
        'linked_uids': linkedUids,
        ...payloadJson(),
      };

  Map<String, Object?> payloadJson();
}

class McqQuestion extends Question {
  McqQuestion._(JsonObj r)
      : promptJp = r.str('prompt_jp'),
        options = r.strList('options', required: true),
        correctIndex = r.integer('correct_index'),
        super(
          uid: r.str('uid'),
          examUid: r.strOrNull('exam_uid'),
          sectionId: r.strOrNull('section_id'),
          mondaiIndex: r.integer('mondai_index'),
          orderIndex: r.integer('order_index'),
          scoreGroup: r.strOrNull('score_group'),
          points: r.intOr('points', 1),
          explanationVi: r.str('explanation_vi'),
          linkedUids: r.strList('linked_uids'),
        );

  static McqQuestion _read(JsonObj r) => McqQuestion._(r);

  final String promptJp;
  final List<String> options;
  final int correctIndex;

  @override
  String get type => 'mcq';
  @override
  int get correctAnswer => correctIndex;
  @override
  Map<String, Object?> payloadJson() => {'prompt_jp': promptJp, 'options': options, 'correct_index': correctIndex};
}

class StarOrderQuestion extends Question {
  StarOrderQuestion._(JsonObj r)
      : promptPrefix = r.str('prompt_prefix', allowEmpty: true),
        promptSuffix = r.str('prompt_suffix', allowEmpty: true),
        pieces = r.strList('pieces', required: true),
        starPosition = r.integer('star_position'),
        correctOrder = r.intList('correct_order', required: true),
        super(
          uid: r.str('uid'),
          examUid: r.strOrNull('exam_uid'),
          sectionId: r.strOrNull('section_id'),
          mondaiIndex: r.integer('mondai_index'),
          orderIndex: r.integer('order_index'),
          scoreGroup: r.strOrNull('score_group'),
          points: r.intOr('points', 1),
          explanationVi: r.str('explanation_vi'),
          linkedUids: r.strList('linked_uids'),
        );

  static StarOrderQuestion _read(JsonObj r) => StarOrderQuestion._(r);

  final String promptPrefix, promptSuffix;
  final List<String> pieces;

  /// Ô (0–3) mang dấu ★.
  final int starPosition;

  /// Hoán vị 4 chỉ số của [pieces]: `correctOrder[i]` = mảnh nằm ở ô thứ i.
  final List<int> correctOrder;

  @override
  String get type => 'star_order';
  @override
  int get correctAnswer =>
      starPosition >= 0 && starPosition < correctOrder.length ? correctOrder[starPosition] : -1;
  @override
  Map<String, Object?> payloadJson() => {
        'prompt_prefix': promptPrefix,
        'prompt_suffix': promptSuffix,
        'pieces': pieces,
        'star_position': starPosition,
        'correct_order': correctOrder,
      };
}

class ReadingMcqQuestion extends Question {
  ReadingMcqQuestion._(JsonObj r)
      : passageUid = r.str('passage_uid'),
        promptJp = r.str('prompt_jp'),
        options = r.strList('options', required: true),
        correctIndex = r.integer('correct_index'),
        super(
          uid: r.str('uid'),
          examUid: r.strOrNull('exam_uid'),
          sectionId: r.strOrNull('section_id'),
          mondaiIndex: r.integer('mondai_index'),
          orderIndex: r.integer('order_index'),
          scoreGroup: r.strOrNull('score_group'),
          points: r.intOr('points', 1),
          explanationVi: r.str('explanation_vi'),
          linkedUids: r.strList('linked_uids'),
        );

  static ReadingMcqQuestion _read(JsonObj r) => ReadingMcqQuestion._(r);

  final String passageUid, promptJp;
  final List<String> options;
  final int correctIndex;

  @override
  String get type => 'reading_mcq';
  @override
  int get correctAnswer => correctIndex;
  @override
  Map<String, Object?> payloadJson() =>
      {'passage_uid': passageUid, 'prompt_jp': promptJp, 'options': options, 'correct_index': correctIndex};
}

class ListeningMcqQuestion extends Question {
  ListeningMcqQuestion._(JsonObj r)
      : audioRef = r.str('audio_ref'),
        imageRef = r.strOrNull('image_ref'),
        promptJp = r.strOrNull('prompt_jp'),
        options = r.strList('options', required: true),
        correctIndex = r.integer('correct_index'),
        scriptJp = r.str('script_jp'),
        scriptVi = r.str('script_vi'),
        super(
          uid: r.str('uid'),
          examUid: r.strOrNull('exam_uid'),
          sectionId: r.strOrNull('section_id'),
          mondaiIndex: r.integer('mondai_index'),
          orderIndex: r.integer('order_index'),
          scoreGroup: r.strOrNull('score_group'),
          points: r.intOr('points', 1),
          explanationVi: r.str('explanation_vi'),
          linkedUids: r.strList('linked_uids'),
        );

  static ListeningMcqQuestion _read(JsonObj r) => ListeningMcqQuestion._(r);

  final String audioRef, scriptJp, scriptVi;
  final String? imageRef, promptJp;
  final List<String> options;
  final int correctIndex;

  @override
  String get type => 'listening_mcq';
  @override
  int get correctAnswer => correctIndex;
  @override
  Map<String, Object?> payloadJson() => {
        'audio_ref': audioRef,
        'image_ref': imageRef,
        'prompt_jp': promptJp,
        'options': options,
        'correct_index': correctIndex,
        'script_jp': scriptJp,
        'script_vi': scriptVi,
      };
}
