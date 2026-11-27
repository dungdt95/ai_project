import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/srs/fsrs_scheduler.dart';
import 'package:jpstudy/data/srs/review_service.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';

import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late SrsRepository srs;
  late ReviewService service;
  const day = 86400000;

  String uid(int i) => 'n5s_v_${i.toString().padLeft(4, '0')}';

  setUp(() async {
    env = TestEnv.create();
    srs = SrsRepository(progress: env.progress, clock: env.clock);
    await env.importer.install(await env.buildSample());
    service = ReviewService(
      progress: env.progress,
      content: ContentRepository(env.content),
      clock: env.clock,
      scheduler: FsrsScheduler(enableFuzzing: false),
    );
  });
  tearDown(() async => env.dispose());

  /// Thẻ đang ôn dài hạn: trễ [lateDays] ngày so với hôm nay, độ bền [stability] ngày.
  Future<void> dueCard(int i, {required int lateDays, required double stability}) async {
    await srs.addCard(uid(i), 'vocab');
    await (env.progress.update(env.progress.srsCards)..where((t) => t.itemUid.equals(uid(i)))).write(
      SrsCardsCompanion(
        state: const Value(SrsStates.review),
        stability: Value(stability),
        reps: const Value(3),
        dueAt: Value(env.clock.nowMs() - lateDays * day),
        lastReviewAt: Value(env.clock.nowMs() - (lateDays + 5) * day),
      ),
    );
  }

  Future<Object> snapshot() async => [
    for (final r in await env.progress.select(env.progress.srsCards).get()) r.toJson(),
    for (final r in await env.progress.select(env.progress.reviewLogs).get()) r.toJson(),
  ];

  test('buildSession ưu tiên thẻ sắp quên nhất (overdueRatio), không ghi DB', () async {
    await dueCard(1, lateDays: 20, stability: 200); // 0,1 — trễ nhiều nhưng rất bền
    await dueCard(2, lateDays: 2, stability: 1); // 2,0 — sắp quên nhất
    await dueCard(3, lateDays: 6, stability: 4); // 1,5
    final before = await snapshot();

    final entries = await service.buildSession();
    expect([for (final e in entries) e.uid], [uid(2), uid(3), uid(1)]);
    expect(await snapshot(), before, reason: 'buildSession không được đổi srs_cards/review_logs');
  });

  test('limit cắt phiên; thẻ đến hạn đủ thì không có thẻ mới', () async {
    for (var i = 1; i <= 10; i++) {
      await dueCard(i, lateDays: i, stability: 5);
    }
    await srs.addCard(uid(11), 'vocab'); // thẻ mới
    final s = await service.buildSession(limit: 8);
    expect(s, hasLength(8));
    expect(s.every((e) => !e.state.isNew), isTrue);
    final all = await service.buildSession();
    expect(all, hasLength(11));
    expect(all.last.uid, uid(11), reason: 'thẻ mới nằm cuối');
  });

  test('chia phiên 20: 45 thẻ → 20 thẻ/phiên, sau khi ôn xong còn thẻ cho phiên sau', () async {
    for (var i = 1; i <= 45; i++) {
      await srs.addCard(uid(i), 'vocab');
    }
    final svc = ReviewService(
      progress: env.progress,
      content: ContentRepository(env.content),
      clock: env.clock,
      scheduler: FsrsScheduler(enableFuzzing: false),
      dailyNewCards: 100,
    );
    expect(await svc.buildSession(limit: 20), hasLength(20));
    expect((await svc.buildQueue()).all, hasLength(45));
  });

  test('bộ lọc loại thẻ vẫn áp dụng', () async {
    await dueCard(1, lateDays: 3, stability: 1);
    expect(await service.buildSession(filter: ReviewTypeFilter.kanji), isEmpty);
    expect(await service.buildSession(filter: ReviewTypeFilter.vocab), hasLength(1));
  });

  group('medianCardDurationMs', () {
    Future<void> log(int ms, {bool cram = false, int at = 1}) => env.progress
        .into(env.progress.reviewLogs)
        .insert(
          ReviewLogsCompanion.insert(
            itemUid: uid(1),
            rating: 3,
            reviewedAt: at,
            durationMs: Value(ms),
            isCram: Value(cram),
          ),
        );

    test('chưa có log → 12 s', () async => expect(await service.medianCardDurationMs(), 12000));

    test('trung vị của log thật, bỏ cram và log 0 ms', () async {
      await log(4000, at: 1);
      await log(10000, at: 2);
      await log(30000, at: 3);
      await log(999999, cram: true, at: 4);
      await log(0, at: 5);
      expect(await service.medianCardDurationMs(), 10000);
    });

    test('chỉ lấy 200 log gần nhất', () async {
      for (var i = 0; i < 100; i++) {
        await log(1000, at: i); // cũ
      }
      for (var i = 0; i < 200; i++) {
        await log(20000, at: 1000 + i); // mới
      }
      expect(await service.medianCardDurationMs(), 20000);
    });
  });
}
