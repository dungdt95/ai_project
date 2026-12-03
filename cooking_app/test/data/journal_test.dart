import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cooking_app/core/ai/ai_settings.dart';
import 'package:cooking_app/core/ai/gemini_client.dart';
import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/services/image_service.dart';
import 'package:cooking_app/core/services/journal_photo_store.dart';
import 'package:cooking_app/data/journal_repository.dart';
import 'package:cooking_app/data/journal_service.dart';
import 'package:cooking_app/data/recipe_ai_service.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

class _Images extends FakeImageService {
  final List<Uint8List> compressed = [];

  @override
  Future<Uint8List> compress(
    Uint8List raw, {
    int dimension = ImageService.maxDimension,
    int quality = ImageService.jpegQuality,
  }) async {
    compressed.add(raw);
    return Uint8List.fromList([...raw, 0xAA]); // đánh dấu "đã nén"
  }
}

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late FakeClock clock;
  late RecipeRepository recipes;
  late JournalRepository repo;
  late Directory root;
  late FileJournalPhotoStore store;
  late JournalService service;
  late FakeAdapter adapter;
  late _Images images;
  final storeCompressed = <Uint8List>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime(2026, 12, 3, 18));
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    recipes = RecipeRepository(db, clock);
    repo = JournalRepository(db);
    root = Directory.systemTemp.createTempSync('bepnha_journal_');
    storeCompressed.clear();
    store = FileJournalPhotoStore(
      root,
      compress: (raw) async {
        storeCompressed.add(raw);
        return raw; // nén thật cần plugin; ở đây chỉ kiểm lệnh gọi
      },
    );
    adapter = FakeAdapter([FakeReply.text('Màu lên đẹp. Lần sau giảm đường.')]);
    images = _Images();
    service = JournalService(
      repo: repo,
      photos: store,
      ai: RecipeAiService(
        client: fakeGeminiClient(adapter),
        keys: MemoryKeyStore('KEY'),
        settings: AiSettingsStore(prefs),
        clock: clock,
      ),
      images: images,
    );
  });

  tearDown(() async {
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<int> cook(String id, {int servings = 4}) =>
      recipes.logCooked(recipeId: id, servings: servings);

  group('logCooked + repository', () {
    test('logCooked trả id bản ghi vừa tạo (khác nhau mỗi lần)', () async {
      final a = await cook('r1');
      final b = await cook('r1');
      expect(b, isNot(a));
      expect((await repo.getById(a))!.recipeId, 'r1');
      expect(await recipes.cookedCount('r1'), 2);
    });

    test('latestFor, list theo món, mới nhất trước', () async {
      final first = await cook('r1');
      clock.advance(const Duration(hours: 1));
      final second = await cook('r1');
      clock.advance(const Duration(hours: 1));
      final other = await cook('r2');
      expect((await repo.latestFor('r1'))!.id, second);
      expect((await repo.list()).map((e) => e.id), [other, second, first]);
      expect((await repo.list(recipeId: 'r1')).map((e) => e.id), [
        second,
        first,
      ]);
      expect(await repo.latestFor('khong-co'), isNull);
    });

    test('countSince: chỉ đếm các lần nấu trong 7 ngày gần nhất', () async {
      await cook('r1'); // hôm nay
      clock.advance(const Duration(days: -8));
      await cook('r1'); // 8 ngày trước
      final since = DateTime(
        2026,
        12,
        3,
        18,
      ).subtract(const Duration(days: 7)).millisecondsSinceEpoch;
      expect(await repo.countSince(since), 1);
      expect(await repo.countSince(0), 2);
    });
  });

  group('JournalService.save', () {
    test('ảnh: copy vào journal/<logId>.jpg trong thư mục app, không giữ đường dẫn tạm', () async {
      final id = await cook('r1');
      final picked = Uint8List.fromList([1, 2, 3]);
      final saved = await service.save(
        id,
        newPhoto: picked,
        rating: 4,
        note: '  lần sau bớt đường  ',
      );
      expect(saved!.photoPath, 'journal/$id.jpg');
      expect(saved.rating, 4);
      expect(saved.note, 'lần sau bớt đường');
      final file = File('${root.path}/journal/$id.jpg');
      expect(file.existsSync(), isTrue);
      expect(file.readAsBytesSync(), [1, 2, 3]);
      expect(storeCompressed.single, picked); // đi qua bộ nén 1280px/80
      expect(p.equals(store.resolve(saved.photoPath)!.path, file.path), isTrue);
    });

    test('đổi ảnh ghi đè cùng tên; bỏ ảnh xoá file', () async {
      final id = await cook('r1');
      await service.save(id, newPhoto: Uint8List.fromList([1]));
      await service.save(id, newPhoto: Uint8List.fromList([9, 9]));
      final file = File('${root.path}/journal/$id.jpg');
      expect(file.readAsBytesSync(), [9, 9]);
      expect(Directory('${root.path}/journal').listSync(), hasLength(1));

      final cleared = await service.save(id, removePhoto: true);
      expect(cleared!.photoPath, isNull);
      expect(file.existsSync(), isFalse);
    });

    test('lưu không đụng ảnh giữ nguyên ảnh cũ', () async {
      final id = await cook('r1');
      await service.save(id, newPhoto: Uint8List.fromList([5]));
      final again = await service.save(id, rating: 2, note: 'x');
      expect(again!.photoPath, 'journal/$id.jpg');
      expect(File('${root.path}/journal/$id.jpg').existsSync(), isTrue);
    });

    test(
      'sao ngoài 1–5 → bỏ; ghi chú cắt 1000 ký tự; nhận xét rỗng → null',
      () async {
        final id = await cook('r1');
        for (final bad in [0, 6, -1]) {
          expect((await service.save(id, rating: bad))!.rating, isNull);
        }
        final s = await service.save(
          id,
          rating: 5,
          note: 'a' * 1500,
          aiFeedback: '   ',
        );
        expect(s!.rating, 5);
        expect(s.note.length, 1000);
        expect(s.aiFeedback, isNull);
        expect(
          (await service.save(id, aiFeedback: ' Ngon '))!.aiFeedback,
          'Ngon',
        );
      },
    );

    test('bản ghi không còn → null, không tạo file', () async {
      expect(
        await service.save(999, newPhoto: Uint8List.fromList([1])),
        isNull,
      );
      expect(Directory('${root.path}/journal').existsSync(), isFalse);
    });
  });

  group('xoá nhật ký', () {
    test('xoá bản ghi và file ảnh; xoá lần nữa không lỗi', () async {
      final id = await cook('r1');
      await service.save(id, newPhoto: Uint8List.fromList([1]));
      final file = File('${root.path}/journal/$id.jpg');
      expect(file.existsSync(), isTrue);

      await service.delete(id);
      expect(await repo.getById(id), isNull);
      expect(file.existsSync(), isFalse);
      await service.delete(id);
    });

    test('xoá lần nấu không ảnh vẫn được', () async {
      final id = await cook('r1');
      await service.delete(id);
      expect(await repo.list(), isEmpty);
    });
  });

  group('JournalPhotoStore an toàn đường dẫn', () {
    test('chỉ nhận journal/<số>.jpg', () {
      for (final bad in [
        null,
        '',
        '../x.jpg',
        'journal/../x.jpg',
        '/etc/passwd',
        'journal/abc.jpg',
        'journal/1.png',
        'C:\\Windows\\a.jpg',
      ]) {
        expect(store.resolve(bad), isNull, reason: '$bad');
      }
      expect(store.resolve('journal/12.jpg'), isNotNull);
    });

    test('delete với đường dẫn lạ không xoá file ngoài thư mục', () async {
      final outside = File(
        '${root.parent.path}/bepnha_outside_${root.path.hashCode}.jpg',
      )..writeAsBytesSync([1]);
      addTearDown(() {
        if (outside.existsSync()) outside.deleteSync();
      });
      await store.delete('../${outside.uri.pathSegments.last}');
      expect(outside.existsSync(), isTrue);
    });
  });

  group('AI nhận xét', () {
    test('nén ảnh ≤ 1024px trước khi gửi; gửi kèm tên món + ghi chú', () async {
      final text = await service.requestFeedback(
        dishName: 'Thịt kho',
        rating: 5,
        note: 'hơi mặn',
        profile: const FamilyProfile(),
        newPhoto: Uint8List.fromList([7, 7]),
      );
      expect(text, 'Màu lên đẹp. Lần sau giảm đường.');
      expect(images.compressed.single, [7, 7]);
      final parts =
          (((adapter.bodies.single as Map)['contents'] as List).first
                  as Map)['parts']
              as List;
      final inline = (parts[1] as Map)['inline_data'] as Map;
      expect(inline['data'], base64Encode([7, 7, 0xAA]));
      final prompt = (parts.first as Map)['text'] as String;
      expect(prompt, contains('Thịt kho'));
      expect(prompt, contains('hơi mặn'));
    });

    test(
      'dùng ảnh đã lưu khi không có ảnh mới; không ảnh thì chỉ gửi chữ',
      () async {
        final id = await cook('r1');
        final saved = await service.save(id, newPhoto: Uint8List.fromList([3]));
        await service.requestFeedback(
          dishName: 'A',
          rating: null,
          note: '',
          profile: const FamilyProfile(),
          storedPath: saved!.photoPath,
        );
        expect(images.compressed.last, [3]);
        await service.requestFeedback(
          dishName: 'A',
          rating: null,
          note: '',
          profile: const FamilyProfile(),
        );
        final parts =
            (((adapter.bodies.last as Map)['contents'] as List).first
                    as Map)['parts']
                as List;
        expect(parts, hasLength(1));
      },
    );

    test('chưa có key → MissingApiKeyException', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final noKey = JournalService(
        repo: repo,
        photos: store,
        ai: RecipeAiService(
          client: fakeGeminiClient(adapter),
          keys: MemoryKeyStore(),
          settings: AiSettingsStore(prefs),
          clock: clock,
        ),
        images: images,
      );
      await expectLater(
        noKey.requestFeedback(
          dishName: 'A',
          rating: null,
          note: '',
          profile: const FamilyProfile(),
        ),
        throwsA(isA<MissingApiKeyException>()),
      );
    });
  });
}
