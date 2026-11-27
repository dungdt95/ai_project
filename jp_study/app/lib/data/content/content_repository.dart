import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:jpack_core/jpack_core.dart';

import '../content_db/content_database.dart';
import '../quiz/quiz_item.dart';
import 'study_models.dart';

/// Đọc nội dung học từ `content.db`. CHỈ trả nội dung của gói đang bật (`is_enabled = 1`);
/// widget không gọi Drift trực tiếp (DEV_RULES §2.4).
class ContentRepository {
  ContentRepository(this._db);

  final ContentDatabase _db;

  Future<List<PackRow>> enabledPacks() =>
      (_db.select(_db.packs)
            ..where((t) => t.isEnabled.equals(true))
            ..orderBy([(t) => OrderingTerm.asc(t.name)]))
          .get();

  Future<Map<String, PackRow>> _enabledPackMap() async => {for (final p in await enabledPacks()) p.packId: p};

  /// Bài học của các gói đang bật, lọc theo gói/cấp JLPT; sắp theo gói rồi `order_index`.
  Future<List<LessonSummary>> lessons({LessonFilter filter = const LessonFilter()}) async {
    final packs = await _enabledPackMap();
    final ids = [
      for (final p in packs.values)
        if ((filter.packId == null || p.packId == filter.packId) &&
            (filter.jlptLevel == null || p.jlptLevel == filter.jlptLevel))
          p.packId,
    ];
    if (ids.isEmpty) return const [];
    final rows = await (_db.select(_db.lessons)..where((t) => t.packId.isIn(ids))).get();
    final vc = await _countByLesson(_db.vocabs, _db.vocabs.lessonUid, _db.vocabs.packId, ids);
    final kc = await _countByLesson(_db.kanjis, _db.kanjis.lessonUid, _db.kanjis.packId, ids);
    final gc = await _countByLesson(_db.grammars, _db.grammars.lessonUid, _db.grammars.packId, ids);
    final out = [
      for (final l in rows)
        LessonSummary(
          lesson: l,
          pack: packs[l.packId]!,
          vocabCount: vc[l.uid] ?? 0,
          kanjiCount: kc[l.uid] ?? 0,
          grammarCount: gc[l.uid] ?? 0,
        ),
    ];
    out.sort((a, b) {
      final byPack = a.pack.name.compareTo(b.pack.name);
      if (byPack != 0) return byPack;
      final byOrder = a.lesson.orderIndex.compareTo(b.lesson.orderIndex);
      return byOrder != 0 ? byOrder : a.lesson.uid.compareTo(b.lesson.uid);
    });
    return out;
  }

  Future<Map<String, int>> _countByLesson(
    ResultSetImplementation<HasResultSet, dynamic> table,
    GeneratedColumn<String> lessonCol,
    GeneratedColumn<String> packCol,
    List<String> packIds,
  ) async {
    final cnt = lessonCol.count();
    final q = _db.selectOnly(table)
      ..addColumns([lessonCol, cnt])
      ..where(packCol.isIn(packIds) & lessonCol.isNotNull())
      ..groupBy([lessonCol]);
    final rows = await q.get();
    return {for (final r in rows) r.read(lessonCol)!: r.read(cnt) ?? 0};
  }

  /// Nội dung một bài; `null` nếu bài không tồn tại hoặc gói của nó đang tắt.
  Future<LessonContent?> lessonContent(String lessonUid) async {
    final lesson = await (_db.select(_db.lessons)..where((t) => t.uid.equals(lessonUid))).getSingleOrNull();
    if (lesson == null) return null;
    final pack = (await _enabledPackMap())[lesson.packId];
    if (pack == null) return null;
    final v =
        await (_db.select(_db.vocabs)
              ..where((t) => t.lessonUid.equals(lessonUid))
              ..orderBy([(t) => OrderingTerm.asc(t.uid)]))
            .get();
    final k =
        await (_db.select(_db.kanjis)
              ..where((t) => t.lessonUid.equals(lessonUid))
              ..orderBy([(t) => OrderingTerm.asc(t.uid)]))
            .get();
    final g =
        await (_db.select(_db.grammars)
              ..where((t) => t.lessonUid.equals(lessonUid))
              ..orderBy([(t) => OrderingTerm.asc(t.uid)]))
            .get();
    return LessonContent(
      lesson: lesson,
      pack: pack,
      vocabs: [for (final r in v) _vocab(r, pack.mediaDir)],
      kanjis: [for (final r in k) _kanji(r)],
      grammars: [for (final r in g) _grammar(r, pack.mediaDir)],
    );
  }

  Future<VocabItem?> vocab(String uid) async {
    final r = await (_db.select(_db.vocabs)..where((t) => t.uid.equals(uid))).getSingleOrNull();
    final pack = r == null ? null : (await _enabledPackMap())[r.packId];
    return r == null || pack == null ? null : _vocab(r, pack.mediaDir);
  }

  Future<KanjiItem?> kanji(String uid) async {
    final r = await (_db.select(_db.kanjis)..where((t) => t.uid.equals(uid))).getSingleOrNull();
    if (r == null || !(await _enabledPackMap()).containsKey(r.packId)) return null;
    return _kanji(r);
  }

  Future<GrammarItem?> grammar(String uid) async {
    final r = await (_db.select(_db.grammars)..where((t) => t.uid.equals(uid))).getSingleOrNull();
    final pack = r == null ? null : (await _enabledPackMap())[r.packId];
    return r == null || pack == null ? null : _grammar(r, pack.mediaDir);
  }

  /// Bài tập luyện (câu `exam_uid = null`) có `linked_uids` chứa một trong [itemUids]; sắp theo `order_index`.
  Future<List<Question>> exercisesLinkedTo(Set<String> itemUids) async {
    if (itemUids.isEmpty) return const [];
    final ids = (await _enabledPackMap()).keys.toList();
    if (ids.isEmpty) return const [];
    final rows =
        await (_db.select(_db.questions)
              ..where((t) => t.packId.isIn(ids) & t.examUid.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.mondaiIndex), (t) => OrderingTerm.asc(t.orderIndex)]))
            .get();
    final out = <Question>[];
    for (final r in rows) {
      if (!_stringList(r.linkedUidsJson).any(itemUids.contains)) continue;
      final q = _question(r);
      if (q != null) out.add(q);
    }
    return out;
  }

  Future<List<Question>> exercisesForGrammar(String grammarUid) => exercisesLinkedTo({grammarUid});

  /// Bài tập của mọi mẫu ngữ pháp thuộc bài.
  Future<List<Question>> exercisesForLesson(String lessonUid) async {
    final g = await (_db.select(_db.grammars)..where((t) => t.lessonUid.equals(lessonUid))).get();
    return exercisesLinkedTo({for (final x in g) x.uid});
  }

  // ------------------------------------------------------------- M3: ôn tập / quiz
  /// `uid -> loại` (`vocab`/`kanji`/`grammar`) của mọi mục thuộc gói đang bật.
  /// Lọc theo [packId] / [lessonUid] khi cần (dùng cho Cram Mode).
  Future<Map<String, String>> enabledItemTypes({String? packId, String? lessonUid}) async {
    final ids = [
      for (final p in await enabledPacks())
        if (packId == null || p.packId == packId) p.packId,
    ];
    if (ids.isEmpty) return const {};
    return _itemTypes(packIds: ids, lessonUid: lessonUid);
  }

  /// Tiến độ theo gói đang bật (Home M6.7): `packId -> uid` của mọi từ vựng/Kanji/ngữ pháp trong gói.
  Future<Map<String, Set<String>>> enabledPackItemUids() async {
    final ids = [for (final p in await enabledPacks()) p.packId];
    if (ids.isEmpty) return const {};
    final out = {for (final id in ids) id: <String>{}};
    final tables = <(ResultSetImplementation<HasResultSet, dynamic>, GeneratedColumn<String>, GeneratedColumn<String>)>[
      (_db.vocabs, _db.vocabs.uid, _db.vocabs.packId),
      (_db.kanjis, _db.kanjis.uid, _db.kanjis.packId),
      (_db.grammars, _db.grammars.uid, _db.grammars.packId),
    ];
    for (final (table, uidCol, packCol) in tables) {
      final q = _db.selectOnly(table)
        ..addColumns([uidCol, packCol])
        ..where(packCol.isIn(ids));
      for (final r in await q.get()) {
        out[r.read(packCol)!]?.add(r.read(uidCol)!);
      }
    }
    return out;
  }

  /// Loại của các [uids] trong mọi gói đã cài (kể cả gói đang tắt); uid không còn thì vắng mặt.
  Future<Map<String, String>> itemTypesOf(Iterable<String> uids) {
    final list = uids.toSet().toList();
    return list.isEmpty ? Future.value(const {}) : _itemTypes(uids: list);
  }

  Future<Map<String, String>> _itemTypes({List<String>? packIds, List<String>? uids, String? lessonUid}) async {
    final out = <String, String>{};
    final tables =
        <
          (
            ResultSetImplementation<HasResultSet, dynamic>,
            GeneratedColumn<String>,
            GeneratedColumn<String>,
            GeneratedColumn<String>,
            String,
          )
        >[
          (_db.vocabs, _db.vocabs.uid, _db.vocabs.packId, _db.vocabs.lessonUid, 'vocab'),
          (_db.kanjis, _db.kanjis.uid, _db.kanjis.packId, _db.kanjis.lessonUid, 'kanji'),
          (_db.grammars, _db.grammars.uid, _db.grammars.packId, _db.grammars.lessonUid, 'grammar'),
        ];
    for (final (table, uidCol, packCol, lessonCol, type) in tables) {
      Expression<bool> where = const Constant(true);
      if (packIds != null) where = where & packCol.isIn(packIds);
      if (uids != null) where = where & uidCol.isIn(uids);
      if (lessonUid != null) where = where & lessonCol.equals(lessonUid);
      final q = _db.selectOnly(table)
        ..addColumns([uidCol])
        ..where(where);
      for (final r in await q.get()) {
        out[r.read(uidCol)!] = type;
      }
    }
    return out;
  }

  /// Từ vựng + Kanji của gói đang bật (hoặc riêng [packId]) làm nguồn sinh Quick Quiz.
  Future<List<QuizItem>> quizItems({String? packId}) async {
    final ids = [
      for (final p in await enabledPacks())
        if (packId == null || p.packId == packId) p.packId,
    ];
    if (ids.isEmpty) return const [];
    final v = await (_db.select(_db.vocabs)..where((t) => t.packId.isIn(ids))).get();
    final k = await (_db.select(_db.kanjis)..where((t) => t.packId.isIn(ids))).get();
    return [
      for (final r in v)
        QuizItem(
          uid: r.uid,
          type: 'vocab',
          packId: r.packId,
          word: r.word,
          meaning: r.meaningVi,
          reading: r.reading == r.word || r.reading.isEmpty ? null : r.reading,
          readings: {r.reading},
        ),
      for (final r in k) _quizKanji(r),
    ];
  }

  static QuizItem _quizKanji(KanjiRow r) {
    final kun = _stringList(r.kunyomiJson), on = _stringList(r.onyomiJson);
    return QuizItem(
      uid: r.uid,
      type: 'kanji',
      packId: r.packId,
      word: r.character,
      meaning: r.meaningVi,
      reading: kun.isNotEmpty ? kun.first : (on.isNotEmpty ? on.first : null),
      readings: {...kun, ...on},
    );
  }

  /// Câu hỏi theo uid (bài tập luyện hay câu trong đề) của gói đang bật; `null` nếu không còn.
  Future<Question?> question(String uid) async {
    final r = await (_db.select(_db.questions)..where((t) => t.uid.equals(uid))).getSingleOrNull();
    if (r == null || !(await _enabledPackMap()).containsKey(r.packId)) return null;
    return _question(r);
  }

  // ---------------------------------------------------------------- parse
  static Question? _question(QuestionRow r) {
    try {
      final json = jsonDecode(r.payloadJson);
      return json is Map<String, Object?> ? Question.fromJson(json) : null;
    } on Object {
      return null; // dữ liệu hỏng: bỏ qua câu này thay vì làm sập màn học
    }
  }

  static VocabItem _vocab(VocabRow r, String mediaDir) =>
      VocabItem(row: r, examples: _examples(r.examplesJson), mediaDir: mediaDir);

  static GrammarItem _grammar(GrammarRow r, String mediaDir) =>
      GrammarItem(row: r, examples: _examples(r.examplesJson), mediaDir: mediaDir, extras: _extras(r.extrasJson));

  /// Đọc `extras_json`; NULL/hỏng/không hợp lệ → `null` (lùi về 3 tab M8, không làm sập màn học).
  static GrammarExtras? _extras(String? json) {
    if (json == null) return null;
    try {
      final v = jsonDecode(json);
      if (v is! Map<String, Object?>) return null;
      return GrammarExtras.fromJson(v, file: 'grammars.extras_json');
    } on Object {
      return null;
    }
  }

  static KanjiItem _kanji(KanjiRow r) => KanjiItem(
    row: r,
    onyomi: _stringList(r.onyomiJson),
    kunyomi: _stringList(r.kunyomiJson),
    radicals: _stringList(r.radicalsJson),
  );

  static List<String> _stringList(String json) {
    try {
      final v = jsonDecode(json);
      return v is List
          ? [
              for (final e in v)
                if (e is String) e,
            ]
          : const [];
    } on FormatException {
      return const [];
    }
  }

  static List<Example> _examples(String json) {
    try {
      final v = jsonDecode(json);
      if (v is! List) return const [];
      return [
        for (final e in v)
          if (e is Map && e['jp'] is String && e['vi'] is String)
            Example(
              jp: e['jp'] as String,
              vi: e['vi'] as String,
              audioRef: e['audio_ref'] as String?,
              highlight: e['highlight'] as String?,
            ),
      ];
    } on FormatException {
      return const [];
    }
  }
}
