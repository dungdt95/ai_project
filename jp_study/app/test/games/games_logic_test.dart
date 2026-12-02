import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/games/activity_repository.dart';
import 'package:jpstudy/data/games/boss.dart';
import 'package:jpstudy/data/games/conj_question.dart';
import 'package:jpstudy/data/games/game_content_repository.dart';
import 'package:jpstudy/data/games/kanji_wall.dart';
import 'package:jpstudy/data/games/kanji_wall_repository.dart';
import 'package:jpstudy/data/games/speed_match.dart';
import 'package:jpstudy/data/games/timed_round.dart';
import 'package:jpstudy/data/mistakes/mistake_question_resolver.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/quiz/quiz_item.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';

import '../support/pack_fixtures.dart';

void main() {
  group('TimedRound (theo mốc thời gian, không đếm tick)', () {
    const r = TimedRound(startMs: 1000);

    test('còn lại / hết giờ tính từ mốc bắt đầu', () {
      expect(r.remainingMs(1000), 60000);
      expect(r.remainingMs(31000), 30000);
      expect(r.remainingSeconds(1001), 60);
      expect(r.remainingSeconds(60500), 1);
      expect(r.isOver(60999), isFalse);
      expect(r.isOver(61000), isTrue);
      expect(r.isOver(999999), isTrue);
      expect(r.remainingMs(999999), 0);
    });

    test('đồng hồ lùi không cộng thêm giờ; elapsed kẹp trong [0, duration]', () {
      expect(r.remainingMs(0), 60000);
      expect(r.elapsedMs(0), 0);
      expect(r.elapsedMs(31000), 30000);
      expect(r.elapsedMs(500000), 60000);
    });

    test('quay lại sau khi ra nền: vẫn tính đúng từ mốc đã lưu', () {
      // Không có tick nào ở giữa nhưng 45 s đã trôi.
      expect(r.remainingMs(1000 + 45000), 15000);
    });
  });

  group('isNewRecord', () {
    test('điểm > 0 và cao hơn kỷ lục cũ', () {
      expect(isNewRecord(previousBest: null, score: 5), isTrue);
      expect(isNewRecord(previousBest: 5, score: 6), isTrue);
      expect(isNewRecord(previousBest: 5, score: 5), isFalse, reason: 'bằng kỷ lục chưa phải phá');
      expect(isNewRecord(previousBest: 5, score: 3), isFalse);
      expect(isNewRecord(previousBest: null, score: 0), isFalse, reason: '0 điểm không phải kỷ lục');
    });
  });

  group('phân loại màu Kanji (ngưỡng 7/30 ngày)', () {
    KanjiTier c(int? state, double? s) => classifyKanji(state: state, stability: s);

    test('chưa có thẻ / thẻ mới → xám', () {
      expect(c(null, null), KanjiTier.unseen);
      expect(c(SrsStates.newCard, 0), KanjiTier.unseen);
    });

    test('learning / relearning → vàng, kể cả khi stability lớn', () {
      expect(c(SrsStates.learning, 0.5), KanjiTier.learning);
      expect(c(SrsStates.relearning, 50), KanjiTier.learning);
    });

    test('review: stability > 7 → xanh dương; > 30 → xanh ngọc; còn lại vàng', () {
      expect(c(SrsStates.review, 0), KanjiTier.learning);
      expect(c(SrsStates.review, 6.99), KanjiTier.learning);
      expect(c(SrsStates.review, 7), KanjiTier.learning, reason: 'đúng 7 ngày chưa đạt (cần > 7)');
      expect(c(SrsStates.review, 7.01), KanjiTier.recalled);
      expect(c(SrsStates.review, 30), KanjiTier.recalled, reason: 'đúng 30 ngày chưa là xanh ngọc');
      expect(c(SrsStates.review, 30.01), KanjiTier.mastered);
      expect(c(SrsStates.review, 400), KanjiTier.mastered);
    });

    test('tóm tắt: "đã nhớ" = recalled + mastered; isComplete khi phủ xanh 100%', () {
      final s = KanjiWallSummary.of([KanjiTier.unseen, KanjiTier.learning, KanjiTier.recalled, KanjiTier.mastered]);
      expect((s.total, s.remembered, s.isComplete), (4, 2, false));
      expect(KanjiWallSummary.of([KanjiTier.recalled, KanjiTier.mastered]).isComplete, isTrue);
      expect(KanjiWallSummary.of(const []).isComplete, isFalse);
    });
  });

  group('SpeedMatchGame', () {
    List<MatchCard> pool(int n) => [
      for (var i = 1; i <= n; i++) MatchCard(uid: 'k$i', character: '字$i', label: 'NGHĨA$i'),
    ];

    int tileOf(SpeedMatchGame g, String uid, {required bool kanji}) =>
        g.tiles.indexWhere((t) => t.pairUid == uid && t.isKanji == kanji);

    test('cần ≥ 6 chữ khác nhau; bỏ trùng chữ/nhãn', () {
      expect(SpeedMatchGame.canPlay(pool(5)), isFalse);
      expect(SpeedMatchGame.canPlay(pool(6)), isTrue);
      expect(() => SpeedMatchGame(pool: pool(5), random: Random(1)), throwsArgumentError);
      final dup = [...pool(5), const MatchCard(uid: 'x', character: '字1', label: 'KHÁC')];
      expect(SpeedMatchGame.canPlay(dup), isFalse, reason: 'trùng chữ 字1 bị loại');
      final dupLabel = [...pool(5), const MatchCard(uid: 'y', character: '別', label: 'NGHĨA1')];
      expect(SpeedMatchGame.canPlay(dupLabel), isFalse);
    });

    test('bảng 12 ô = 6 chữ + 6 nghĩa', () {
      final g = SpeedMatchGame(pool: pool(10), random: Random(3));
      expect(g.tiles, hasLength(12));
      expect(g.tiles.where((t) => t.isKanji), hasLength(6));
      expect({for (final t in g.tiles) t.pairUid}, hasLength(6));
    });

    test('ghép đúng ẩn cặp và +1 điểm; ghép sai không ẩn, không +điểm', () {
      final g = SpeedMatchGame(pool: pool(6), random: Random(3));
      final a = g.tiles.first.pairUid;
      final other = g.tiles.firstWhere((t) => t.pairUid != a).pairUid;
      expect(g.tap(tileOf(g, a, kanji: true)), MatchEvent.selected);
      expect(g.tap(tileOf(g, other, kanji: false)), MatchEvent.mismatch);
      expect((g.score, g.attempts), (0, 1));
      expect(g.matchedTiles, isEmpty);
      expect(g.selected, isNull);

      g.tap(tileOf(g, a, kanji: true));
      expect(g.tap(tileOf(g, a, kanji: false)), MatchEvent.matched);
      expect((g.score, g.attempts, g.matchedTiles.length), (1, 2, 2));
      expect(g.tap(tileOf(g, a, kanji: true)), MatchEvent.ignored, reason: 'ô đã ghép không chạm lại được');
    });

    test('chạm cùng ô bỏ chọn; chạm ô cùng loại đổi lựa chọn (không tính lượt thử); ngoài phạm vi bỏ qua', () {
      final g = SpeedMatchGame(pool: pool(6), random: Random(3));
      expect(g.tap(0), MatchEvent.selected);
      expect(g.tap(0), MatchEvent.deselected);
      final kanji = [
        for (var i = 0; i < 12; i++)
          if (g.tiles[i].isKanji) i,
      ];
      g.tap(kanji[0]);
      expect(g.tap(kanji[1]), MatchEvent.selected);
      expect((g.selected, g.attempts), (kanji[1], 0));
      expect(g.tap(-1), MatchEvent.ignored);
      expect(g.tap(12), MatchEvent.ignored);
    });

    test('hết bảng thì sinh bảng mới, điểm cộng dồn', () {
      final g = SpeedMatchGame(pool: pool(8), random: Random(9));
      for (final uid in {for (final t in g.tiles) t.pairUid}.toList()) {
        g.tap(tileOf(g, uid, kanji: true));
        g.tap(tileOf(g, uid, kanji: false));
      }
      expect((g.score, g.boards), (6, 2));
      expect(g.matchedTiles, isEmpty, reason: 'bảng mới trống');
      expect(g.tiles, hasLength(12));
    });

    test('cùng seed → cùng bảng (tất định)', () {
      List<String> texts(int seed) => [
        for (final t in SpeedMatchGame(pool: pool(12), random: Random(seed)).tiles) t.text,
      ];
      expect(texts(4), texts(4));
      expect(texts(4), isNot(texts(5)));
    });
  });

  group('câu chia thể', () {
    final taberu = ConjWord.tryCreate(vocabUid: 'v1', word: '食べる', meaning: 'ăn', pos: 'Động từ nhóm II')!;
    final kaku = ConjWord.tryCreate(vocabUid: 'v2', word: '書く', meaning: 'viết', pos: 'Động từ nhóm I')!;
    final ookii = ConjWord.tryCreate(vocabUid: 'v3', word: '大きい', meaning: 'to', pos: 'Tính từ -i')!;

    test('uid khứ hồi, kể cả vocab uid có dấu ":"; uid lạ → null', () {
      expect(conjQuestionUid('n5s_v_0044', ConjForm.te), 'conj:n5s_v_0044:te');
      final p = parseConjQuestionUid('conj:n5s_v_0044:masu_neg')!;
      expect((p.vocabUid, p.form), ('n5s_v_0044', ConjForm.masuNeg));
      expect(parseConjQuestionUid('conj:a:b:te')!.vocabUid, 'a:b');
      expect(parseConjQuestionUid('quiz:word_meaning:x'), isNull);
      expect(parseConjQuestionUid('conj:x:khong_co'), isNull);
      expect(parseConjQuestionUid('conj::te'), isNull);
    });

    test('chỉ từ có pos động/tính từ chia được mới thành ConjWord', () {
      expect(ConjWord.tryCreate(vocabUid: 'v', word: '学生', meaning: 'hs', pos: 'Danh từ'), isNull);
      expect(ConjWord.tryCreate(vocabUid: 'v', word: '学生', meaning: 'hs', pos: null), isNull);
      expect(ConjWord.tryCreate(vocabUid: 'v', word: '食べ', meaning: 'x', pos: 'Động từ nhóm II'), isNull);
      expect(
        ConjWord.tryCreate(vocabUid: 'v', word: '来る', meaning: 'đến', pos: 'Động từ nhóm III')?.cls,
        WordClass.kuru,
      );
    });

    test('động từ hiển thị thể ます; hỏi chính thể ます thì hiển thị thể từ điển; tính từ hiển thị thể từ điển', () {
      final q = buildConjQuestion(kaku, ConjForm.te, random: Random(1))!;
      expect(q.promptJp, '書きます → Thể て ?');
      expect(q.options[q.correctIndex], '書いて');
      expect(q.uid, 'conj:v2:te');
      expect(q.linkedUids, ['v2']);
      expect(buildConjQuestion(kaku, ConjForm.masu, random: Random(1))!.promptJp, startsWith('書く →'));
      expect(buildConjQuestion(ookii, ConjForm.adjPast, random: Random(1))!.promptJp, startsWith('大きい →'));
    });

    test('4 lựa chọn khác nhau, đúng 1 đáp án đúng, tất định theo seed', () {
      for (final w in [taberu, kaku, ookii]) {
        for (final f in w.forms) {
          final q = buildConjQuestion(w, f, random: Random(7))!;
          expect(q.options.toSet(), hasLength(4), reason: '${w.word} ${f.id}');
          expect(q.options[q.correctIndex], conjugate(w.word, w.cls, f));
          final again = buildConjQuestion(w, f, random: Random(7))!;
          expect(again.options, q.options);
        }
      }
    });

    test('thể không áp dụng cho từ → null', () {
      expect(buildConjQuestion(ookii, ConjForm.masu, random: Random(1)), isNull);
      final aru = ConjWord.tryCreate(vocabUid: 'va', word: 'ある', meaning: 'có', pos: 'Động từ nhóm I')!;
      expect(buildConjQuestion(aru, ConjForm.potential, random: Random(1)), isNull);
      expect(aru.forms, isNot(contains(ConjForm.potential)));
    });

    test('scope kỷ lục theo bộ lọc thể', () {
      expect(conjScopeKey({}), 'all');
      expect(conjScopeKey({ConjForm.te}), 'form:te');
      expect(conjScopeKey({ConjForm.te, ConjForm.ta}), 'forms:ta,te');
    });
  });

  group('ConjBlitzGame', () {
    final words = [
      ConjWord.tryCreate(vocabUid: 'v1', word: '食べる', meaning: 'ăn', pos: 'Động từ nhóm II')!,
      ConjWord.tryCreate(vocabUid: 'v2', word: '書く', meaning: 'viết', pos: 'Động từ nhóm I')!,
      ConjWord.tryCreate(vocabUid: 'v3', word: '大きい', meaning: 'to', pos: 'Tính từ -i')!,
    ];

    test('lọc theo thể: chỉ ra câu của thể đã chọn', () {
      final g = ConjBlitzGame(words: words, forms: {ConjForm.te}, random: Random(2));
      for (var i = 0; i < 20; i++) {
        final q = g.next()!;
        expect(q.uid, endsWith(':te'));
        expect(q.uid, isNot(contains('v3')), reason: 'tính từ không có thể て động từ');
      }
    });

    test('không có cặp nào → hasQuestions=false, next=null', () {
      expect(ConjBlitzGame(words: words, random: Random(1)).hasQuestions, isTrue);
      expect(ConjBlitzGame(words: const [], random: Random(1)).next(), isNull);
      expect(ConjBlitzGame(words: [words[2]], forms: {ConjForm.te}, random: Random(1)).hasQuestions, isFalse);
    });

    test('không lặp liền kề; cùng seed → cùng chuỗi câu', () {
      List<String> run(int seed) {
        final g = ConjBlitzGame(words: words, random: Random(seed));
        return [for (var i = 0; i < 30; i++) g.next()!.uid];
      }

      final a = run(5);
      expect(a, run(5));
      for (var i = 1; i < a.length; i++) {
        expect(a[i], isNot(a[i - 1]));
      }
    });

    test('record: đếm điểm, số câu đã trả lời và uid câu sai', () {
      final g = ConjBlitzGame(words: words, random: Random(1));
      g.record('conj:v1:te', correct: true);
      g.record('conj:v2:ta', correct: false);
      expect((g.score, g.answered), (1, 2));
      expect(g.wrongUids, ['conj:v2:ta']);
    });
  });

  group('DB: kỷ lục, Kanji Wall, Sổ lỗi sai conj:*, Boss', () {
    late TestEnv env;
    late ContentRepository content;
    late GameContentRepository gameContent;

    setUp(() async {
      env = TestEnv.create();
      content = ContentRepository(env.content);
      gameContent = GameContentRepository(env.content);
      await env.importer.install(await env.buildSample());
    });
    tearDown(() async => env.dispose());

    test('ActivityRepository: kỷ lục = max score theo kind/scope; record báo phá kỷ lục so với lượt TRƯỚC', () async {
      final repo = ActivityRepository(progress: env.progress, clock: env.clock);
      expect(await repo.bestScore(ActivityKind.speedMatch), isNull);
      var o = await repo.record(
        kind: ActivityKind.speedMatch,
        scopeKey: 'all',
        score: 7,
        maxScore: 9,
        durationMs: 60000,
      );
      expect((o.previousBest, o.isNewRecord), (null, true));
      o = await repo.record(kind: ActivityKind.speedMatch, scopeKey: 'all', score: 5, maxScore: 5, durationMs: 60000);
      expect((o.previousBest, o.isNewRecord), (7, false));
      o = await repo.record(kind: ActivityKind.speedMatch, scopeKey: 'all', score: 12, maxScore: 14, durationMs: 60000);
      expect((o.previousBest, o.isNewRecord), (7, true));
      await repo.record(kind: ActivityKind.speedMatch, scopeKey: 'pack:x', score: 99, maxScore: 99, durationMs: 1);
      await repo.record(kind: ActivityKind.conjBlitz, scopeKey: 'all', score: 50, maxScore: 60, durationMs: 1);

      expect(await repo.bestScore(ActivityKind.speedMatch, scopeKey: 'all'), 12);
      expect(await repo.bestScore(ActivityKind.speedMatch, scopeKey: 'pack:x'), 99);
      expect(await repo.bestScore(ActivityKind.speedMatch), 99, reason: 'không chỉ định scope = max mọi scope');
      expect(await repo.bestScore(ActivityKind.conjBlitz, scopeKey: 'all'), 50);
      expect(await repo.bestScore(ActivityKind.boss), isNull);
      expect(await repo.records(ActivityKind.speedMatch, scopePrefix: 'pack:'), hasLength(1));
      expect(await repo.records(ActivityKind.speedMatch), hasLength(4));
    });

    Future<void> addSrs(String uid, String type, {int state = 0, double stability = 0}) => env.progress
        .into(env.progress.srsCards)
        .insert(
          SrsCardsCompanion.insert(
            itemUid: uid,
            itemType: type,
            state: Value(state),
            stability: Value(stability),
            dueAt: 0,
            createdAt: 0,
          ),
        );

    test('KanjiWallRepository: ô theo state/stability; tóm tắt theo gói; KHÔNG ghi srs_cards', () async {
      await addSrs('n5s_k_0001', 'kanji', state: SrsStates.review, stability: 40);
      await addSrs('n5s_k_0002', 'kanji', state: SrsStates.review, stability: 10);
      await addSrs('n5s_k_0003', 'kanji', state: SrsStates.review, stability: 3);
      await addSrs('n5s_k_0004', 'kanji', state: SrsStates.learning, stability: 1);
      await addSrs('n5s_k_0005', 'kanji'); // thẻ mới
      final before = await env.progress.select(env.progress.srsCards).get();

      final repo = KanjiWallRepository(content: gameContent, progress: env.progress);
      final e = await repo.entries();
      expect(e, hasLength(20));
      KanjiTier tier(String uid) => e.firstWhere((x) => x.uid == uid).tier;
      expect(tier('n5s_k_0001'), KanjiTier.mastered);
      expect(tier('n5s_k_0002'), KanjiTier.recalled);
      expect(tier('n5s_k_0003'), KanjiTier.learning);
      expect(tier('n5s_k_0004'), KanjiTier.learning);
      expect(tier('n5s_k_0005'), KanjiTier.unseen);
      expect(tier('n5s_k_0006'), KanjiTier.unseen);
      expect(e.first.character, isNotEmpty);

      final s = (await repo.summaryByPack())['n5_sample']!;
      expect((s.total, s.remembered), (20, 2));
      expect(await repo.entries(packId: 'khong_co'), isEmpty);

      final after = await env.progress.select(env.progress.srsCards).get();
      expect(after, before, reason: 'chỉ đọc srs_cards');
    });

    test('matchPool: Kanji đã có thẻ; thiếu thì bù bằng Kanji của bài đã mở; chưa học gì → rỗng', () async {
      final repo = KanjiWallRepository(content: gameContent, progress: env.progress);
      expect(await repo.matchPool(), isEmpty);

      await addSrs('n5s_k_0001', 'kanji');
      await addSrs('n5s_k_0002', 'kanji');
      var pool = await repo.matchPool();
      expect(pool.length, greaterThanOrEqualTo(6), reason: 'bù bằng Kanji cùng bài n5s_l_02 (7 chữ)');
      expect({for (final c in pool) c.uid}, containsAll(['n5s_k_0001', 'n5s_k_0002']));
      expect(pool.first.label, 'NHẬT');

      // Chỉ có thẻ từ vựng của bài 3 → Kanji của bài 3 được tính là "đã mở" (chưa đủ 6 nên không chơi được).
      await env.progress.delete(env.progress.srsCards).go();
      await addSrs('n5s_v_0021', 'vocab');
      pool = await repo.matchPool();
      final lesson3 = [
        for (final k in await gameContent.kanjis())
          if (k.lessonUid == 'n5s_l_03') k.uid,
      ];
      expect(lesson3, isNotEmpty);
      expect({for (final c in pool) c.uid}, lesson3.toSet());
      expect(SpeedMatchGame.canPlay(pool), isFalse);
    });

    test('Sổ lỗi sai: câu conj:* được dựng lại từ uid (resolver), làm lại đúng → resolved', () async {
      final mistakes = MistakeRepository(
        progress: env.progress,
        clock: env.clock,
        content: content,
        srs: SrsRepository(progress: env.progress, clock: env.clock),
      );
      await mistakes.recordWrong(
        questionUid: 'conj:n5s_v_0044:te',
        source: MistakeSource.drill,
        itemUids: ['n5s_v_0044'],
      );
      await mistakes.recordWrong(
        questionUid: 'conj:n5s_v_9999:te',
        source: MistakeSource.drill,
        itemUids: ['n5s_v_9999'],
      );
      await mistakes.recordWrong(
        questionUid: 'conj:n5s_v_0001:te',
        source: MistakeSource.drill,
        itemUids: ['n5s_v_0001'],
      );
      final resolver = MistakeQuestionResolver(content, random: Random(1));

      final q = (await resolver.resolve((await mistakes.get('conj:n5s_v_0044:te'))!)) as McqQuestion;
      expect(q.uid, 'conj:n5s_v_0044:te');
      expect(q.promptJp, '書きます → Thể て ?');
      expect(q.options[q.correctIndex], '書いて');
      expect(q.linkedUids, ['n5s_v_0044']);

      expect(await resolver.resolve((await mistakes.get('conj:n5s_v_9999:te'))!), isNull, reason: 'từ không còn');
      expect(
        await resolver.resolve((await mistakes.get('conj:n5s_v_0001:te'))!),
        isNull,
        reason: 'danh từ không chia thể',
      );

      // "Đưa vào ôn tập" dùng linked vocab uid, không tạo thẻ cho uid conj:*.
      expect(await mistakes.addToReview((await mistakes.get('conj:n5s_v_0044:te'))!), 1);
      final cards = await env.progress.select(env.progress.srsCards).get();
      expect([for (final c in cards) c.itemUid], ['n5s_v_0044']);
    });

    test('GameContentRepository.conjWords: động từ/tính từ nhận diện từ pos của gói mẫu', () async {
      final words = await gameContent.conjWords();
      expect(words.map((w) => w.word), containsAll(['食べる', '飲む', '行く', '来る', '大きい', '安い']));
      expect(words.where((w) => w.word == '来る').single.cls, WordClass.kuru);
      expect(words.where((w) => w.word == '学生'), isEmpty);
      expect(words, hasLength(15), reason: '9 động từ + 6 tính từ -i');
    });

    group('Boss', () {
      Future<List<BossCluster>> clusters() async =>
          buildBossClusters('n5_sample', (await gameContent.lessonsByPack())['n5_sample']!);

      test('cụm 5 bài theo order_index (gói mẫu: 1 cụm, 80 mục)', () async {
        final c = await clusters();
        expect(c, hasLength(1));
        expect((c.single.index, c.single.scopeKey), (1, 'boss:n5_sample:1'));
        expect(c.single.lessons, hasLength(5));
        expect(c.single.itemUids, hasLength(80));
        expect(c.single.lessons.map((l) => l.orderIndex), [1, 2, 3, 4, 5]);
      });

      test('chia cụm: 12 bài → 5 + 5 + 2; sắp theo order_index rồi uid; rỗng → không cụm', () {
        BossLesson l(int n) => BossLesson(uid: 'l$n', title: 'Bài $n', orderIndex: n, itemUids: {'i$n'});
        final cs = buildBossClusters('p', [for (var n = 12; n >= 1; n--) l(n)]);
        expect(cs.map((c) => c.lessons.length), [5, 5, 2]);
        expect(cs.map((c) => c.index), [1, 2, 3]);
        expect(cs[1].lessons.first.uid, 'l6');
        expect(cs[2].scopeKey, 'boss:p:3');
        expect(buildBossClusters('p', const []), isEmpty);
        expect(cs.last.lessonRange, 'Bài 11 … Bài 12');
      });

      test('mở khoá khi ≥ 80% mục đã có thẻ SRS (biên 79/80%)', () {
        final lessons = [
          BossLesson(uid: 'l1', title: 'B1', orderIndex: 1, itemUids: {for (var i = 0; i < 10; i++) 'i$i'}),
        ];
        final c = buildBossClusters('p', lessons).single;
        expect(bossProgress(c, {for (var i = 0; i < 7; i++) 'i$i'}).unlocked, isFalse);
        expect(bossProgress(c, {for (var i = 0; i < 8; i++) 'i$i'}).unlocked, isTrue);
        expect(bossProgress(c, {for (var i = 0; i < 10; i++) 'i$i', 'khac'}).done, 10, reason: 'chỉ đếm mục của cụm');
        expect(bossProgress(c, const {}).fraction, 0);
        const empty = BossProgress(done: 0, total: 0);
        expect(empty.unlocked, isFalse);
        expect(empty.fraction, 0);
      });

      test('chấm: đạt khi đúng ≥ 80%', () {
        expect(bossPassed(12, 15), isTrue);
        expect(bossPassed(11, 15), isFalse);
        expect(bossPassed(15, 15), isTrue);
        expect(bossPassed(4, 5), isTrue);
        expect(bossPassed(0, 0), isFalse);
      });

      test('đề 15 câu: tất định theo scope_key, câu duy nhất, thuộc cụm, quiz + bài tập', () async {
        final cluster = (await clusters()).single;
        final quizPool = await content.quizItems(packId: 'n5_sample');
        final exercises = await content.exercisesLinkedTo(cluster.itemUids);
        expect(exercises, isNotEmpty, reason: 'gói mẫu có bài tập luyện');

        List<Question> pick() => pickBossQuestions(cluster: cluster, quizPool: quizPool, exercises: exercises);
        final a = pick(), b = pick();
        expect(a, hasLength(bossQuestionCount));
        expect([for (final q in a) q.uid], [for (final q in b) q.uid], reason: 'tất định');
        expect([for (final q in a) q.payloadJson()], [for (final q in b) q.payloadJson()], reason: 'cả lựa chọn');
        expect({for (final q in a) q.uid}, hasLength(15), reason: 'không trùng câu');
        expect(a.where((q) => q.uid.startsWith('quiz:')), isNotEmpty);
        expect(a.where((q) => !q.uid.startsWith('quiz:')), isNotEmpty, reason: 'có câu bài tập của gói');
        expect(a.where((q) => !q.uid.startsWith('quiz:')).length, lessThanOrEqualTo(bossExerciseShare));
        for (final q in a) {
          expect(q.examUid, isNull, reason: 'không lấy câu thuộc đề thi');
          expect(q.linkedUids.any(cluster.itemUids.contains), isTrue);
        }

        final other = BossCluster(packId: 'n5_sample', index: 2, lessons: cluster.lessons);
        final c = pickBossQuestions(cluster: other, quizPool: quizPool, exercises: exercises);
        expect([for (final q in c) q.uid], isNot([for (final q in a) q.uid]), reason: 'seed khác → đề khác');
      });

      test('thiếu nguồn: ít hơn 15 câu nhưng không lỗi; thiếu quiz thì bù thêm câu bài tập', () async {
        final cluster = (await clusters()).single;
        final exercises = await content.exercisesLinkedTo(cluster.itemUids);
        expect(pickBossQuestions(cluster: cluster, quizPool: const [], exercises: const []), isEmpty);

        final usable = exercises.where((q) => q is McqQuestion || q is StarOrderQuestion).length;
        final noQuiz = pickBossQuestions(cluster: cluster, quizPool: const [], exercises: exercises);
        expect(noQuiz, hasLength(usable.clamp(0, bossQuestionCount)));
        expect(noQuiz, isNotEmpty);

        const tiny = [
          QuizItem(uid: 'n5s_v_0001', type: 'vocab', packId: 'n5_sample', word: '私', meaning: 'tôi', reading: 'わたし'),
        ];
        expect(
          pickBossQuestions(cluster: cluster, quizPool: tiny, exercises: const []),
          isEmpty,
          reason: 'không đủ 4 mục khác nhau để sinh nhiễu',
        );
      });
    });
  });
}
