import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cooking_app/data/journal_repository.dart';
import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/features/journal/journal_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/m7_env.dart';

// PNG 1x1 hợp lệ để Image.memory giải mã được trong test.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  sqfliteFfiInit();

  testWidgets(
    'Hoàn thành → sheet nhật ký: lưu sao + ghi chú vào đúng bản ghi vừa tạo',
    (tester) async {
      final env = M7Env();
      await env.pump(tester);
      env.router.push('/cook/builtin-test?servings=4');
      await env.settle(tester);
      await tester.tap(find.text('Hoàn thành'));
      await env.settle(tester);

      expect(find.text('Ghi nhật ký bếp'), findsOneWidget);
      expect(find.text('Bỏ qua'), findsOneWidget);
      await tester.tap(find.byTooltip('4 sao'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Ghi chú cho lần sau'),
        'lần sau bớt đường',
      );
      await tester.ensureVisible(find.text('Lưu nhật ký'));
      await tester.tap(find.text('Lưu nhật ký'));
      await env.settle(tester);

      final logs = await env.run(
        tester,
        () => JournalRepository(env.db).list(),
      );
      expect(
        logs,
        hasLength(1),
      ); // cập nhật vào bản ghi vừa tạo, không tạo thêm
      expect(logs.single.recipeId, 'builtin-test');
      expect(logs.single.rating, 4);
      expect(logs.single.note, 'lần sau bớt đường');
      expect(logs.single.photoPath, isNull);
      expect(find.text('Ghi nhật ký bếp'), findsNothing);
      await env.dispose(tester);
    },
  );

  testWidgets('Bỏ qua: vẫn ghi lần nấu nhưng không có chi tiết nhật ký', (
    tester,
  ) async {
    final env = M7Env();
    await env.pump(tester);
    env.router.push('/cook/builtin-test?servings=4');
    await env.settle(tester);
    await tester.tap(find.text('Hoàn thành'));
    await env.settle(tester);
    await tester.tap(find.text('Bỏ qua'));
    await env.settle(tester);

    final logs = await env.run(tester, () => JournalRepository(env.db).list());
    expect(logs, hasLength(1));
    expect(logs.single.hasDetails, isFalse);
    await env.dispose(tester);
  });

  testWidgets(
    'chọn ảnh: file nằm trong thư mục app journal/<id>.jpg, DB không giữ đường dẫn tạm',
    (tester) async {
      final env = M7Env();
      env.images.images = [_png];
      await env.pump(tester);
      env.router.push('/cook/builtin-test?servings=4');
      await env.settle(tester);
      await tester.tap(find.text('Hoàn thành'));
      await env.settle(tester);
      await tester.tap(find.text('Chọn ảnh'));
      await env.settle(tester);
      await tester.ensureVisible(find.text('Lưu nhật ký'));
      await tester.tap(find.text('Lưu nhật ký'));
      await env.settle(tester);
      await env.settle(tester); // ghi file thật chậm hơn ghi DB

      final entry = (await env.run(
        tester,
        () => JournalRepository(env.db).list(),
      )).single;
      expect(entry.photoPath, 'journal/${entry.id}.jpg');
      final file = File('${env.photoDir.path}/journal/${entry.id}.jpg');
      expect(file.existsSync(), isTrue);
      expect(file.readAsBytesSync(), _png);
      await env.dispose(tester);
    },
  );

  testWidgets('AI nhận xét: hiện nhận xét và lưu vào ai_feedback', (
    tester,
  ) async {
    final env = M7Env(
      replies: [FakeReply.text('Màu đẹp, lần sau giảm đường.')],
    );
    await env.pump(tester);
    env.router.push('/cook/builtin-test?servings=4');
    await env.settle(tester);
    await tester.tap(find.text('Hoàn thành'));
    await env.settle(tester);
    await tester.tap(find.text('AI nhận xét'));
    await env.settle(tester);
    expect(find.text('Màu đẹp, lần sau giảm đường.'), findsOneWidget);
    expect(find.text('AI nhận xét lại'), findsOneWidget);
    await tester.ensureVisible(find.text('Lưu nhật ký'));
    await tester.tap(find.text('Lưu nhật ký'));
    await env.settle(tester);

    final entry = (await env.run(
      tester,
      () => JournalRepository(env.db).list(),
    )).single;
    expect(entry.aiFeedback, 'Màu đẹp, lần sau giảm đường.');
    await env.dispose(tester);
  });

  testWidgets(
    'AI nhận xét khi chưa có key: báo lỗi tiếng Việt, không gọi mạng',
    (tester) async {
      final env = M7Env(hasKey: false);
      await env.pump(tester);
      env.router.push('/cook/builtin-test?servings=4');
      await env.settle(tester);
      await tester.tap(find.text('Hoàn thành'));
      await env.settle(tester);
      await tester.tap(find.text('AI nhận xét'));
      await env.settle(tester);
      expect(find.textContaining('Chưa có Gemini API Key'), findsOneWidget);
      expect(env.adapter.requests, isEmpty);
      await env.dispose(tester);
    },
  );

  testWidgets('bản nháp AI không lưu thì không có sheet nhật ký', (
    tester,
  ) async {
    final env = M7Env();
    await env.pump(tester);
    env.container
        .read(draftRecipesProvider.notifier)
        .put(testRecipe(id: 'draft-x'));
    env.router.push('/cook/draft-x?servings=4');
    await env.settle(tester);
    await tester.tap(find.text('Hoàn thành'));
    await env.settle(tester);
    await tester.tap(find.text('Không lưu'));
    await env.settle(tester);
    expect(find.text('Ghi nhật ký bếp'), findsNothing);
    await env.dispose(tester);
  });

  group('màn Nhật ký bếp', () {
    Future<List<int>> seedLogs(M7Env env) async {
      final a = await env.recipes.logCooked(
        recipeId: 'builtin-test',
        servings: 4,
      );
      env.clock.advance(const Duration(hours: 2));
      final b = await env.recipes.logCooked(recipeId: 'da-xoa', servings: 2);
      final repo = JournalRepository(env.db);
      await repo.saveDetails(
        a,
        photoPath: null,
        rating: 5,
        note: 'rất ngon',
        aiFeedback: 'Đẹp mắt',
      );
      await repo.saveDetails(
        b,
        photoPath: null,
        rating: 2,
        note: '',
        aiFeedback: null,
      );
      return [a, b];
    }

    testWidgets('trống → hướng dẫn', (tester) async {
      final env = M7Env();
      await env.pump(tester, location: '/journal');
      expect(find.textContaining('Chưa có lần nấu nào'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets(
      'danh sách mới nhất trước, món đã xoá hiện nhãn an toàn, lọc theo món',
      (tester) async {
        final env = M7Env();
        await env.pump(tester, location: '/journal', seed: () => seedLogs(env));
        expect(find.text('Thịt kho trứng'), findsOneWidget);
        expect(find.text('Món không còn trong thư viện'), findsOneWidget);
        expect(find.text('rất ngon'), findsOneWidget);
        // Mới nhất (món đã xoá) nằm trên.
        expect(
          tester.getTopLeft(find.text('Món không còn trong thư viện')).dy,
          lessThan(tester.getTopLeft(find.text('Thịt kho trứng')).dy),
        );

        await tester.tap(find.byType(DropdownButtonFormField<String?>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thịt kho trứng').last);
        await tester.pumpAndSettle();
        expect(find.text('Món không còn trong thư viện'), findsNothing);
        expect(find.text('rất ngon'), findsOneWidget);
        await env.dispose(tester);
      },
    );

    testWidgets(
      'chi tiết: hiện sao/ghi chú/nhận xét AI; sửa được; xoá có xác nhận và xoá file ảnh',
      (tester) async {
        final env = M7Env();
        late int id;
        await env.pump(
          tester,
          seed: () async {
            id = (await seedLogs(env)).first;
            await env.recipes.logCooked(recipeId: 'builtin-test', servings: 4);
            await env.photoDir.create();
            Directory('${env.photoDir.path}/journal').createSync();
            File('${env.photoDir.path}/journal/$id.jpg')
                .writeAsBytesSync([1, 2]);
            await JournalRepository(env.db).saveDetails(
              id,
              photoPath: 'journal/$id.jpg',
              rating: 5,
              note: 'rất ngon',
              aiFeedback: 'Đẹp mắt',
            );
          },
        );
        env.router.push('/journal/$id');
        await env.settle(tester);
        expect(find.text('Thịt kho trứng'), findsOneWidget);
        expect(find.text('rất ngon'), findsOneWidget);
        expect(find.text('Đẹp mắt'), findsOneWidget);
        expect(find.text('AI nhận xét'), findsOneWidget);

        // Sửa ghi chú.
        await tester.tap(find.byTooltip('Sửa'));
        await env.settle(tester);
        await tester.enterText(
          find.widgetWithText(TextField, 'Ghi chú cho lần sau'),
          'đã sửa ghi chú',
        );
        await tester.ensureVisible(find.text('Lưu nhật ký'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lưu nhật ký'));
        await env.settle(tester);
        expect(find.text('Sửa nhật ký'), findsNothing); // đã lưu, về chế độ xem
        expect(
          (await env.run(
            tester,
            () => JournalRepository(env.db).getById(id),
          ))!.note,
          'đã sửa ghi chú',
        );

        // Xoá: hỏi xác nhận; "Giữ lại" không xoá.
        await tester.tap(find.byTooltip('Xoá'));
        await env.settle(tester);
        expect(find.text('Xoá lần nấu này?'), findsOneWidget);
        await tester.tap(find.text('Giữ lại'));
        await env.settle(tester);
        expect(
          await env.run(tester, () => JournalRepository(env.db).getById(id)),
          isNotNull,
        );
        final file = File('${env.photoDir.path}/journal/$id.jpg');
        expect(file.existsSync(), isTrue);

        await tester.tap(find.byTooltip('Xoá'));
        await env.settle(tester);
        await tester.tap(find.text('Xoá'));
        await env.settle(tester);
        expect(
          await env.run(tester, () => JournalRepository(env.db).getById(id)),
          isNull,
        );
        expect(file.existsSync(), isFalse);
        await env.dispose(tester);
      },
    );

    testWidgets('chi tiết lần nấu không tồn tại → thông báo, không crash', (
      tester,
    ) async {
      final env = M7Env();
      await env.pump(tester, location: '/journal/12345');
      expect(find.text('Không tìm thấy lần nấu này.'), findsOneWidget);
      await env.dispose(tester);
    });
  });

  group('"Lần nấu gần nhất" và Home', () {
    testWidgets(
      'Chi tiết món: hiện ngày, sao, ghi chú của lần nấu mới nhất; ẩn khi chưa nấu',
      (tester) async {
        final env = M7Env();
        await env.pump(tester, location: '/recipes/builtin-test');
        expect(find.text('Lần nấu gần nhất'), findsNothing);
        await env.dispose(tester);

        final env2 = M7Env();
        await env2.pump(
          tester,
          seed: () async {
            final old = await env2.recipes.logCooked(
              recipeId: 'builtin-test',
              servings: 4,
            );
            env2.clock.advance(const Duration(days: 1));
            final latest = await env2.recipes.logCooked(
              recipeId: 'builtin-test',
              servings: 4,
            );
            final repo = JournalRepository(env2.db);
            await repo.saveDetails(
              old,
              photoPath: null,
              rating: 2,
              note: 'CŨ',
              aiFeedback: null,
            );
            await repo.saveDetails(
              latest,
              photoPath: null,
              rating: 5,
              note: 'lần sau thêm tiêu',
              aiFeedback: null,
            );
          },
        );
        env2.router.push('/recipes/builtin-test');
        await env2.settle(tester);
        expect(find.text('Lần nấu gần nhất'), findsOneWidget);
        expect(find.text('lần sau thêm tiêu'), findsOneWidget);
        expect(find.text('CŨ'), findsNothing);
        expect(find.textContaining('04/12/2026'), findsOneWidget);
        expect(find.byIcon(Icons.star), findsNWidgets(5));
        await env2.dispose(tester);
      },
    );

    testWidgets('Home: đếm số lần nấu trong 7 ngày gần nhất', (tester) async {
      final env = M7Env(now: DateTime(2026, 12, 3, 7), realHome: true);
      await env.pump(
        tester,
        seed: () async {
          await env.recipes.logCooked(recipeId: 'builtin-test', servings: 4);
          await env.recipes.logCooked(recipeId: 'builtin-test', servings: 4);
          env.clock.advance(const Duration(days: -9));
          await env.recipes.logCooked(recipeId: 'builtin-test', servings: 4);
          env.clock.advance(const Duration(days: 9));
        },
      );
      expect(find.byType(CookedThisWeekCard), findsOneWidget);
      expect(find.text('Tuần này bạn đã tự nấu 2 lần'), findsOneWidget);
      await env.dispose(tester);
    });

    testWidgets('Home: chưa nấu lần nào → câu khích lệ, không crash', (
      tester,
    ) async {
      final env = M7Env(now: DateTime(2026, 12, 3, 7), realHome: true);
      await env.pump(tester);
      expect(find.text('Tuần này bạn chưa nấu lần nào'), findsOneWidget);
      await env.dispose(tester);
    });
  });
}
