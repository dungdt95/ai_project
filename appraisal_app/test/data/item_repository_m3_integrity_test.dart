import 'dart:io';

import 'package:appraisal_app/data/chat_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/chat_message.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';
import 'item_repository_m3_test.dart' show identifyMap, resultMap;

/// Tính toàn vẹn dữ liệu của luồng kiểm tra định kỳ (M3): nháp dở, xoá lượt, xoá hồ sơ,
/// lỗi DB giữa chừng. Ca nào lỗi giữa chừng được mô phỏng bằng trigger SQLite `RAISE(ABORT)`.
void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late ChatRepository chats;
  late PhotoStore store;
  late FakeClock clock;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('repo_m3_integrity_');
    store = PhotoStore(() async => support);
    clock = FakeClock(DateTime(2026, 3, 1, 8));
    repo = ItemRepository(db: db, photos: store, clock: clock);
    chats = ChatRepository(db: db, clock: clock);
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<String> addPhoto(String checkId, String? slot) async {
    final p = await repo.addPhoto(
      checkId: checkId,
      slotId: slot,
      jpegBytes: ImageFixtures.jpg(
        ImageFixtures.checker(width: 100, height: 80),
      ),
      width: 100,
      height: 80,
      quality: ImageQuality.unknown,
    );
    return p.id;
  }

  Future<void> finish(
    String checkId, {
    String health = 'healthy',
    String urgency = 'none',
    String? label = 'Khoẻ',
    String name = 'Trầu bà',
  }) => repo.saveAnalysis(
    checkId: checkId,
    identifyJson: identifyMap(name: name),
    resultJson: resultMap(health: health, urgency: urgency),
    policyNotes: const [],
    model: 'm',
    promptVersion: 'v',
    identifiedName: name,
    statusLabel: label,
    searchTerms: name,
  );

  /// Hồ sơ có 1 lượt đã xong kèm 1 ảnh.
  Future<({String itemId, String firstId})> seed() async {
    final draft = await repo.createDraft('plant');
    await repo.updateContext(draft.check.id, {'location': 'Ban công'});
    await addPhoto(draft.check.id, 'whole');
    await finish(draft.check.id);
    return (itemId: draft.item.id, firstId: draft.check.id);
  }

  /// Thêm lượt đã xong thứ [n] (mỗi lượt cách nhau 1 ngày) và trả id.
  Future<String> addDone(
    String itemId, {
    String health = 'healthy',
    String urgency = 'none',
    String? label = 'Khoẻ',
    String name = 'Trầu bà',
  }) async {
    clock.advance(const Duration(days: 1));
    final c = await repo.startRecheck(itemId);
    await addPhoto(c.id, 'whole');
    await finish(
      c.id,
      health: health,
      urgency: urgency,
      label: label,
      name: name,
    );
    return c.id;
  }

  Future<int> count(String table) async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $table')) ??
      -1;

  Future<void> failOn(String table, String op) => db.execute(
    'CREATE TRIGGER fail_${table}_$op BEFORE $op ON $table '
    "BEGIN SELECT RAISE(ABORT, 'boom'); END",
  );

  group('startRecheck với nháp dở', () {
    test(
      'bấm hai lần gần như đồng thời → chỉ một lượt nháp (không mồ côi)',
      () async {
        final s = await seed();
        clock.advance(const Duration(days: 1));
        final both = await Future.wait([
          repo.startRecheck(s.itemId),
          repo.startRecheck(s.itemId),
        ]);
        expect(both[0].id, both[1].id, reason: 'hai lời gọi phải cùng lượt');
        final pending = (await repo.checksOfItem(s.itemId))
            .where((c) => c.state != CheckState.done);
        expect(pending, hasLength(1), reason: 'không được tạo nháp trùng');
      },
    );

    test(
      'lượt đang phân tích (app bị tắt giữa chừng) cũng được mở lại',
      () async {
        final s = await seed();
        clock.advance(const Duration(days: 1));
        final c = await repo.startRecheck(s.itemId);
        await repo.setCheckState(c.id, CheckState.analyzing);
        final again = await repo.startRecheck(s.itemId);
        expect(again.id, c.id);
        expect(again.state, CheckState.analyzing);
        expect(await repo.checksOfItem(s.itemId), hasLength(2));
      },
    );

    test('sửa ngữ cảnh lượt mới không đổi ngữ cảnh lượt đã xong', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final c = await repo.startRecheck(s.itemId);
      await repo.updateContext(c.id, {'location': 'Ngoài trời'});
      expect((await repo.getCheck(s.firstId))!.contextAnswers, {
        'location': 'Ban công',
      });
      expect((await repo.getCheck(c.id))!.contextAnswers, {
        'location': 'Ngoài trời',
      });
    });

    test('ngữ cảnh chép từ lượt đã xong gần nhất (lượt lỗi đã xoá không ảnh hưởng)', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final second = await repo.startRecheck(s.itemId);
      await repo.updateContext(second.id, {'location': 'Lần hai'});
      await finish(second.id);
      clock.advance(const Duration(days: 1));
      final third = await repo.startRecheck(s.itemId);
      await repo.updateContext(third.id, {'location': 'Lần ba (lỗi)'});
      await repo.setCheckState(third.id, CheckState.failed);
      // Lượt lỗi được mở lại chứ không tạo mới; xoá nó rồi kiểm tra lại.
      await repo.deleteCheck(third.id);
      clock.advance(const Duration(days: 1));
      final fourth = await repo.startRecheck(s.itemId);
      expect(fourth.contextAnswers, {'location': 'Lần hai'});
    });

    test(
      'DB lỗi khi cập nhật hồ sơ → không để lại lượt nháp nửa vời',
      () async {
        final s = await seed();
        clock.advance(const Duration(days: 1));
        await failOn('items', 'UPDATE');
        await expectLater(repo.startRecheck(s.itemId), throwsA(anything));
        await db.execute('DROP TRIGGER fail_items_UPDATE');
        expect(await repo.checksOfItem(s.itemId), hasLength(1));
        expect(await repo.pendingCheckOf(s.itemId), isNull);
      },
    );
  });

  group('deleteCheck: nhất quán hồ sơ', () {
    test('xoá lượt CŨ NHẤT trong 3 lượt: latest/nhãn/search_text theo lượt mới nhất', () async {
      final s = await seed();
      await addDone(s.itemId, label: 'Có vấn đề', name: 'Kim tiền');
      final third = await addDone(
        s.itemId,
        health: 'critical',
        urgency: 'urgent',
        label: 'Khẩn cấp',
        name: 'Phát tài',
      );
      await repo.deleteCheck(s.firstId);
      final item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, third);
      expect(item.statusLabel, 'Khẩn cấp');
      expect(item.searchText, contains('phat tai'));
      expect(item.searchText, isNot(contains('kim tien')));
      expect(await repo.checksOfItem(s.itemId), hasLength(2));
    });

    test('xoá lượt MỚI NHẤT khi lượt xong liền trước hỏng result_json → nhãn null, không ném lỗi', () async {
      final s = await seed();
      final second = await addDone(s.itemId, label: 'Có vấn đề');
      final third = await addDone(s.itemId, label: 'Khẩn cấp');
      await db.update(
        'checks',
        {'result_json': '{"summary":"","confidence":"x"}'},
        where: 'id = ?',
        whereArgs: [second],
      );
      await repo.deleteCheck(third);
      final item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, second);
      expect(item.statusLabel, isNull);
    });

    test('lượt mới nhất là lượt lỗi, ở giữa có nháp: xoá lượt xong mới nhất → trỏ lượt xong cũ', () async {
      final s = await seed();
      final second = await addDone(s.itemId, label: 'Có vấn đề');
      clock.advance(const Duration(days: 1));
      final pending = await repo.startRecheck(s.itemId);
      await repo.setCheckState(pending.id, CheckState.failed);
      await repo.deleteCheck(second);
      final item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, s.firstId);
      expect(item.statusLabel, 'Khoẻ');
      expect(await repo.getCheck(pending.id), isNotNull);
    });

    test('ghi nhận hành vi: xoá lượt xong duy nhất khi còn một nháp → hồ sơ về trạng thái nháp, nhãn null', () async {
      // Giao diện không cho xoá (dòng thời gian chỉ liệt kê lượt xong và cần ≥ 2),
      // nhưng repository chỉ đếm mọi lượt nên cho phép.
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final pending = await repo.startRecheck(s.itemId);
      await repo.deleteCheck(s.firstId);
      final item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, pending.id);
      expect(item.statusLabel, isNull);
      final list = await repo.listItems();
      expect(list.single.isDraft, isTrue);
    });

    test('file ảnh đã mất sẵn → xoá lượt vẫn thành công', () async {
      final s = await seed();
      final second = await addDone(s.itemId);
      final photo = (await repo.photosOfCheck(second)).single;
      final file = await store.fileFor(s.itemId, photo.fileName);
      await file.delete();
      await repo.deleteCheck(second);
      expect(await repo.getCheck(second), isNull);
      expect(await repo.photosOfCheck(second), isEmpty);
    });

    test(
      'xoá lượt kéo theo price_json và ảnh của lượt đó, lượt khác còn nguyên',
      () async {
        final s = await seed();
        final second = await addDone(s.itemId);
        await repo.savePrice(second, {'low': 1, 'high': 2});
        await repo.savePrice(s.firstId, {'low': 5, 'high': 6});
        await repo.deleteCheck(second);
        expect(await count('checks'), 1);
        expect(await count('check_photos'), 1);
        expect((await repo.getCheck(s.firstId))!.priceJson, {
          'low': 5,
          'high': 6,
        });
      },
    );

    test(
      'DB lỗi khi cập nhật hồ sơ → rollback: lượt, ảnh (DB và file) còn nguyên',
      () async {
        final s = await seed();
        final second = await addDone(s.itemId, label: 'Có vấn đề');
        final photo = (await repo.photosOfCheck(second)).single;
        final file = await store.fileFor(s.itemId, photo.fileName);
        await failOn('items', 'UPDATE');
        await expectLater(repo.deleteCheck(second), throwsA(anything));
        await db.execute('DROP TRIGGER fail_items_UPDATE');
        expect(await repo.getCheck(second), isNotNull);
        expect(await repo.photosOfCheck(second), hasLength(1));
        expect(
          file.existsSync(),
          isTrue,
          reason: 'file chỉ được xoá SAU khi DB commit',
        );
        expect((await repo.getItem(s.itemId))!.latestCheckId, second);
      },
    );

    test('không xoá lượt duy nhất: DB và file không đổi', () async {
      final s = await seed();
      final photo = (await repo.photosOfCheck(s.firstId)).single;
      await expectLater(repo.deleteCheck(s.firstId), throwsA(anything));
      expect(
        (await store.fileFor(s.itemId, photo.fileName)).existsSync(),
        isTrue,
      );
      expect(await count('checks'), 1);
    });

    test('xoá lượt có ảnh được chat tham chiếu: tin nhắn còn, ảnh không còn trong hồ sơ', () async {
      final s = await seed();
      final second = await addDone(s.itemId);
      final photoId = (await repo.photosOfCheck(second)).single.id;
      await chats.add(
        itemId: s.itemId,
        role: ChatRole.user,
        text: 'Xem ảnh này',
        photoIds: [photoId],
      );
      await repo.deleteCheck(second);
      final msgs = await chats.messages(s.itemId);
      expect(msgs.single.photoIds, [photoId]);
      final all = await repo.photosOfItem(s.itemId);
      expect(all.any((p) => p.id == photoId), isFalse);
    });
  });

  group('deleteItem: cascade + file', () {
    test('xoá hồ sơ nhiều lượt + chat + giá: sạch mọi bảng và thư mục, hồ sơ khác nguyên vẹn', () async {
      final a = await seed();
      final a2 = await addDone(a.itemId);
      await repo.savePrice(a2, {'low': 1, 'high': 2});
      await chats.add(itemId: a.itemId, role: ChatRole.user, text: 'q');
      await chats.add(itemId: a.itemId, role: ChatRole.model, text: 'a');
      final b = await seed();
      await chats.add(itemId: b.itemId, role: ChatRole.user, text: 'qb');
      final aDir = Directory('${support.path}/items/${a.itemId}');
      final bDir = Directory('${support.path}/items/${b.itemId}');
      expect(aDir.existsSync(), isTrue);

      await repo.deleteItem(a.itemId);

      expect(aDir.existsSync(), isFalse);
      expect(bDir.existsSync(), isTrue);
      expect(await repo.getItem(a.itemId), isNull);
      expect(await repo.checksOfItem(a.itemId), isEmpty);
      expect(await repo.photosOfItem(a.itemId), isEmpty);
      expect(await chats.messages(a.itemId), isEmpty);
      expect(await chats.messages(b.itemId), hasLength(1));
      expect(await repo.checksOfItem(b.itemId), hasLength(1));
      expect(await count('check_photos'), 1);
    });

    test(
      'DB lỗi giữa cascade → rollback toàn bộ, file ảnh còn nguyên',
      () async {
        final s = await seed();
        final second = await addDone(s.itemId);
        await chats.add(itemId: s.itemId, role: ChatRole.user, text: 'q');
        final photos = await repo.photosOfItem(s.itemId);
        await failOn('chat_messages', 'DELETE');

        await expectLater(repo.deleteItem(s.itemId), throwsA(anything));
        await db.execute('DROP TRIGGER fail_chat_messages_DELETE');

        expect(await repo.getItem(s.itemId), isNotNull);
        expect(await repo.checksOfItem(s.itemId), hasLength(2));
        expect(await repo.getCheck(second), isNotNull);
        expect(await chats.messages(s.itemId), hasLength(1));
        for (final p in photos) {
          expect(
            (await store.fileFor(s.itemId, p.fileName)).existsSync(),
            isTrue,
          );
        }
      },
    );

    test('xoá hồ sơ không tồn tại: không lỗi, không đụng hồ sơ khác', () async {
      final s = await seed();
      await repo.deleteItem('khong-co');
      expect(await repo.getItem(s.itemId), isNotNull);
    });
  });
}
