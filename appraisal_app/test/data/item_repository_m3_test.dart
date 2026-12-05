import 'dart:io';

import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:appraisal_app/models/status_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';

Map<String, Object?> identifyMap({
  String category = 'plant',
  String name = 'Trầu bà',
}) => {
  'isAnalyzable': true,
  'categoryId': category,
  'name': name,
  'scientificName': 'Epipremnum',
  'identifyConfidence': 90,
  'possiblyDangerous': false,
  'keyFeatures': <String>[],
};

Map<String, Object?> resultMap({
  String health = 'healthy',
  String urgency = 'none',
}) => {
  'summary': 'Tóm tắt $health',
  'confidence': 80,
  'health': {
    'status': health,
    'urgency': urgency,
    'issues': <Object?>[],
    'actions': <Object?>[],
  },
  'photoIds': <String>[],
};

void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;
  late PhotoStore store;
  late FakeClock clock;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('repo_m3_');
    store = PhotoStore(() async => support);
    clock = FakeClock(DateTime(2026, 3, 1, 8));
    repo = ItemRepository(db: db, photos: store, clock: clock);
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<void> addPhoto(String checkId, String? slot) => repo.addPhoto(
    checkId: checkId,
    slotId: slot,
    jpegBytes: ImageFixtures.jpg(ImageFixtures.checker(width: 100, height: 80)),
    width: 100,
    height: 80,
    quality: ImageQuality.unknown,
  );

  Future<void> finish(
    String checkId, {
    String health = 'healthy',
    String urgency = 'none',
    String label = 'Khoẻ',
    Map<String, Object?>? identify,
  }) => repo.saveAnalysis(
    checkId: checkId,
    identifyJson: identify ?? identifyMap(),
    resultJson: resultMap(health: health, urgency: urgency),
    policyNotes: const [],
    model: 'm',
    promptVersion: 'v',
    identifiedName: 'Trầu bà',
    statusLabel: label,
    searchTerms: 'Trầu bà Epipremnum',
  );

  /// Hồ sơ có 1 lần đã xong.
  Future<({String itemId, String firstId})> seed() async {
    final draft = await repo.createDraft('plant');
    await repo.updateContext(draft.check.id, {
      'location': 'Ban công',
      'watering': '2 ngày',
    });
    await addPhoto(draft.check.id, 'whole');
    await finish(draft.check.id);
    return (itemId: draft.item.id, firstId: draft.check.id);
  }

  group('startRecheck', () {
    test('tạo lượt nháp mới: sao chép ngữ cảnh + nhận dạng, không đổi latest_check_id', () async {
      final s = await seed();
      clock.advance(const Duration(days: 3));
      final c = await repo.startRecheck(s.itemId);

      expect(c.id, isNot(s.firstId));
      expect(c.state, CheckState.draft);
      expect(c.contextAnswers, {'location': 'Ban công', 'watering': '2 ngày'});
      expect(c.identifyJson?['name'], 'Trầu bà');
      final item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, s.firstId);
      expect(item.statusLabel, 'Khoẻ');
      expect((await repo.checksOfItem(s.itemId)), hasLength(2));
      // Ảnh không được sao chép.
      expect(await repo.photosOfCheck(c.id), isEmpty);
    });

    test('đã có lượt nháp đang dở → mở lại, không tạo mới', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final first = await repo.startRecheck(s.itemId);
      final second = await repo.startRecheck(s.itemId);
      expect(second.id, first.id);
      expect(await repo.checksOfItem(s.itemId), hasLength(2));
    });

    test('lượt lỗi (failed) cũng được mở lại', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final c = await repo.startRecheck(s.itemId);
      await repo.setCheckState(c.id, CheckState.failed);
      expect((await repo.startRecheck(s.itemId)).id, c.id);
    });

    test(
      'danh mục nhận dạng khác danh mục hồ sơ → không chép nhận dạng',
      () async {
        final s = await seed();
        await db.update(
          'checks',
          {
            'identify_json': '{"isAnalyzable":true,"categoryId":"animal","name":"Mèo","identifyConfidence":9,"possiblyDangerous":false}',
          },
          where: 'id = ?',
          whereArgs: [s.firstId],
        );
        clock.advance(const Duration(days: 1));
        final c = await repo.startRecheck(s.itemId);
        expect(c.identifyJson, isNull);
        expect(c.contextAnswers, isNotEmpty);
      },
    );

    test('nhận dạng cũ hỏng → bỏ qua để AI nhận dạng lại', () async {
      final s = await seed();
      await db.update(
        'checks',
        {'identify_json': '{"name":""}'},
        where: 'id = ?',
        whereArgs: [s.firstId],
      );
      clock.advance(const Duration(days: 1));
      expect((await repo.startRecheck(s.itemId)).identifyJson, isNull);
    });

    test(
      'hồ sơ không tồn tại / chưa có kết quả → DataFormatException tiếng Việt',
      () async {
        await expectLater(
          repo.startRecheck('khong-co'),
          throwsA(isA<DataFormatException>()),
        );
        // Hồ sơ chỉ có nháp: pending được trả về (không lỗi).
        final draft = await repo.createDraft('plant');
        expect((await repo.startRecheck(draft.item.id)).id, draft.check.id);
      },
    );
  });

  group('previousDoneCheck / pendingCheckOf', () {
    test('trả lượt đã xong ngay trước, bỏ qua nháp', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final second = await repo.startRecheck(s.itemId);
      expect((await repo.previousDoneCheck(second.id))?.id, s.firstId);
      expect(await repo.previousDoneCheck(s.firstId), isNull);
      expect(await repo.previousDoneCheck('khong-co'), isNull);
      await finish(
        second.id,
        health: 'unhealthy',
        urgency: 'soon',
        label: 'Có vấn đề',
      );
      clock.advance(const Duration(days: 1));
      final third = await repo.startRecheck(s.itemId);
      expect((await repo.previousDoneCheck(third.id))?.id, second.id);
    });

    test('pendingCheckOf: null khi mọi lượt đã xong', () async {
      final s = await seed();
      expect(await repo.pendingCheckOf(s.itemId), isNull);
    });
  });

  group('deleteCheck', () {
    test('không xoá được lượt duy nhất', () async {
      final s = await seed();
      await expectLater(
        repo.deleteCheck(s.firstId),
        throwsA(isA<DataFormatException>()),
      );
      expect(await repo.getCheck(s.firstId), isNotNull);
      expect(await repo.photosOfCheck(s.firstId), hasLength(1));
    });

    test('xoá lượt mới nhất: latest_check_id + status_label quay về lượt trước, xoá ảnh', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final second = await repo.startRecheck(s.itemId);
      await addPhoto(second.id, 'whole');
      await finish(
        second.id,
        health: 'unhealthy',
        urgency: 'soon',
        label: 'Có vấn đề',
      );
      var item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, second.id);
      expect(item.statusLabel, 'Có vấn đề');
      final photo = (await repo.photosOfCheck(second.id)).single;
      final file = await store.fileFor(s.itemId, photo.fileName);
      expect(file.existsSync(), isTrue);

      await repo.deleteCheck(second.id);

      item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, s.firstId);
      expect(item.statusLabel, 'Khoẻ');
      expect(await repo.getCheck(second.id), isNull);
      expect(await repo.photosOfCheck(second.id), isEmpty);
      expect(file.existsSync(), isFalse);
      // Ảnh lượt còn lại không bị đụng tới.
      final keep = (await repo.photosOfCheck(s.firstId)).single;
      expect(
        (await store.fileFor(s.itemId, keep.fileName)).existsSync(),
        isTrue,
      );
    });

    test('xoá lượt cũ: latest_check_id giữ nguyên', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final second = await repo.startRecheck(s.itemId);
      await finish(
        second.id,
        health: 'unhealthy',
        urgency: 'soon',
        label: 'Có vấn đề',
      );
      await repo.deleteCheck(s.firstId);
      final item = (await repo.getItem(s.itemId))!;
      expect(item.latestCheckId, second.id);
      expect(item.statusLabel, 'Có vấn đề');
    });

    test('lượt mới nhất là nháp: latest ưu tiên lượt đã xong', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final pending = await repo.startRecheck(s.itemId);
      clock.advance(const Duration(days: 1));
      // Xoá lượt nháp đang dở → hồ sơ trở về lượt đã xong.
      await repo.deleteCheck(pending.id);
      expect((await repo.getItem(s.itemId))!.latestCheckId, s.firstId);
    });

    test('cập nhật search_text khi mất lượt có nhận dạng mới nhất', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final second = await repo.startRecheck(s.itemId);
      await finish(second.id, identify: identifyMap(name: 'Kim tiền'));
      await db.update(
        'items',
        {'search_text': 'kim tien'},
        where: 'id = ?',
        whereArgs: [s.itemId],
      );
      await repo.deleteCheck(second.id);
      final item = (await repo.getItem(s.itemId))!;
      expect(item.searchText, contains('trau ba'));
      expect(item.searchText, isNot(contains('kim tien')));
    });

    test('lượt không tồn tại → không làm gì', () async {
      await repo.deleteCheck('khong-co');
    });
  });

  group('photosOfItem / checksOfItem', () {
    test('theo thứ tự lượt kiểm tra cũ → mới', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final second = await repo.startRecheck(s.itemId);
      await addPhoto(second.id, 'whole');
      final photos = await repo.photosOfItem(s.itemId);
      expect(photos.map((p) => p.checkId), [s.firstId, second.id]);
      final checks = await repo.checksOfItem(s.itemId);
      expect(checks.map((c) => c.id), [s.firstId, second.id]);
    });
  });

  group('giá mua + lưu giá', () {
    test('setPurchase lưu và xoá giá', () async {
      final s = await seed();
      await repo.setPurchase(s.itemId, price: 250000, currency: 'VND');
      var item = (await repo.getItem(s.itemId))!;
      expect(item.purchasePrice, 250000);
      expect(item.purchaseCurrency, 'VND');
      await repo.setPurchase(s.itemId, price: null, currency: 'VND');
      item = (await repo.getItem(s.itemId))!;
      expect(item.purchasePrice, isNull);
      expect(item.purchaseCurrency, isNull);
    });

    test('savePrice ghi price_json', () async {
      final s = await seed();
      await repo.savePrice(s.firstId, {'low': 1, 'high': 2});
      expect((await repo.getCheck(s.firstId))!.priceJson, {
        'low': 1,
        'high': 2,
      });
    });
  });

  group('lọc theo trạng thái', () {
    Future<void> makeItem(
      String label, {
      String health = 'healthy',
      bool done = true,
    }) async {
      final d = await repo.createDraft('plant');
      if (done) await finish(d.check.id, health: health, label: label);
      clock.advance(const Duration(minutes: 1));
    }

    test('mỗi bộ lọc trả đúng nhóm', () async {
      await makeItem('Khẩn cấp');
      await makeItem('Có vấn đề');
      await makeItem('Cần chú ý');
      await makeItem('Khoẻ');
      await makeItem('');
      await makeItem('', done: false);
      await db.update('items', {
        'status_label': null,
      }, where: "status_label = ''");

      Future<int> count(StatusFilter f) async =>
          (await repo.listItems(ItemFilter(status: f))).length;
      expect(await count(StatusFilter.urgent), 1);
      expect(await count(StatusFilter.problem), 2);
      expect(await count(StatusFilter.healthy), 1);
      expect(await count(StatusFilter.insufficient), 1);
      expect(await count(StatusFilter.draft), 1);
      expect((await repo.listItems()), hasLength(6));
    });

    test('kết hợp với danh mục + ItemFilter có value-equality', () async {
      await makeItem('Khoẻ');
      final a = const ItemFilter(status: StatusFilter.healthy);
      expect(a, const ItemFilter(status: StatusFilter.healthy));
      expect(
        a.hashCode,
        const ItemFilter(status: StatusFilter.healthy).hashCode,
      );
      expect(a == const ItemFilter(), isFalse);
      expect(a.isEmpty, isFalse);
      expect(a.copyWith(status: null).isEmpty, isTrue);
      expect(
        await repo.listItems(
          const ItemFilter(status: StatusFilter.healthy, categoryId: 'animal'),
        ),
        isEmpty,
      );
    });
  });

  group('danh sách hồ sơ khi có lượt kiểm tra lại đang dở', () {
    test('thẻ vẫn là lượt đã xong (không thành "Bản nháp"), ảnh đại diện từ lượt đó', () async {
      final s = await seed();
      clock.advance(const Duration(days: 1));
      final pending = await repo.startRecheck(s.itemId);
      await addPhoto(pending.id, 'whole');
      final list = await repo.listItems();
      expect(list.single.latestCheck?.id, s.firstId);
      expect(list.single.isDraft, isFalse);
      expect(list.single.coverPhoto?.checkId, s.firstId);
    });
  });
}
