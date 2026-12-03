import 'dart:convert';
import 'dart:typed_data';

import 'package:cooking_app/core/services/backup_file_picker.dart';
import 'package:cooking_app/core/services/web_page_fetcher.dart';
import 'package:cooking_app/data/journal_repository.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/models/backup_data.dart';
import 'package:cooking_app/models/family_profile.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/m7_env.dart';

FakeReply _recipeReply({String title = 'Gà kho gừng'}) {
  final j = recipeJson(title: title)..remove('id');
  return FakeReply.text(jsonEncode(j));
}

void main() {
  sqfliteFfiInit();

  group('Import công thức', () {
    testWidgets('chưa có key → hướng dẫn nhập key, không gọi mạng', (
      tester,
    ) async {
      final env = M7Env(hasKey: false);
      await env.pump(tester, location: '/import');
      expect(
        find.text('Cần API Key để nhập công thức bằng AI'),
        findsOneWidget,
      );
      expect(env.adapter.requests, isEmpty);
      await tester.tap(find.text('Nhập API Key'));
      await env.settle(tester);
      expect(find.text('MÀN CÀI ĐẶT'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets('văn bản → bản nháp (user_custom) → Lưu thành user-…', (
      tester,
    ) async {
      final env = M7Env(replies: [_recipeReply()]);
      await env.pump(tester, location: '/import');
      await tester.tap(find.text('Văn bản'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Dán nội dung công thức'),
        'Gà kho gừng: gà, gừng, nước mắm. Kho 30 phút.',
      );
      await tester.tap(find.text('Trích công thức'));
      await env.settle(tester);

      // Mở Chi tiết bản nháp.
      expect(find.text('Gà kho gừng'), findsWidgets);
      expect(find.textContaining('Công thức do AI trích'), findsOneWidget);
      expect(find.text('Lưu'), findsOneWidget);
      // Prompt chứa đúng nội dung dán, key ở header.
      final parts =
          (((env.adapter.bodies.single as Map)['contents'] as List).first
                  as Map)['parts']
              as List;
      expect((parts.first as Map)['text'], contains('Gà kho gừng: gà, gừng'));
      expect(env.adapter.requests.single.headers['x-goog-api-key'], 'KEY-THU');

      await tester.tap(find.text('Lưu'));
      await env.settle(tester);
      final saved = await env.run(
        tester,
        () => env.recipes.query(
          const RecipeQuery(source: RecipeSource.userCustom),
        ),
      );
      expect(saved, hasLength(1));
      expect(saved.single.id, startsWith('user-'));
      expect(saved.single.sourceUrl, isNull);
      await env.dispose(tester);
    });

    testWidgets(
      'link bài viết: tải bằng fetcher, lưu kèm sourceUrl, hiện nguồn',
      (tester) async {
        final env = M7Env(replies: [_recipeReply(title: 'Canh chua cá')]);
        env.fetcher.html = '<h1>Canh chua cá</h1><p>Nấu 20 phút</p>';
        await env.pump(tester, location: '/import');
        await tester.enterText(
          find.widgetWithText(TextField, 'Link bài viết hoặc video YouTube'),
          'https://blog.vn/canh-chua',
        );
        await tester.tap(find.text('Trích công thức'));
        await env.settle(tester);

        expect(env.fetcher.urls.single.toString(), 'https://blog.vn/canh-chua');
        expect(find.text('Nguồn: https://blog.vn/canh-chua'), findsOneWidget);
        await tester.tap(find.text('Lưu'));
        await env.settle(tester);
        final saved = (await env.run(
          tester,
          () => env.recipes.query(
            const RecipeQuery(source: RecipeSource.userCustom),
          ),
        )).single;
        expect(saved.sourceUrl, 'https://blog.vn/canh-chua');
        await env.dispose(tester);
      },
    );

    testWidgets('link YouTube: gửi file_data, không tải trang', (tester) async {
      final env = M7Env(replies: [_recipeReply()]);
      await env.pump(tester, location: '/import');
      await tester.enterText(
        find.widgetWithText(TextField, 'Link bài viết hoặc video YouTube'),
        'https://youtu.be/abcdef123',
      );
      await tester.tap(find.text('Trích công thức'));
      await env.settle(tester);
      expect(env.fetcher.urls, isEmpty);
      final parts =
          (((env.adapter.bodies.single as Map)['contents'] as List).first
                  as Map)['parts']
              as List;
      expect(
        ((parts[1] as Map)['file_data'] as Map)['file_uri'],
        'https://www.youtube.com/watch?v=abcdef123',
      );
      await env.dispose(tester);
    });

    testWidgets(
      'TikTok: cảnh báo ngay khi gõ, bấm trích → hướng dẫn dán văn bản, không gọi mạng',
      (tester) async {
        final env = M7Env();
        await env.pump(tester, location: '/import');
        await tester.enterText(
          find.widgetWithText(TextField, 'Link bài viết hoặc video YouTube'),
          'https://www.tiktok.com/@a/video/1',
        );
        await tester.pump();
        expect(
          find.textContaining('Chưa đọc được link này (TikTok'),
          findsOneWidget,
        );
        await tester.tap(find.text('Trích công thức'));
        await env.settle(tester);
        expect(
          find.text(
            'Chưa đọc được link này. Hãy dán phần mô tả công thức vào ô văn bản.',
          ),
          findsOneWidget,
        );
        expect(env.fetcher.urls, isEmpty);
        expect(env.adapter.requests, isEmpty);
        await env.dispose(tester);
      },
    );

    testWidgets('nội dung không phải công thức → thông báo, ở lại màn Import', (
      tester,
    ) async {
      final env = M7Env(replies: [FakeReply.text('{"notRecipe": true}')]);
      await env.pump(tester, location: '/import');
      await tester.tap(find.text('Văn bản'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Dán nội dung công thức'),
        'Giá vàng hôm nay tăng mạnh',
      );
      await tester.tap(find.text('Trích công thức'));
      await env.settle(tester);
      expect(
        find.text('Không tìm thấy công thức trong nội dung này.'),
        findsOneWidget,
      );
      expect(find.text('Nhập công thức bằng AI'), findsOneWidget);
      expect(env.container.read(draftRecipesProvider), isEmpty);
      await env.dispose(tester);
    });

    testWidgets('lỗi tải trang hiện thông điệp tiếng Việt', (tester) async {
      final env = M7Env();
      env.fetcher.error = const ImportFetchException(
        'Trang web phản hồi quá chậm (quá 15 giây). Hãy dán phần mô tả công thức vào ô văn bản.',
      );
      await env.pump(tester, location: '/import');
      await tester.enterText(
        find.widgetWithText(TextField, 'Link bài viết hoặc video YouTube'),
        'https://blog.vn/x',
      );
      await tester.tap(find.text('Trích công thức'));
      await env.settle(tester);
      expect(find.textContaining('quá chậm'), findsOneWidget);
      expect(env.adapter.requests, isEmpty);
      await env.dispose(tester);
    });

    testWidgets('ảnh: chọn tối đa 4, gửi inline_data', (tester) async {
      final env = M7Env(replies: [_recipeReply()]);
      env.images.images = [
        Uint8List.fromList([1]),
        Uint8List.fromList([2]),
      ];
      await env.pump(tester, location: '/import');
      await tester.tap(find.text('Ảnh'));
      await tester.pump();
      await tester.tap(find.text('Chọn ảnh'));
      await env.settle(tester);
      expect(find.textContaining('2/4'), findsOneWidget);
      await tester.tap(find.text('Trích công thức'));
      await env.settle(tester);
      final parts =
          (((env.adapter.bodies.single as Map)['contents'] as List).first
                  as Map)['parts']
              as List;
      expect(
        parts.whereType<Map>().where((p) => p.containsKey('inline_data')),
        hasLength(2),
      );
      await env.dispose(tester);
    });

    testWidgets('ảnh: chưa chọn ảnh mà bấm trích → báo lỗi', (tester) async {
      final env = M7Env();
      await env.pump(tester, location: '/import');
      await tester.tap(find.text('Ảnh'));
      await tester.pump();
      await tester.tap(find.text('Trích công thức'));
      await env.settle(tester);
      expect(find.text('Hãy chọn ít nhất một ảnh công thức.'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets('lỗi 429 của Gemini → thông điệp thân thiện', (tester) async {
      final env = M7Env(replies: [const FakeReply(429, '{}')]);
      await env.pump(tester, location: '/import');
      await tester.tap(find.text('Văn bản'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Dán nội dung công thức'),
        'abc',
      );
      await tester.tap(find.text('Trích công thức'));
      await env.settle(tester);
      expect(find.textContaining('hết hạn mức'), findsOneWidget);
      await env.dispose(tester);
    });
  });

  group('Sao lưu & khôi phục', () {
    String backupFile({
      List<String> recipeIds = const ['user-9'],
      FamilyProfile? profile,
    }) => BackupData(
      exportedAtMs: DateTime(2026, 11, 1, 9, 30).millisecondsSinceEpoch,
      recipes: [
        for (final id in recipeIds)
          testRecipe(
            id: id,
            title: 'Món $id',
            overrides: {'source': 'user_custom'},
          ),
      ],
      favorites: recipeIds,
      familyProfile: profile,
    ).encode();

    testWidgets('xuất: chia sẻ file bepnha-backup-….json, không chứa API key', (
      tester,
    ) async {
      final env = M7Env();
      await env.pump(tester, location: '/backup');
      await env.run(
        tester,
        () => env.recipes.save(
          testRecipe(id: 'user-1', overrides: {'source': 'user_custom'}),
        ),
      );
      await tester.tap(find.text('Xuất & chia sẻ file sao lưu'));
      await env.settle(tester);
      expect(env.share.files.keys.single, 'bepnha-backup-20261203-1800.json');
      final content = env.share.files.values.single;
      expect(content, isNot(contains('KEY-THU')));
      expect((jsonDecode(content) as Map)['formatVersion'], 2);
      expect(
        find.textContaining('Đã tạo bepnha-backup-20261203-1800.json'),
        findsOneWidget,
      );
      await env.dispose(tester);
    });

    testWidgets('khôi phục Gộp: hiện tóm tắt file, thêm món, làm mới hồ sơ', (
      tester,
    ) async {
      final env = M7Env();
      await env.pump(tester, location: '/backup');
      env.picker.setText(
        backupFile(profile: const FamilyProfile(defaultServings: 7)),
      );
      await tester.tap(find.text('Chọn file sao lưu'));
      await env.settle(tester);
      expect(find.text('Khôi phục từ file sao lưu'), findsOneWidget);
      expect(find.textContaining('1 món'), findsOneWidget);
      await tester.tap(find.text('Gộp'));
      await env.settle(tester);

      expect(
        find.textContaining('Đã gộp file sao lưu vào dữ liệu hiện có: 1 món'),
        findsOneWidget,
      );
      expect(
        await env.run(tester, () => env.recipes.getById('user-9')),
        isNotNull,
      );
      // Gộp không đổi hồ sơ hiện tại.
      expect(env.container.read(familyProfileProvider).defaultServings, 4);
      await env.dispose(tester);
    });

    testWidgets(
      'Thay thế phải xác nhận 2 lần; từ chối ở lần 2 thì không đổi gì',
      (tester) async {
        final env = M7Env();
        await env.pump(
          tester,
          location: '/backup',
          seed: () => env.recipes.save(
            testRecipe(id: 'user-local', overrides: {'source': 'user_custom'}),
          ),
        );
        env.picker.setText(
          backupFile(profile: const FamilyProfile(defaultServings: 7)),
        );
        await tester.tap(find.text('Chọn file sao lưu'));
        await env.settle(tester);
        await tester.tap(find.text('Thay thế'));
        await env.settle(tester);
        expect(find.text('Thay thế toàn bộ dữ liệu?'), findsOneWidget);
        await tester.tap(find.text('Tiếp tục'));
        await env.settle(tester);
        expect(find.text('Xác nhận lần cuối'), findsOneWidget);
        await tester.tap(find.text('Không, giữ nguyên'));
        await env.settle(tester);

        expect(
          await env.run(tester, () => env.recipes.getById('user-local')),
          isNotNull,
        );
        expect(
          await env.run(tester, () => env.recipes.getById('user-9')),
          isNull,
        );
        expect(find.textContaining('Đã thay thế'), findsNothing);
        await env.dispose(tester);
      },
    );

    testWidgets('Thay thế sau 2 lần xác nhận: dữ liệu và hồ sơ được thay', (
      tester,
    ) async {
      final env = M7Env();
      await env.pump(
        tester,
        location: '/backup',
        seed: () => env.recipes.save(
          testRecipe(id: 'user-local', overrides: {'source': 'user_custom'}),
        ),
      );
      env.picker.setText(
        backupFile(profile: const FamilyProfile(defaultServings: 7)),
      );
      await tester.tap(find.text('Chọn file sao lưu'));
      await env.settle(tester);
      await tester.tap(find.text('Thay thế'));
      await env.settle(tester);
      await tester.tap(find.text('Tiếp tục'));
      await env.settle(tester);
      await tester.tap(find.text('Thay thế ngay'));
      await env.settle(tester);

      expect(
        find.textContaining('Đã thay thế dữ liệu bằng file sao lưu'),
        findsOneWidget,
      );
      expect(
        await env.run(tester, () => env.recipes.getById('user-local')),
        isNull,
      );
      expect(
        await env.run(tester, () => env.recipes.getById('user-9')),
        isNotNull,
      );
      expect(env.container.read(familyProfileProvider).defaultServings, 7);
      await env.dispose(tester);
    });

    testWidgets(
      'file hỏng / sai phiên bản / quá lớn → lỗi tiếng Việt, dữ liệu không đổi',
      (tester) async {
        final env = M7Env();
        await env.pump(
          tester,
          location: '/backup',
          seed: () => env.recipes.save(
            testRecipe(id: 'user-local', overrides: {'source': 'user_custom'}),
          ),
        );
        Future<void> tryFile(String text) async {
          env.picker.setText(text);
          await tester.tap(find.text('Chọn file sao lưu'));
          await env.settle(tester);
        }

        await tryFile('{khong phai json');
        expect(find.textContaining('không phải JSON hợp lệ'), findsOneWidget);
        await tryFile('{"formatVersion": 5}');
        expect(find.textContaining('phiên bản 5'), findsOneWidget);
        env.picker.next = PickedBackup(
          name: 'to.json',
          sizeBytes: BackupData.maxBytes + 1,
          readText: () async => '',
        );
        await tester.tap(find.text('Chọn file sao lưu'));
        await env.settle(tester);
        expect(find.textContaining('20 MB'), findsOneWidget);

        expect(
          find.text('Khôi phục từ file sao lưu'),
          findsNothing,
        ); // không bao giờ tới hộp thoại chọn chế độ
        expect(
          await env.run(tester, () => env.recipes.getById('user-local')),
          isNotNull,
        );
        expect(
          await env.run(tester, () => JournalRepository(env.db).list()),
          isEmpty,
        );
        await env.dispose(tester);
      },
    );

    testWidgets('huỷ chọn file: không có thông báo, không lỗi', (tester) async {
      final env = M7Env();
      await env.pump(tester, location: '/backup');
      env.picker.next = null;
      await tester.tap(find.text('Chọn file sao lưu'));
      await env.settle(tester);
      expect(env.picker.picks, 1);
      expect(find.textContaining('Đã '), findsNothing);
      await env.dispose(tester);
    });
  });
}
