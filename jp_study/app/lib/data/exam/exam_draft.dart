import 'dart:convert';

/// Ảnh chụp trạng thái bài thi để lưu vào `exam_sessions` (không phụ thuộc Drift/Flutter).
/// Ánh xạ cột: `current_section_id`, `section_started_at_json` ({sectionId: epochMs}), `answers_json`,
/// `flags_json` = `{"flags":[uid], "played":[uid], "cursor":uid, "ended_at":epochMs}`
/// (dùng lại cột JSON sẵn có, không đổi schema; đọc được cả dạng cũ là mảng uid cờ).
class ExamDraft {
  const ExamDraft({
    required this.currentSectionId,
    required this.sectionStartedAt,
    required this.answers,
    required this.flags,
    required this.played,
    required this.cursor,
    required this.endedAt,
  });

  final String? currentSectionId;
  final Map<String, int> sectionStartedAt;
  final Map<String, Object?> answers;
  final Set<String> flags, played;

  /// Câu đang xem.
  final String? cursor;

  /// Mốc đã kết thúc bài (hết phần cuối / bấm nộp); `null` = còn đang làm.
  final int? endedAt;

  String get sectionStartedAtJson => jsonEncode(sectionStartedAt);
  String get answersJson => jsonEncode(answers);
  String get flagsJson => jsonEncode({
    'flags': flags.toList()..sort(),
    'played': played.toList()..sort(),
    'cursor': cursor,
    'ended_at': endedAt,
  });

  /// Đọc từ các cột; JSON hỏng/kiểu lạ được bỏ qua thay vì ném lỗi (nháp hỏng không được làm sập app).
  factory ExamDraft.fromColumns({
    required String? currentSectionId,
    required String sectionStartedAtJson,
    required String answersJson,
    required String flagsJson,
  }) {
    final started = <String, int>{};
    final sa = _decode(sectionStartedAtJson);
    if (sa is Map) {
      sa.forEach((k, v) {
        if (k is String && v is int) started[k] = v;
      });
    }
    final answers = <String, Object?>{};
    final an = _decode(answersJson);
    if (an is Map) {
      an.forEach((k, v) {
        if (k is String && (v is int || v is List)) answers[k] = v;
      });
    }
    final fl = _decode(flagsJson);
    Set<String> strs(Object? v) => v is List
        ? {
            for (final e in v)
              if (e is String) e,
          }
        : <String>{};
    if (fl is Map) {
      return ExamDraft(
        currentSectionId: currentSectionId,
        sectionStartedAt: started,
        answers: answers,
        flags: strs(fl['flags']),
        played: strs(fl['played']),
        cursor: fl['cursor'] is String ? fl['cursor'] as String : null,
        endedAt: fl['ended_at'] is int ? fl['ended_at'] as int : null,
      );
    }
    return ExamDraft(
      currentSectionId: currentSectionId,
      sectionStartedAt: started,
      answers: answers,
      flags: strs(fl),
      played: <String>{},
      cursor: null,
      endedAt: null,
    );
  }

  static Object? _decode(String s) {
    try {
      return jsonDecode(s);
    } on FormatException {
      return null;
    }
  }
}
