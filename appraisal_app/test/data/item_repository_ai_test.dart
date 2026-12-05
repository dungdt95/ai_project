import 'dart:io';

import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_data.dart';

class FailingDeleteStore extends PhotoStore {
  FailingDeleteStore(super.supportDir);

  @override
  Future<void> deleteItemDir(String itemId) async =>
      throw const FileSystemException('khoá');
}

void main() {
  late Database db;
  late Directory support;
  late ItemRepository repo;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('repo_ai_');
    repo = ItemRepository(db: db, photos: PhotoStore(() async => support));
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<void> save(
    String checkId, {
    String? name = 'Trầu bà',
    String terms = 'Trầu bà Epipremnum',
  }) => repo.saveAnalysis(
    checkId: checkId,
    identifyJson: {'name': 'Trầu bà', 'scientificName': 'Epipremnum'},
    resultJson: {'summary': 's'},
    policyNotes: const ['ghi chú'],
    model: 'm',
    promptVersion: 'v',
    identifiedName: name,
    statusLabel: 'Khoẻ',
    searchTerms: terms,
  );

  test('saveAnalysis: lưu check done + cập nhật hồ sơ', () async {
    final d = await repo.createDraft('plant');
    await save(d.check.id);
    final check = (await repo.getCheck(d.check.id))!;
    expect(check.state, CheckState.done);
    expect(check.policyNotes, ['ghi chú']);
    expect(check.model, 'm');
    final item = (await repo.getItem(d.item.id))!;
    expect(item.title, 'Trầu bà');
    expect(item.statusLabel, 'Khoẻ');
    expect(item.latestCheckId, d.check.id);
    expect(item.searchText, contains('epipremnum'));
  });

  test('saveAnalysis không ghi đè tên người dùng đã đặt', () async {
    final d = await repo.createDraft('plant');
    await repo.updateInfo(d.item.id, title: 'Cây của bố', tags: ['ban công']);
    await save(d.check.id);
    final item = (await repo.getItem(d.item.id))!;
    expect(item.title, 'Cây của bố');
    expect(item.searchText, contains('cay cua bo'));
    expect(item.searchText, contains('epipremnum'));
    expect(item.searchText, contains('ban cong'));
  });

  test('saveAnalysis với check không tồn tại: ném lỗi, không đổi gì', () async {
    await expectLater(save('khong_co'), throwsA(isA<StateError>()));
  });

  test(
    'updateInfo giữ tên khoa học của lần nhận dạng trong search_text',
    () async {
      final d = await repo.createDraft('plant');
      await save(d.check.id);
      await repo.updateInfo(d.item.id, title: 'Cây phòng khách');
      final item = (await repo.getItem(d.item.id))!;
      expect(item.searchText, contains('phong khach'));
      expect(item.searchText, contains('epipremnum'));
      final found = await repo.listItems(const ItemFilter(query: 'epipremnum'));
      expect(found, hasLength(1));
    },
  );

  test('updateInfo khi identify_json hỏng vẫn lưu được', () async {
    final d = await repo.createDraft('plant');
    await db.update('checks', {'identify_json': '{bad'});
    await repo.updateInfo(d.item.id, title: 'A');
    expect((await repo.getItem(d.item.id))!.title, 'A');
  });

  test('saveIdentify chỉ lưu nhận dạng, trạng thái giữ nguyên', () async {
    final d = await repo.createDraft('plant');
    await repo.saveIdentify(
      d.check.id,
      identifyJson: {'name': 'x'},
      model: 'm',
      promptVersion: 'v',
    );
    final check = (await repo.getCheck(d.check.id))!;
    expect(check.state, CheckState.draft);
    expect(check.identifyJson, {'name': 'x'});
    expect(check.resultJson, isNull);
  });

  test('setCheckState và changeCategory', () async {
    final d = await repo.createDraft('plant');
    await repo.setCheckState(d.check.id, CheckState.failed);
    expect((await repo.getCheck(d.check.id))!.state, CheckState.failed);
    await repo.changeCategory(d.item.id, 'clothing');
    expect((await repo.getItem(d.item.id))!.categoryId, 'clothing');
  });

  test('deleteItem: lỗi xoá thư mục sau commit bị nuốt, DB đã xoá', () async {
    final r = ItemRepository(
      db: db,
      photos: FailingDeleteStore(() async => support),
    );
    final d = await r.createDraft('plant');
    await r.deleteItem(d.item.id);
    expect(await r.getItem(d.item.id), isNull);
  });

  test('quality_json mặc định của schema v1 đọc được', () async {
    final d = await repo.createDraft('plant');
    await db.insert('check_photos', {
      'id': 'p',
      'check_id': d.check.id,
      'file_name': 'a.jpg',
      'width': 1,
      'height': 1,
      'sort_order': 0,
      'created_at': 1,
    });
    final photos = await repo.photosOfCheck(d.check.id);
    expect(photos.single.quality.hasIssues, isFalse);
    expect(photos.single.quality.shortSide, 0);
    expect(ImageQuality.unknown.issues, isEmpty);
  });
}
