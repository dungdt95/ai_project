import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/packs/pack_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/srs/fsrs_scheduler.dart';
import 'package:jpstudy/data/srs/review_service.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';

import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late SrsRepository srs;

  setUp(() async {
    env = TestEnv.create();
    srs = SrsRepository(progress: env.progress, clock: env.clock);
    await env.importer.install(await env.buildSample());
  });
  tearDown(() async => env.dispose());

  ReviewService service({int daily = 20, Duration? offset}) => ReviewService(
    progress: env.progress,
    content: ContentRepository(env.content),
    clock: env.clock,
    scheduler: FsrsScheduler(enableFuzzing: false),
    dailyNewCards: daily,
    utcOffset: offset,
  );

  Future<void> addVocab(int n) async {
    for (var i = 1; i <= n; i++) {
      await srs.addCard('n5s_v_${i.toString().padLeft(4, '0')}', 'vocab');
    }
  }

  test('review: cập nhật srs_cards và ghi review_logs (is_cram=false)', () async {
    await addVocab(1);
    final s = service();
    final next = await s.review('n5s_v_0001', SrsRating.good, durationMs: 1234);
    final row = (await env.progress.getSrsCard('n5s_v_0001'))!;
    expect(row.state, next.state);
    expect(row.state, SrsStates.learning);
    expect(row.reps, 1);
    expect(row.dueAt, next.dueAt);
    expect(row.dueAt, greaterThan(env.clock.nowMs()));
    expect(row.lastReviewAt, env.clock.nowMs());
    expect(row.stability, greaterThan(0));
    final logs = await env.progress.select(env.progress.reviewLogs).get();
    expect(logs, hasLength(1));
    expect(logs.single.rating, SrsRating.good);
    expect(logs.single.durationMs, 1234);
    expect(logs.single.isCram, isFalse);
    expect(logs.single.reviewedAt, env.clock.nowMs());
  });

  test('review lỗi (thẻ không tồn tại / rating sai) không ghi gì', () async {
    final s = service();
    await expectLater(s.review('khong_co', SrsRating.good), throwsStateError);
    await addVocab(1);
    expect(() => s.review('n5s_v_0001', 5), throwsArgumentError);
    expect(await env.progress.select(env.progress.reviewLogs).get(), isEmpty);
    expect((await env.progress.getSrsCard('n5s_v_0001'))!.reps, 0);
  });

  test('review lỗi giữa chừng (scheduler ném lỗi) không để lại log hay thay đổi thẻ', () async {
    await addVocab(1);
    final bad = ReviewService(
      progress: env.progress,
      content: ContentRepository(env.content),
      clock: env.clock,
      scheduler: _ThrowingScheduler(),
    );
    await expectLater(bad.review('n5s_v_0001', SrsRating.good), throwsA(isA<FormatException>()));
    expect(await env.progress.select(env.progress.reviewLogs).get(), isEmpty);
    expect((await env.progress.getSrsCard('n5s_v_0001'))!.reps, 0);
  });

  test('hàng đợi: thẻ đến hạn + thẻ mới; thẻ chưa đến hạn không có mặt', () async {
    await addVocab(3);
    final s = service();
    await s.review('n5s_v_0001', SrsRating.good);
    await s.review('n5s_v_0002', SrsRating.easy);
    var q = await s.buildQueue();
    expect(q.due, isEmpty, reason: 'chưa đến hạn');
    expect(q.fresh.map((e) => e.uid), ['n5s_v_0003']);

    env.clock.value = env.clock.value.add(const Duration(minutes: 11));
    q = await s.buildQueue();
    expect(q.due.map((e) => e.uid), ['n5s_v_0001'], reason: 'Good ở bước 1 -> 10 phút');
    env.clock.value = env.clock.value.add(const Duration(days: 400));
    q = await s.buildQueue();
    expect(q.due.map((e) => e.uid).toSet(), {'n5s_v_0001', 'n5s_v_0002'});
  });

  test('giới hạn thẻ mới/ngày theo ngày địa phương (+7h)', () async {
    await addVocab(5);
    const off = Duration(hours: 7);
    // 16:00 UTC = 23:00 ngày 26 giờ địa phương.
    env.clock.value = DateTime.utc(2026, 11, 26, 16);
    final s = service(daily: 2, offset: off);
    expect((await s.buildQueue()).fresh, hasLength(2));
    await s.review('n5s_v_0001', SrsRating.good);
    await s.review('n5s_v_0002', SrsRating.good);
    expect(await s.newCardsLearnedToday(), 2);
    expect((await s.buildQueue()).fresh, isEmpty, reason: 'đã hết hạn mức hôm nay');

    // 18:00 UTC = 01:00 ngày 27 địa phương (cùng ngày UTC 26 nhưng KHÁC ngày địa phương).
    env.clock.value = DateTime.utc(2026, 11, 26, 18);
    expect(await s.newCardsLearnedToday(), 0);
    expect((await s.buildQueue()).fresh.map((e) => e.uid), ['n5s_v_0003', 'n5s_v_0004']);
  });

  test('thẻ học lần đầu hôm nay chỉ tính 1 lần dù ôn nhiều lần', () async {
    await addVocab(3);
    final s = service(daily: 1);
    await s.review('n5s_v_0001', SrsRating.again);
    await s.review('n5s_v_0001', SrsRating.again);
    expect(await s.newCardsLearnedToday(), 1);
    expect((await s.buildQueue()).fresh, isEmpty);
  });

  test('daily_new_cards = 0 -> không có thẻ mới', () async {
    await addVocab(3);
    expect((await service(daily: 0).buildQueue()).fresh, isEmpty);
  });

  test('gói bị tắt / thẻ mồ côi bị bỏ qua nhưng không bị xoá', () async {
    await addVocab(2);
    await srs.addCard('khong_con_trong_goi', 'vocab');
    final s = service();
    expect((await s.buildQueue()).fresh.map((e) => e.uid), ['n5s_v_0001', 'n5s_v_0002']);

    final packs = PackRepository(content: env.content, storage: env.storage);
    await packs.setEnabled('n5_sample', false);
    expect((await s.buildQueue()).all, isEmpty);
    expect(await env.progress.countSrsCards(), 3, reason: 'không xoá thẻ');

    await packs.setEnabled('n5_sample', true);
    expect((await s.buildQueue()).fresh, hasLength(2));
  });

  test('lọc loại: từ vựng / kanji / ngữ pháp', () async {
    await srs.addCard('n5s_v_0001', 'vocab');
    await srs.addCard('n5s_k_0001', 'kanji');
    await srs.addCard('n5s_g_0001', 'grammar');
    final s = service();
    Future<List<String>> uids(ReviewTypeFilter f) async => [for (final e in (await s.buildQueue(filter: f)).all) e.uid];
    expect(await uids(ReviewTypeFilter.all), hasLength(3));
    expect(await uids(ReviewTypeFilter.vocab), ['n5s_v_0001']);
    expect(await uids(ReviewTypeFilter.kanji), ['n5s_k_0001']);
    expect(await uids(ReviewTypeFilter.grammar), ['n5s_g_0001']);
  });

  test('Cram Mode: srs_cards KHÔNG đổi; log is_cram=true; không tính vào hạn mức thẻ mới', () async {
    await addVocab(3);
    final s = service(daily: 3);
    await s.review('n5s_v_0001', SrsRating.good);
    final before = await env.progress.select(env.progress.srsCards).get();

    final cram = await s.cramQueue(packId: 'n5_sample');
    expect(cram.map((e) => e.uid), ['n5s_v_0001', 'n5s_v_0002', 'n5s_v_0003'], reason: 'bất kể hạn');
    for (final e in cram) {
      await s.logCram(e.uid, SrsRating.again);
    }
    final after = await env.progress.select(env.progress.srsCards).get();
    expect(after, before, reason: 'srs_cards giữ nguyên từng cột');

    final logs = await env.progress.select(env.progress.reviewLogs).get();
    expect(logs.where((l) => l.isCram), hasLength(3));
    expect(logs.where((l) => !l.isCram), hasLength(1));
    expect(await s.newCardsLearnedToday(), 1, reason: 'cram không làm thẻ mới "được học"');
    expect((await s.buildQueue()).fresh.map((e) => e.uid), ['n5s_v_0002', 'n5s_v_0003']);
  });

  test('Cram theo bài chỉ lấy thẻ thuộc bài đó', () async {
    await srs.addCard('n5s_v_0001', 'vocab'); // bài 01
    await srs.addCard('n5s_k_0001', 'kanji'); // bài 02
    final s = service();
    expect((await s.cramQueue(lessonUid: 'n5s_l_01')).map((e) => e.uid), ['n5s_v_0001']);
    expect((await s.cramQueue(lessonUid: 'n5s_l_02')).map((e) => e.uid), ['n5s_k_0001']);
    expect(await s.cramQueue(lessonUid: 'n5s_l_05'), isEmpty);
  });

  test('srs_cards lưu và đọc đủ cột trạng thái FSRS (không cần migration)', () async {
    await env.progress
        .into(env.progress.srsCards)
        .insert(
          SrsCardsCompanion.insert(
            itemUid: 'x',
            itemType: 'vocab',
            dueAt: 1,
            createdAt: 1,
            state: const Value(2),
            stability: const Value(3.5),
            difficulty: const Value(4.5),
            step: const Value(0),
            reps: const Value(7),
            lapses: const Value(2),
            lastReviewAt: const Value(5),
          ),
        );
    final row = (await env.progress.getSrsCard('x'))!;
    expect((row.state, row.stability, row.difficulty, row.reps, row.lapses, row.lastReviewAt), (2, 3.5, 4.5, 7, 2, 5));
  });
}

class _ThrowingScheduler implements SrsScheduler {
  @override
  SrsCardState review(SrsCardState card, int rating, DateTime now) => throw const FormatException('lỗi giả');
}
