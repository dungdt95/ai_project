import 'dart:convert';

import '../errors.dart';
import '../io/pack_file_system.dart';
import '../json_obj.dart';
import '../models/content.dart';
import '../models/exam.dart';
import '../models/manifest.dart';
import '../models/question.dart';
import 'content_checks.dart';
import 'context.dart';
import 'exam_checks.dart';
import 'pack_content.dart';

final _semverRe = RegExp(r'^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$');

/// Kiểm một gói theo spec v1 trên [fs] (thư mục nguồn, thư mục giải nén hoặc bộ nhớ).
/// Gom MỌI lỗi (không dừng ở lỗi đầu tiên). [requireCounts] = true khi kiểm file đã build:
/// manifest phải có `counts` và khớp thực tế; nếu `counts` có mặt thì luôn được kiểm khớp.
ValidationResult validatePack(PackFileSystem fs, {bool requireCounts = false}) {
  final sink = ErrorSink();
  final c = ValidationContext(fs, sink);

  final manifestJson = _loadJson(fs, 'manifest.json', sink, required: true);
  final manifestObj = manifestJson == null ? null : JsonObj.from(manifestJson, 'manifest.json', '', sink);
  if (manifestObj == null) {
    return ValidationResult(errors: sink.errors, warnings: sink.warnings, content: null);
  }
  final manifest = PackManifest.read(manifestObj);
  _checkManifest(c, manifest);

  final lessons = _readList(fs, 'data/lessons.json', sink, Lesson.read);
  final vocabs = _readList(fs, 'data/vocab.json', sink, Vocab.read);
  final kanjis = _readList(fs, 'data/kanji.json', sink, Kanji.read);
  final grammars = _readList(fs, 'data/grammar.json', sink, Grammar.read);
  final exams = _readList(fs, 'data/exams.json', sink, Exam.read);
  final passages = <Passage>[];
  final questions = <Question>[];
  final qIndices = <int>[];
  _readQuestionsFile(fs, sink, passages, questions, qIndices);

  checkLessons(c, lessons);
  final lessonUids = {for (final l in lessons) l.uid};
  checkVocabs(c, vocabs, lessonUids);
  checkKanjis(c, kanjis, lessonUids);
  checkGrammars(c, grammars, lessonUids);
  checkExams(c, exams);
  checkPassages(c, passages, {for (final e in exams) e.uid});
  checkQuestions(c, questions, qIndices, exams, passages);
  _checkLinkedUids(c, questions, qIndices);

  final content = PackContent(
    manifest: manifest,
    lessons: lessons,
    vocabs: vocabs,
    kanjis: kanjis,
    grammars: grammars,
    exams: exams,
    passages: passages,
    questions: questions,
    mediaRefs: c.mediaRefs.toList()..sort(),
  );

  final declared = manifest.counts;
  if (declared == null) {
    if (requireCounts) c.error('manifest.json', 'counts', 'gói đã build phải có counts');
  } else {
    for (final d in declared.diff(content.counts)) {
      c.error('manifest.json', 'counts', 'số lượng không khớp — $d');
    }
  }
  return ValidationResult(errors: sink.errors, warnings: sink.warnings, content: content);
}

void _checkManifest(ValidationContext c, PackManifest m) {
  const f = 'manifest.json';
  if (m.schemaVersion != supportedSchemaVersion) {
    c.error(f, 'schema_version', 'schema_version ${m.schemaVersion} không được hỗ trợ (hỗ trợ: $supportedSchemaVersion)');
  }
  if (m.minAppSchema > supportedSchemaVersion) {
    c.error(f, 'min_app_schema', 'gói yêu cầu app schema ≥ ${m.minAppSchema}, bản này chỉ hỗ trợ $supportedSchemaVersion');
  }
  c.checkId(f, 'pack_id', m.packId, label: 'pack_id');
  if (m.packId.contains('__')) {
    // App dùng hậu tố `__staging`/`__old` cho thư mục tạm; cấm `__` để không nhầm thư mục gói thật là rác.
    c.error(f, 'pack_id', 'pack_id "${m.packId}" không được chứa "__" (hai dấu gạch dưới liền nhau)');
  }
  if (m.version.isNotEmpty && !_semverRe.hasMatch(m.version)) {
    c.error(f, 'version', 'version "${m.version}" không phải semver (vd 1.0.0)');
  }
  if (m.packType.isNotEmpty && !packTypes.contains(m.packType)) {
    c.error(f, 'pack_type', 'pack_type "${m.packType}" không hợp lệ (cho phép: ${packTypes.join(', ')})');
  }
  if (m.jlptLevel != null && !jlptLevels.contains(m.jlptLevel)) {
    c.error(f, 'jlpt_level', 'jlpt_level "${m.jlptLevel}" không hợp lệ (N5…N1 hoặc null)');
  }
  if (m.createdAt.isNotEmpty && DateTime.tryParse(m.createdAt) == null) {
    c.error(f, 'created_at', 'created_at "${m.createdAt}" không phải thời gian ISO 8601');
  }
}

/// `linked_uids` được phép trỏ sang gói khác nên chỉ cảnh báo nếu không thấy trong gói này.
void _checkLinkedUids(ValidationContext c, List<Question> questions, List<int> indices) {
  for (var i = 0; i < questions.length; i++) {
    final links = questions[i].linkedUids;
    for (var k = 0; k < links.length; k++) {
      if (!c.uidOwner.containsKey(links[k])) {
        c.warn('data/questions.json', 'questions[${indices[i]}].linked_uids[$k]', 'uid "${links[k]}" không có trong gói này (có thể thuộc gói khác)');
      }
    }
  }
}

Object? _loadJson(PackFileSystem fs, String file, ErrorSink sink, {bool required = false}) {
  if (!fs.exists(file)) {
    if (required) sink.error(file, '', 'thiếu file bắt buộc');
    return null;
  }
  try {
    return jsonDecode(fs.readString(file));
  } on FormatException catch (e) {
    sink.error(file, '', 'JSON không hợp lệ: ${e.message}');
  } on Object catch (e) {
    sink.error(file, '', 'không đọc được file: $e');
  }
  return null;
}

/// File thiếu = mảng rỗng (theo spec).
List<T> _readList<T>(PackFileSystem fs, String file, ErrorSink sink, T Function(JsonObj) read) {
  final json = _loadJson(fs, file, sink);
  if (json == null) return const [];
  if (json is! List) {
    sink.error(file, '', 'phải là mảng JSON (nhận được ${typeName(json)})');
    return const [];
  }
  final out = <T>[];
  for (var i = 0; i < json.length; i++) {
    final o = JsonObj.from(json[i], file, '[$i]', sink);
    if (o != null) out.add(read(o));
  }
  return out;
}

void _readQuestionsFile(
  PackFileSystem fs,
  ErrorSink sink,
  List<Passage> passages,
  List<Question> questions,
  List<int> indices,
) {
  const file = 'data/questions.json';
  final json = _loadJson(fs, file, sink);
  if (json == null) return;
  final root = JsonObj.from(json, file, '', sink);
  if (root == null) return;
  passages.addAll(root.objList('passages').map(Passage.read));
  final objs = root.objList('questions');
  for (var i = 0; i < objs.length; i++) {
    final o = objs[i];
    final q = Question.read(o);
    if (q != null) {
      questions.add(q);
      indices.add(i);
    }
  }
}
