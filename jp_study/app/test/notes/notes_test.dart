import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/notes/notes_repository.dart';
import 'package:jpstudy/data/srs/fsrs_scheduler.dart';
import 'package:jpstudy/data/srs/review_service.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';
import 'package:jpstudy/features/notes/notes_screen.dart';
import 'package:jpstudy/features/review/review_card_face.dart';

import '../learn/learn_test_support.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late NotesRepository notes;

  setUp(() {
    env = TestEnv.create();
    notes = NotesRepository(progress: env.progress, clock: env.clock);
  });
  tearDown(() async => env.dispose());

  ReviewService service() => ReviewService(
    progress: env.progress,
    content: ContentRepository(env.content),
    clock: env.clock,
    scheduler: FsrsScheduler(enableFuzzing: false),
  );

  group('NotesRepository', () {
    test('add: uid note_<ms>, trim/rỗng→null, không tạo thẻ nếu không chọn', () async {
      final uid = await notes.add(itemType: 'vocab', title: '  会社 ', reading: ' かいしゃ', meaningVi: '', note: null);
      expect(uid, 'note_${env.clock.nowMs()}');
      final row = (await notes.get(uid))!;
      expect((row.title, row.reading, row.meaningVi, row.note, row.itemType), ('会社', 'かいしゃ', null, null, 'vocab'));
      expect(await notes.isInReview(uid), isFalse);
    });

    test('add liên tiếp cùng mili giây vẫn có uid khác nhau', () async {
      final a = await notes.add(itemType: 'vocab', title: 'a');
      final b = await notes.add(itemType: 'vocab', title: 'b');
      expect(a, isNot(b));
    });

    test('add với addToReview tạo thẻ SRS item_type=note, item_uid=uid', () async {
      final uid = await notes.add(itemType: 'grammar', title: '〜ながら', addToReview: true);
      final card = (await env.progress.getSrsCard(uid))!;
      expect((card.itemType, card.itemUid, card.state), ('note', uid, SrsStates.newCard));
    });

    test('tiêu đề rỗng / loại sai bị từ chối, không ghi gì', () async {
      expect(() => notes.add(itemType: 'vocab', title: '   '), throwsArgumentError);
      expect(() => notes.add(itemType: 'kanji', title: 'x'), throwsArgumentError);
      expect(await env.progress.select(env.progress.personalNotes).get(), isEmpty);
    });

    test('update sửa nội dung, bật/tắt thẻ; ghi chú không tồn tại → false', () async {
      final uid = await notes.add(itemType: 'vocab', title: 'a');
      expect(await notes.update(uid, itemType: 'grammar', title: 'b', meaningVi: 'nghĩa', inReview: true), isTrue);
      final row = (await notes.get(uid))!;
      expect((row.title, row.itemType, row.meaningVi), ('b', 'grammar', 'nghĩa'));
      expect(await notes.isInReview(uid), isTrue);
      await notes.update(uid, itemType: 'grammar', title: 'b', inReview: false);
      expect(await notes.isInReview(uid), isFalse);
      expect(await notes.update('note_none', itemType: 'vocab', title: 'x'), isFalse);
    });

    test('delete: chọn xoá cả thẻ hoặc giữ thẻ (lịch sử ôn luôn được giữ)', () async {
      final a = await notes.add(itemType: 'vocab', title: 'a', addToReview: true);
      final b = await notes.add(itemType: 'vocab', title: 'b', addToReview: true);
      await service().review(a, SrsRating.good);
      await notes.delete(a, deleteCard: true);
      await notes.delete(b, deleteCard: false);
      expect(await notes.get(a), isNull);
      expect(await env.progress.getSrsCard(a), isNull);
      expect(await notes.get(b), isNull);
      expect(await env.progress.getSrsCard(b), isNotNull);
      expect(await env.progress.select(env.progress.reviewLogs).get(), hasLength(1));
    });
  });

  group('ReviewService với thẻ note', () {
    test('thẻ note vào hàng đợi dù chưa cài/bật gói nào', () async {
      final uid = await notes.add(itemType: 'vocab', title: '会社', addToReview: true);
      final q = await service().buildQueue();
      expect(q.fresh.map((e) => (e.uid, e.type)), [(uid, 'note')]);
      expect(q.due, isEmpty);
    });

    test('ôn thẻ note: lịch đổi, ghi review_logs, đến hạn lại sau đó', () async {
      final uid = await notes.add(itemType: 'vocab', title: '会社', addToReview: true);
      final s = service();
      final next = await s.review(uid, SrsRating.easy);
      expect(next.state, isNot(SrsStates.newCard));
      expect(await env.progress.select(env.progress.reviewLogs).get(), hasLength(1));
      expect((await s.buildQueue()).all, isEmpty, reason: 'vừa ôn xong, chưa đến hạn');
      env.clock.value = env.clock.value.add(const Duration(days: 400));
      expect((await s.buildQueue()).due.map((e) => e.uid), [uid]);
    });

    test('bộ lọc Sổ tay chỉ lấy thẻ note; Từ vựng không lấy', () async {
      await notes.add(itemType: 'vocab', title: 'a', addToReview: true);
      expect((await service().buildQueue(filter: ReviewTypeFilter.note)).fresh, hasLength(1));
      expect((await service().buildQueue(filter: ReviewTypeFilter.vocab)).fresh, isEmpty);
    });

    test('thẻ note mồ côi (đã xoá ghi chú, giữ thẻ) bị bỏ qua nhưng không bị xoá', () async {
      final uid = await notes.add(itemType: 'vocab', title: 'a', addToReview: true);
      await notes.delete(uid, deleteCard: false);
      expect((await service().buildQueue()).all, isEmpty);
      expect(await env.progress.getSrsCard(uid), isNotNull);
    });

    test('thẻ note không phụ thuộc gói: tắt hết gói vẫn ôn được; Cram theo gói/bài thì không gồm note', () async {
      await env.importer.install(await env.buildSample());
      final packs = await env.content.select(env.content.packs).get();
      for (final p in packs) {
        await env.content.setPackEnabled(p.packId, false);
      }
      final uid = await notes.add(itemType: 'vocab', title: 'a', addToReview: true);
      expect((await service().buildQueue()).fresh.map((e) => e.uid), [uid]);
      expect((await service().cramQueue()).map((e) => e.uid), [uid]);
      expect(await service().cramQueue(packId: packs.first.packId), isEmpty);
    });
  });

  group('giao diện', () {
    // Gỡ cây widget để huỷ stream Drift trước khi test kết thúc; settle thay cho pumpAndSettle (stream không bao giờ "yên").
    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('Sổ tay: thêm → hiện trong danh sách → xoá (có thẻ thì hỏi)', (tester) async {
      await tester.pumpWidget(
        providerScope(appEnvFor(env), FakeAudioService(), const MaterialApp(home: NotesScreen())),
      );
      await pumpUntil(tester, find.byKey(const ValueKey('notes_empty')));

      await tester.tap(find.byKey(const ValueKey('notes_add')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('note_title')), '会社');
      await tester.enterText(find.byKey(const ValueKey('note_meaning')), 'công ty');
      await tester.tap(find.byKey(const ValueKey('note_save')));
      await settle(tester);
      await pumpUntil(tester, find.text('会社'));

      final rows = (await tester.runAsync(() => env.progress.select(env.progress.personalNotes).get()))!;
      expect(rows.single.meaningVi, 'công ty');
      final card = await tester.runAsync(() => env.progress.getSrsCard(rows.single.uid));
      expect(card?.itemType, 'note', reason: 'hộp "Thêm vào ôn tập" mặc định bật cho Quick Add');

      await tester.tap(find.byKey(ValueKey('delete_${rows.single.uid}')));
      await settle(tester);
      expect(find.byKey(const ValueKey('delete_note_and_card')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('delete_note_and_card')));
      await settle(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('notes_empty')));
      expect(await tester.runAsync(() => env.progress.getSrsCard(rows.single.uid)), isNull);
      await finish(tester);
    });

    testWidgets('Thẻ ôn kiểu note hiện mặt trước/sau lấy từ personal_notes', (tester) async {
      final uid = (await tester.runAsync(
        () => notes.add(itemType: 'vocab', title: '会社', reading: 'かいしゃ', meaningVi: 'công ty', addToReview: true),
      ))!;
      Widget app(bool revealed) => providerScope(
        appEnvFor(env),
        FakeAudioService(),
        MaterialApp(
          home: Scaffold(
            body: ReviewCardFace(
              entry: ReviewEntry(uid: uid, type: 'note', state: SrsCardState(dueAt: 0)),
              revealed: revealed,
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      await pumpUntil(tester, find.byKey(const ValueKey('card_front')));
      expect(find.text('会社'), findsOneWidget);
      expect(find.byKey(const ValueKey('card_back')), findsNothing);
      await tester.pumpWidget(app(true));
      await pumpUntil(tester, find.text('công ty'));
      expect(find.text('かいしゃ'), findsOneWidget);
      await finish(tester);
    });
  });
}
