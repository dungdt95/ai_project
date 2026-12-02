import '../errors.dart';
import '../models/content.dart';
import '../models/exam.dart';
import '../models/manifest.dart';
import '../models/question.dart';

/// Toàn bộ dữ liệu một gói đã đọc.
class PackContent {
  const PackContent({
    required this.manifest,
    required this.lessons,
    required this.vocabs,
    required this.kanjis,
    required this.grammars,
    required this.exams,
    required this.passages,
    required this.questions,
    required this.mediaRefs,
  });

  final PackManifest manifest;
  final List<Lesson> lessons;
  final List<Vocab> vocabs;
  final List<Kanji> kanjis;
  final List<Grammar> grammars;
  final List<Exam> exams;
  final List<Passage> passages;
  final List<Question> questions;

  /// Các file media được tham chiếu (và tồn tại), sắp xếp, không trùng.
  final List<String> mediaRefs;

  /// Số liệu thực tế để builder ghi vào manifest.
  PackCounts get counts => PackCounts(
        lessons: lessons.length,
        vocabs: vocabs.length,
        kanjis: kanjis.length,
        grammars: grammars.length,
        exams: exams.length,
        questions: questions.length,
        mediaFiles: mediaRefs.length,
      );
}

class ValidationResult {
  const ValidationResult({required this.errors, required this.warnings, required this.content});

  final List<PackValidationError> errors;
  final List<PackValidationError> warnings;

  /// `null` nếu không đọc nổi manifest.
  final PackContent? content;

  bool get ok => errors.isEmpty;
}
