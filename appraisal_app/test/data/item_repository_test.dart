import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/test_data.dart';

/// Ghi lại số dòng `items` còn lại tại thời điểm xoá thư mục ảnh.
class SpyPhotoStore extends PhotoStore {
  SpyPhotoStore(super.supportDir, this.db);

  final Database db;
  int? itemRowsWhenDeletingDir;

  @override
  Future<void> deleteItemDir(String itemId) async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM items');
    itemRowsWhenDeletingDir = rows.first['n'] as int?;
    return super.deleteItemDir(itemId);
  }
}

void main() {
  late Database db;
  late Directory support;
  late SpyPhotoStore store;
  late FakeClock clock;
  late ItemRepository repo;
  var idCounter = 0;

  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

  Future<CheckPhoto> addPhoto(String checkId, {String? slotId}) async {
    return repo.addPhoto(
      checkId: checkId,
      slotId: slotId,
      jpegBytes: jpeg,
      width: 100,
      height: 80,
      quality: const ImageQuality(
        sharpness: 1,
        brightness: 2,
        overexposedRatio: 0,
        shortSide: 80,
        issues: [ImageIssue.lowResolution],
      ),
    );
  }

  setUp(() async {
    idCounter = 0;
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('item_repo_');
    store = SpyPhotoStore(() async => support, db);
    clock = FakeClock(DateTime(2026, 12, 5, 10));
    repo = ItemRepository(
      db: db,
      photos: store,
      clock: clock,
      newId: () => 'id${++idCounter}',
    );
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  File photoFile(String itemId, String name) =>
      File(p.join(support.path, 'items', itemId, name));

  group('tạo và cập nhật', () {
    test('createDraft tạo item + check nháp trong cùng lần ghi', () async {
      final d = await repo.createDraft('plant');
      expect(d.item.categoryId, 'plant');
      expect(d.check.state, CheckState.draft);
      expect(d.check.itemId, d.item.id);
      final item = await repo.getItem(d.item.id);
      expect(item!.latestCheckId, d.check.id);
      expect((await repo.getCheck(d.check.id))!.state, CheckState.draft);
    });

    test('getItem/getCheck không có → null', () async {
      expect(await repo.getItem('x'), isNull);
      expect(await repo.getCheck('x'), isNull);
    });

    test('updateContext lưu câu trả lời và cập nhật thời gian hồ sơ', () async {
      final d = await repo.createDraft('plant');
      clock.advance(const Duration(hours: 1));
      await repo.updateContext(d.check.id, {
        'location': 'Ban công',
        'recent': ['Mới bón phân'],
        'pets': true,
      });
      final check = await repo.getCheck(d.check.id);
      expect(check!.contextAnswers, {
        'location': 'Ban công',
        'recent': ['Mới bón phân'],
        'pets': true,
      });
      expect(check.updatedAt, clock.nowMs());
      expect((await repo.getItem(d.item.id))!.updatedAt, clock.nowMs());
    });

    test('updateContext từ chối kiểu dữ liệu sai', () async {
      final d = await repo.createDraft('plant');
      await expectLater(
        repo.updateContext(d.check.id, {'x': 123}),
        throwsA(isA<DataFormatException>()),
      );
    });

    test('updateInfo tính lại search_text bỏ dấu', () async {
      final d = await repo.createDraft('plant');
      await repo.updateInfo(
        d.item.id,
        title: ' Trầu bà lá xẻ ',
        tags: ['Nội thất'],
      );
      final item = await repo.getItem(d.item.id);
      expect(item!.title, 'Trầu bà lá xẻ');
      expect(item.searchText, 'trau ba la xe noi that');
      expect(item.tags, ['Nội thất']);
    });
  });

  group('ảnh', () {
    test('addPhoto ghi file + dòng DB, sort_order tăng dần', () async {
      final d = await repo.createDraft('plant');
      final a = await addPhoto(d.check.id, slotId: 'whole');
      final b = await addPhoto(d.check.id);
      expect(a.sortOrder, 0);
      expect(b.sortOrder, 1);
      expect(photoFile(d.item.id, a.fileName).existsSync(), isTrue);
      final photos = await repo.photosOfCheck(d.check.id);
      expect(photos.map((e) => e.slotId), ['whole', null]);
      expect(photos.first.quality.issues, [ImageIssue.lowResolution]);
    });

    test('addPhoto cho check không tồn tại → lỗi, không để lại file', () async {
      await expectLater(addPhoto('khong_co'), throwsA(isA<StateError>()));
      expect(Directory(p.join(support.path, 'items')).existsSync(), isFalse);
    });

    test('removePhoto xoá DB rồi xoá file', () async {
      final d = await repo.createDraft('plant');
      final a = await addPhoto(d.check.id, slotId: 'whole');
      await repo.removePhoto(a.id);
      expect(await repo.photosOfCheck(d.check.id), isEmpty);
      expect(photoFile(d.item.id, a.fileName).existsSync(), isFalse);
      await repo.removePhoto('khong_co'); // không lỗi
    });
  });

  group('danh sách, tìm kiếm, lọc', () {
    Future<String> makeItem(
      String category,
      String title, {
      List<String> tags = const [],
      bool favorite = false,
    }) async {
      final d = await repo.createDraft(category);
      await repo.updateInfo(d.item.id, title: title, tags: tags);
      if (favorite) await repo.setFavorite(d.item.id, true);
      clock.advance(const Duration(minutes: 1));
      return d.item.id;
    }

    test('tìm "trau ba" ra "Trầu bà lá xẻ"; không khớp thì rỗng', () async {
      await makeItem('plant', 'Trầu bà lá xẻ');
      await makeItem('animal', 'Mèo Anh lông ngắn');
      final r = await repo.listItems(const ItemFilter(query: 'trau ba'));
      expect(r.map((s) => s.item.title), ['Trầu bà lá xẻ']);
      expect(
        (await repo.listItems(const ItemFilter(query: 'TRẦU BÀ'))).length,
        1,
      );
      expect(
        await repo.listItems(const ItemFilter(query: 'khong co')),
        isEmpty,
      );
    });

    test('nhiều từ khoá: mọi từ phải khớp (thứ tự bất kỳ)', () async {
      await makeItem('plant', 'Trầu bà lá xẻ');
      await makeItem('plant', 'Trầu bà vàng');
      final r = await repo.listItems(const ItemFilter(query: 'xe trau'));
      expect(r.length, 1);
    });

    test('ký tự đặc biệt LIKE (%, _, \\) được escape', () async {
      await makeItem('plant', 'Cây 100% xanh');
      await makeItem('plant', 'Cây thường');
      expect((await repo.listItems(const ItemFilter(query: '%'))).length, 1);
      expect((await repo.listItems(const ItemFilter(query: '_'))).length, 0);
      expect((await repo.listItems(const ItemFilter(query: r'\'))).length, 0);
      expect(
        (await repo.listItems(const ItemFilter(query: "' OR 1=1 --"))).length,
        0,
      );
    });

    test('tìm theo thẻ', () async {
      await makeItem('plant', 'A', tags: ['Phòng khách']);
      expect(
        (await repo.listItems(const ItemFilter(query: 'phong khach'))).length,
        1,
      );
    });

    test('lọc danh mục, yêu thích và kết hợp', () async {
      await makeItem('plant', 'Cây 1', favorite: true);
      await makeItem('plant', 'Cây 2');
      await makeItem('animal', 'Mèo', favorite: true);
      expect(
        (await repo.listItems(const ItemFilter(categoryId: 'plant'))).length,
        2,
      );
      expect(
        (await repo.listItems(const ItemFilter(favoritesOnly: true))).length,
        2,
      );
      final both = await repo.listItems(
        const ItemFilter(categoryId: 'plant', favoritesOnly: true),
      );
      expect(both.map((s) => s.item.title), ['Cây 1']);
    });

    test(
      'sắp xếp mới cập nhật trước; có check mới nhất và ảnh đại diện',
      () async {
        final first = await repo.createDraft('plant');
        clock.advance(const Duration(minutes: 5));
        final second = await repo.createDraft('animal');
        final photo = await addPhoto(first.check.id, slotId: 'whole');
        clock.advance(const Duration(minutes: 5));
        await repo.updateContext(first.check.id, {'a': 'b'});

        final list = await repo.listItems();
        expect(list.map((s) => s.item.id), [first.item.id, second.item.id]);
        expect(list.first.latestCheck!.id, first.check.id);
        expect(list.first.coverPhoto!.id, photo.id);
        expect(list.last.coverPhoto, isNull);
      },
    );

    test('ItemFilter có value-equality và copyWith', () {
      expect(const ItemFilter(query: 'a'), const ItemFilter(query: 'a'));
      expect(const ItemFilter().isEmpty, isTrue);
      final f = const ItemFilter(categoryId: 'plant')
          .copyWith(favoritesOnly: true);
      expect(f.categoryId, 'plant');
      expect(f.copyWith(categoryId: null).categoryId, isNull);
      expect(
        f.hashCode,
        const ItemFilter(categoryId: 'plant', favoritesOnly: true).hashCode,
      );
    });
  });

  group('xoá hồ sơ', () {
    test(
      'cascade checks/ảnh/chat và xoá thư mục ảnh sau khi DB commit',
      () async {
        final d = await repo.createDraft('plant');
        final other = await repo.createDraft('animal');
        await addPhoto(d.check.id, slotId: 'whole');
        await addPhoto(other.check.id, slotId: 'whole');
        await db.insert('chat_messages', {
          'id': 'm1',
          'item_id': d.item.id,
          'role': 'user',
          'text': 'hi',
          'created_at': 1,
        });

        await repo.deleteItem(d.item.id);

        expect(await repo.getItem(d.item.id), isNull);
        expect(
          await db.query(
            'checks',
            where: 'item_id = ?',
            whereArgs: [d.item.id],
          ),
          isEmpty,
        );
        expect(
          await db.query(
            'check_photos',
            where: 'check_id = ?',
            whereArgs: [d.check.id],
          ),
          isEmpty,
        );
        expect(await db.query('chat_messages'), isEmpty);
        expect(
          Directory(p.join(support.path, 'items', d.item.id)).existsSync(),
          isFalse,
        );
        // Hồ sơ khác không bị ảnh hưởng.
        expect(
          Directory(p.join(support.path, 'items', other.item.id)).existsSync(),
          isTrue,
        );
        expect((await repo.listItems()).single.item.id, other.item.id);
        // Khi xoá thư mục, bảng items chỉ còn hồ sơ kia => DB đã commit trước.
        expect(store.itemRowsWhenDeletingDir, 1);
      },
    );
  });
}
