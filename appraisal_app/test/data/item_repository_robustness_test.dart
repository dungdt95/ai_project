import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/test_data.dart';

/// Kho ảnh giả lập lỗi I/O: xoá thư mục/ảnh thất bại.
class FailingDeleteStore extends PhotoStore {
  FailingDeleteStore(super.supportDir);

  bool failDirDelete = true;
  bool failPhotoDelete = true;

  @override
  Future<void> deleteItemDir(String itemId) async {
    if (failDirDelete) throw const FileSystemException('khoá file');
    return super.deleteItemDir(itemId);
  }

  @override
  Future<void> deletePhoto(String itemId, String fileName) async {
    if (failPhotoDelete) throw const FileSystemException('khoá file');
    return super.deletePhoto(itemId, fileName);
  }
}

/// Phá bảng ảnh ngay sau khi ghi file để giao dịch DB của addPhoto thất bại.
class SabotageStore extends PhotoStore {
  SabotageStore(super.supportDir, this.db);

  final Database db;
  final List<String> deleted = [];

  @override
  Future<String> save({
    required String itemId,
    required String photoId,
    required Uint8List bytes,
  }) async {
    final name = await super.save(
      itemId: itemId,
      photoId: photoId,
      bytes: bytes,
    );
    await db.execute('DROP TABLE check_photos');
    return name;
  }

  @override
  Future<void> deletePhoto(String itemId, String fileName) {
    deleted.add(fileName);
    return super.deletePhoto(itemId, fileName);
  }
}

void main() {
  late Database db;
  late Directory support;
  late FakeClock clock;
  late FailingDeleteStore store;
  late ItemRepository repo;
  var ids = 0;
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);
  const quality = ImageQuality.unknown;

  setUp(() async {
    ids = 0;
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('item_repo_rb_');
    clock = FakeClock(DateTime(2026, 12, 31, 23, 59, 59));
    store = FailingDeleteStore(() async => support);
    repo = ItemRepository(
      db: db,
      photos: store,
      clock: clock,
      newId: () => 'id${++ids}',
    );
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
  });

  Future<void> addPhoto(String checkId, {String? slotId}) => repo.addPhoto(
    checkId: checkId,
    slotId: slotId,
    jpegBytes: jpeg,
    width: 10,
    height: 10,
    quality: quality,
  );

  group('xoá khi hệ thống file lỗi', () {
    test('DB đã xoá dù thư mục ảnh không xoá được (ảnh mồ côi, hồ sơ khác '
        'không bị ảnh hưởng)', () async {
      final a = await repo.createDraft('plant');
      final b = await repo.createDraft('animal');
      store.failPhotoDelete = false;
      await addPhoto(a.check.id, slotId: 'whole');
      await addPhoto(b.check.id, slotId: 'whole');

      // Lỗi xoá file được phép lan ra (UI đã bắt) nhưng DB phải sạch.
      try {
        await repo.deleteItem(a.item.id);
      } on FileSystemException {
        // chấp nhận: dữ liệu đã xoá, chỉ còn file mồ côi.
      }
      expect(await repo.getItem(a.item.id), isNull);
      expect(
        await db.query('checks', where: 'item_id = ?', whereArgs: [a.item.id]),
        isEmpty,
      );
      expect(await db.query('check_photos'), hasLength(1));
      expect((await repo.listItems()).single.item.id, b.item.id);
    });

    test('xoá hồ sơ không tồn tại: không lỗi, không đụng hồ sơ khác', () async {
      final a = await repo.createDraft('plant');
      store.failDirDelete = false;
      await repo.deleteItem('khong_co');
      expect(await repo.getItem(a.item.id), isNotNull);
    });

    test(
      'removePhoto: file không xoá được thì DB vẫn đã xoá dòng ảnh',
      () async {
        final d = await repo.createDraft('plant');
        store.failPhotoDelete = false;
        await addPhoto(d.check.id, slotId: 'whole');
        store.failPhotoDelete = true;
        final photo = (await repo.photosOfCheck(d.check.id)).single;
        try {
          await repo.removePhoto(photo.id);
        } on FileSystemException {
          // chấp nhận
        }
        expect(await repo.photosOfCheck(d.check.id), isEmpty);
      },
    );

    test('removePhoto với file_name độc hại trong DB không xoá file ngoài '
        'thư mục ảnh', () async {
      final d = await repo.createDraft('plant');
      final outside = File(p.join(support.path, 'secret.txt'))
        ..writeAsStringSync('x');
      await db.insert('check_photos', {
        'id': 'evil',
        'check_id': d.check.id,
        'slot_id': null,
        'file_name': '../../secret.txt',
        'width': 1,
        'height': 1,
        'quality_json': 'null',
        'sort_order': 0,
        'created_at': 1,
      });
      store.failPhotoDelete = false;
      await expectLater(
        repo.removePhoto('evil'),
        throwsA(isA<PhotoStoreException>()),
      );
      expect(outside.existsSync(), isTrue);
    });
  });

  group('addPhoto khi DB lỗi', () {
    test('xoá file vừa ghi và ném lại lỗi gốc', () async {
      final sabotage = SabotageStore(() async => support, db);
      final r = ItemRepository(
        db: db,
        photos: sabotage,
        clock: clock,
        newId: () => 'x${++ids}',
      );
      final d = await r.createDraft('plant');
      await expectLater(
        r.addPhoto(
          checkId: d.check.id,
          slotId: 's',
          jpegBytes: jpeg,
          width: 1,
          height: 1,
          quality: quality,
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect(sabotage.deleted, hasLength(1));
      final dir = Directory(p.join(support.path, 'items', d.item.id));
      expect(dir.existsSync() ? dir.listSync() : <FileSystemEntity>[], isEmpty);
    });

    test('ghi nhiều ảnh liên tiếp: sort_order không trùng', () async {
      final d = await repo.createDraft('plant');
      store.failPhotoDelete = false;
      for (var i = 0; i < 5; i++) {
        await addPhoto(d.check.id);
      }
      final orders = (await repo.photosOfCheck(d.check.id))
          .map((e) => e.sortOrder);
      expect(orders.toList(), [0, 1, 2, 3, 4]);
    });
  });

  group('updateInfo / updateContext trên đối tượng không tồn tại', () {
    test(
      'updateContext cho check không có: không lỗi, không đổi dữ liệu',
      () async {
        final d = await repo.createDraft('plant');
        await repo.updateContext('khong_co', {'a': 'b'});
        expect((await repo.getCheck(d.check.id))!.contextAnswers, isEmpty);
      },
    );

    test('updateInfo/setFavorite cho hồ sơ không có: không lỗi', () async {
      await repo.updateInfo('khong_co', title: 'x');
      await repo.setFavorite('khong_co', true);
      expect(await repo.listItems(), isEmpty);
    });

    test('updateContext xoá trắng (map rỗng) ghi đè hoàn toàn', () async {
      final d = await repo.createDraft('plant');
      await repo.updateContext(d.check.id, {'a': 'b', 'c': true});
      await repo.updateContext(d.check.id, {});
      expect((await repo.getCheck(d.check.id))!.contextAnswers, isEmpty);
    });

    test(
      'updateContext chấp nhận danh sách chuỗi rỗng và tiếng Việt',
      () async {
        final d = await repo.createDraft('plant');
        await repo.updateContext(d.check.id, {
          'multi': <String>[],
          'text': 'Tưới 2 lần/tuần "ổn" \\ \n xuống dòng',
        });
        final c = await repo.getCheck(d.check.id);
        expect(c!.contextAnswers['multi'], <String>[]);
        expect(
          c.contextAnswers['text'],
          'Tưới 2 lần/tuần "ổn" \\ \n xuống dòng',
        );
      },
    );

    test(
      'updateContext với danh sách lẫn kiểu bị từ chối và không ghi gì',
      () async {
        final d = await repo.createDraft('plant');
        await repo.updateContext(d.check.id, {'a': 'giữ'});
        await expectLater(
          repo.updateContext(d.check.id, {
            'a': ['x', 1],
          }),
          throwsA(isA<DataFormatException>()),
        );
        expect((await repo.getCheck(d.check.id))!.contextAnswers, {'a': 'giữ'});
      },
    );
  });

  group('tìm kiếm', () {
    Future<void> make(String title, {List<String> tags = const []}) async {
      final d = await repo.createDraft('plant');
      await repo.updateInfo(d.item.id, title: title, tags: tags);
      clock.advance(const Duration(seconds: 1));
    }

    Future<List<String>> search(String q, {ItemFilter? base}) async => [
      for (final s in await repo.listItems(
        (base ?? const ItemFilter()).copyWith(query: q),
      ))
        s.item.title,
    ];

    test(
      'chuỗi rỗng và chỉ khoảng trắng/tab/xuống dòng trả về tất cả',
      () async {
        await make('A');
        await make('B');
        expect(await search(''), hasLength(2));
        expect(await search('   '), hasLength(2));
        expect(await search('\t\n '), hasLength(2));
      },
    );

    test(
      '"_" chỉ khớp dấu gạch dưới thật, không phải ký tự đại diện',
      () async {
        await make('a_b');
        await make('axb');
        expect(await search('a_b'), ['a_b']);
        expect(await search('_'), ['a_b']);
      },
    );

    test('"%" giữa từ không là ký tự đại diện', () async {
      await make('giảm 50% hôm nay');
      await make('giảm 50 hôm nay');
      expect(await search('50%'), ['giảm 50% hôm nay']);
      expect(await search('a%b'), isEmpty);
    });

    test('dấu gạch chéo ngược khớp đúng ký tự và không phá câu SQL', () async {
      await make(r'thư mục C:\cay');
      await make('cây thường');
      expect(await search(r'c:\cay'), [r'thư mục C:\cay']);
      expect(await search(r'\\'), isEmpty);
      expect(await search(r'\%'), isEmpty);
    });

    test('ký tự SQL/Unicode lạ không gây lỗi', () async {
      await make('Cây "quote" it\'s');
      for (final q in [
        "'",
        '"',
        ';',
        '--',
        '/*',
        '[',
        ']',
        '(',
        ')',
        '😀',
        '\u0000',
      ]) {
        await search(q); // chỉ cần không ném lỗi
      }
      expect(await search("it's"), ['Cây "quote" it\'s']);
    });

    test(
      'tiếng Việt: hoa/thường, có dấu/không dấu, đ/Đ, NFD (dấu rời)',
      () async {
        await make('Đào Tiên');
        await make('Hoa hồng');
        expect(await search('dao tien'), ['Đào Tiên']);
        expect(await search('ĐÀO'), ['Đào Tiên']);
        expect(await search('đao'), ['Đào Tiên']);
        // "Hồng" ở dạng NFD: o + dấu mũ + dấu huyền rời.
        expect(await search('Ho\u0302\u0300ng'), ['Hoa hồng']);
        expect(await search('HOA   HONG'), ['Hoa hồng']);
      },
    );

    test('lưu tiêu đề NFD vẫn tìm được bằng không dấu', () async {
      await make('Tra\u0302\u0300u ba\u0300');
      expect(await search('trau ba'), hasLength(1));
    });

    test('kết hợp danh mục + yêu thích + từ khoá', () async {
      Future<void> mk(String cat, String title, bool fav) async {
        final d = await repo.createDraft(cat);
        await repo.updateInfo(d.item.id, title: title);
        if (fav) await repo.setFavorite(d.item.id, true);
        clock.advance(const Duration(seconds: 1));
      }

      await mk('plant', 'Trầu bà', true);
      await mk('plant', 'Trầu bà con', false);
      await mk('animal', 'Trầu mèo', true);
      await mk('plant', 'Lan', true);
      const all = ItemFilter(categoryId: 'plant', favoritesOnly: true);
      expect(await search('trau', base: all), ['Trầu bà']);
      expect(await search('khong co', base: all), isEmpty);
      expect(await search('', base: all), unorderedEquals(['Trầu bà', 'Lan']));
    });

    test('categoryId không tồn tại → rỗng, không lỗi', () async {
      await make('A');
      expect(
        await repo.listItems(const ItemFilter(categoryId: 'zzz')),
        isEmpty,
      );
    });

    test('từ khoá rất dài (10.000 ký tự) không lỗi', () async {
      await make('A');
      expect(await search('a' * 10000), isEmpty);
    });
  });

  group('lượt kiểm tra mới nhất và ảnh đại diện', () {
    Future<String> addCheck(String itemId, String id, int createdAt) async {
      await db.insert('checks', {
        'id': id,
        'item_id': itemId,
        'state': 'done',
        'context_json': '{}',
        'created_at': createdAt,
        'updated_at': createdAt,
      });
      return id;
    }

    test('lượt mới nhất chưa có ảnh: latestCheck là lượt mới, ảnh đại diện '
        'lấy từ lượt cũ (không null/không lỗi)', () async {
      store.failPhotoDelete = false;
      final d = await repo.createDraft('plant');
      await addPhoto(d.check.id, slotId: 'whole');
      final newer = await addCheck(d.item.id, 'newer', clock.nowMs() + 60000);
      final s = (await repo.listItems()).single;
      expect(s.latestCheck!.id, newer);
      expect(s.coverPhoto, isNotNull);
      expect(s.coverPhoto!.checkId, d.check.id);
    });

    test('nhiều lượt: ảnh đại diện thuộc lượt mới nhất có ảnh', () async {
      final d = await repo.createDraft('plant');
      final t = clock.nowMs();
      await addCheck(d.item.id, 'mid', t + 1000);
      await addCheck(d.item.id, 'last', t + 2000);
      for (final c in ['mid', 'last']) {
        await db.insert('check_photos', {
          'id': 'p_$c',
          'check_id': c,
          'file_name': '$c.jpg',
          'width': 1,
          'height': 1,
          'quality_json': 'null',
          'sort_order': 0,
          'created_at': t,
        });
      }
      final s = (await repo.listItems()).single;
      expect(s.latestCheck!.id, 'last');
      expect(s.coverPhoto!.id, 'p_last');
    });

    test(
      'hai lượt cùng created_at: chọn lượt chèn sau (rowid lớn hơn)',
      () async {
        final d = await repo.createDraft('plant');
        final t = clock.nowMs();
        await addCheck(d.item.id, 'a2', t);
        await addCheck(d.item.id, 'a3', t);
        expect((await repo.listItems()).single.latestCheck!.id, 'a3');
      },
    );

    test('hồ sơ không có lượt kiểm tra nào: latestCheck null', () async {
      await db.insert('items', {
        'id': 'orphan',
        'title': 'Mồ côi',
        'category_id': 'plant',
        'created_at': 1,
        'updated_at': 1,
      });
      final s = (await repo.listItems()).single;
      expect(s.latestCheck, isNull);
      expect(s.coverPhoto, isNull);
    });

    test('xoá ảnh cuối cùng của check mới nhất → coverPhoto về null', () async {
      store.failPhotoDelete = false;
      final d = await repo.createDraft('plant');
      await addPhoto(d.check.id, slotId: 'whole');
      final photo = (await repo.photosOfCheck(d.check.id)).single;
      await repo.removePhoto(photo.id);
      expect((await repo.listItems()).single.coverPhoto, isNull);
    });
  });

  group('thứ tự theo thời gian (đổi ngày/tháng/năm)', () {
    test('cập nhật qua nửa đêm giao thừa: hồ sơ vừa sửa lên đầu', () async {
      final a = await repo.createDraft('plant');
      clock.advance(const Duration(seconds: 2)); // sang 2027-01-01 00:00:01
      final b = await repo.createDraft('plant');
      expect(clock.now().year, 2027);
      expect((await repo.listItems()).map((s) => s.item.id), [
        b.item.id,
        a.item.id,
      ]);
      clock.advance(const Duration(days: 365));
      await repo.updateContext(a.check.id, {'x': 'y'});
      expect((await repo.listItems()).first.item.id, a.item.id);
    });

    test('cùng updated_at: ổn định, không lỗi', () async {
      await repo.createDraft('plant');
      await repo.createDraft('plant');
      expect(await repo.listItems(), hasLength(2));
    });
  });

  group('dữ liệu hỏng trong DB không làm TypeError lọt ra ngoài', () {
    Future<void> insertItem({
      String id = 'bad',
      String tags = '[]',
      Object? categoryId = 'plant',
      Object? createdAt = 1,
    }) => db.insert('items', {
      'id': id,
      'title': 'Hỏng',
      'category_id': categoryId,
      'tags': tags,
      'created_at': createdAt,
      'updated_at': 1,
    });

    Future<void> insertCheck(Map<String, Object?> extra) =>
        db.insert('checks', {
          'id': 'chk',
          'item_id': 'bad',
          'state': 'draft',
          'created_at': 1,
          'updated_at': 1,
          ...extra,
        });

    Future<void> insertPhoto(Map<String, Object?> extra) =>
        db.insert('check_photos', {
          'id': 'ph',
          'check_id': 'chk',
          'file_name': 'a.jpg',
          'width': 1,
          'height': 1,
          'quality_json': 'null',
          'sort_order': 0,
          'created_at': 1,
          ...extra,
        });

    /// Dòng hỏng không làm hỏng cả danh sách: trả về một hồ sơ lỗi kèm thông báo tiếng Việt.
    Future<void> expectVietnameseError() async {
      final list = await repo.listItems();
      expect(list, hasLength(1));
      final broken = list.single;
      expect(broken.isBroken, isTrue);
      expect(broken.item.id, 'bad');
      expect(broken.errorMessage, contains('hỏng'));
    }

    for (final tags in [
      '{bad',
      '{"a":1}',
      '"chuỗi"',
      '[1,2]',
      '[["a"]]',
      '42',
    ]) {
      test('tags = $tags', () async {
        await insertItem(tags: tags);
        await expectVietnameseError();
      });
    }

    test('tags = "null"/rỗng được coi là không có thẻ', () async {
      await insertItem(tags: 'null');
      await insertItem(id: 'bad2', tags: '');
      final list = await repo.listItems();
      expect(list.every((s) => s.item.tags.isEmpty), isTrue);
    });

    test('category_id rỗng', () async {
      await insertItem(categoryId: '');
      await expectVietnameseError();
    });

    test('created_at là chữ', () async {
      await insertItem(createdAt: 'hôm qua');
      await expectVietnameseError();
    });

    for (final ctx in [
      '{bad',
      '[]',
      '"x"',
      '5',
      '{"a":1}',
      '{"a":[1]}',
      '{"a":{"b":1}}',
      '{"a":null}',
    ]) {
      test('context_json = $ctx', () async {
        await insertItem();
        await insertCheck({'context_json': ctx});
        await expectVietnameseError();
      });
    }

    for (final col in ['identify_json', 'result_json', 'price_json']) {
      for (final v in ['[]', '"x"', '{bad', '7']) {
        test('$col = $v', () async {
          await insertItem();
          await insertCheck({col: v});
          await expectVietnameseError();
        });
      }
    }

    for (final v in ['{"a":1}', '"x"', '[1]', '{bad']) {
      test('policy_notes = $v', () async {
        await insertItem();
        await insertCheck({'policy_notes': v});
        await expectVietnameseError();
      });
    }

    test('state lạ', () async {
      await insertItem();
      await insertCheck({'state': 'bi_an'});
      await expectVietnameseError();
    });

    const okQ =
        '"sharpness":1,"brightness":1,"overexposedRatio":0,"shortSide":1';
    for (final q in [
      '{bad',
      '[]',
      '"x"',
      '{}',
      '{"sharpness":"cao","brightness":1,"overexposedRatio":0,"shortSide":1,"issues":[]}',
      '{$okQ,"issues":"blurry"}',
      '{$okQ,"issues":["khong_co"]}',
      '{$okQ,"issues":[1]}',
      '{"sharpness":1,"brightness":1,"overexposedRatio":0,"shortSide":1.5,"issues":[]}',
      '{"sharpness":1,"brightness":1,"overexposedRatio":0,"shortSide":"x","issues":[]}',
    ]) {
      test('quality_json = $q', () async {
        await insertItem();
        await insertCheck({});
        await insertPhoto({'quality_json': q});
        await expectVietnameseError();
      });
    }

    test('quality_json = "null" → dùng ImageQuality.unknown', () async {
      await insertItem();
      await insertCheck({});
      await insertPhoto({'quality_json': 'null'});
      final s = (await repo.listItems()).single;
      expect(s.coverPhoto!.quality.hasIssues, isFalse);
    });

    test('quality_json rỗng "" → dùng ImageQuality.unknown', () async {
      await insertItem();
      await insertCheck({});
      await insertPhoto({'quality_json': ''});
      expect((await repo.listItems()).single.coverPhoto, isNotNull);
    });

    test('photosOfCheck với ảnh hỏng cũng ném lỗi tiếng Việt', () async {
      await insertItem();
      await insertCheck({});
      await insertPhoto({'quality_json': '{bad'});
      await expectLater(
        repo.photosOfCheck('chk'),
        throwsA(isA<DataFormatException>()),
      );
    });

    test('getItem/getCheck với dòng hỏng ném lỗi tiếng Việt', () async {
      await insertItem(tags: '{bad');
      await insertCheck({'context_json': '[]'});
      await expectLater(
        repo.getItem('bad'),
        throwsA(isA<DataFormatException>()),
      );
      await expectLater(
        repo.getCheck('chk'),
        throwsA(isA<DataFormatException>()),
      );
    });
  });
}
