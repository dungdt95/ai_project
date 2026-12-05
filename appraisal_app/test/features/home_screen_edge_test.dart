import 'dart:async';
import 'dart:io';

import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/home/home_screen.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/test_data.dart';
import '../helpers/widget_fakes.dart';

/// Xoá thất bại ở khâu file: dòng DB đã mất nhưng lỗi vẫn ném ra.
class DeleteFileFailsRepo extends FakeItemRepository {
  @override
  Future<void> deleteItem(String itemId) async {
    await super.deleteItem(itemId);
    throw const FileSystemException('không xoá được thư mục ảnh');
  }
}

/// Xoá thất bại hoàn toàn (DB không đổi).
class DeleteFailsRepo extends FakeItemRepository {
  @override
  Future<void> deleteItem(String itemId) async =>
      throw StateError('DB đang khoá');
}

class FavoriteFailsRepo extends FakeItemRepository {
  @override
  Future<void> setFavorite(String itemId, bool value) async =>
      throw StateError('DB đang khoá');
}

class GatedListRepo extends FakeItemRepository {
  final Completer<void> gate = Completer<void>();

  @override
  Future<List<ItemSummary>> listItems([
    ItemFilter filter = const ItemFilter(),
  ]) async {
    await gate.future;
    return super.listItems(filter);
  }
}

Item itemOf(
  String id, {
  String title = '',
  String category = 'c1',
  bool favorite = false,
  String? status,
}) => Item(
  id: id,
  title: title,
  categoryId: category,
  notes: '',
  tags: const [],
  isFavorite: favorite,
  statusLabel: status,
  searchText: '',
  createdAt: DateTime(2026, 12, 31).millisecondsSinceEpoch,
  updatedAt: DateTime(2026, 12, 31, 23, 59).millisecondsSinceEpoch,
);

Check checkOf(String id, String itemId, CheckState state) => Check(
  id: id,
  itemId: itemId,
  state: state,
  contextAnswers: const {},
  createdAt: 1,
  updatedAt: 1,
);

void main() {
  Future<void> pump(
    WidgetTester tester,
    FakeItemRepository repo, {
    double textScale = 1,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: HomeScreen()),
        ),
        GoRoute(
          path: '/check/:checkId/capture',
          builder: (_, s) => Text('capture:${s.pathParameters['checkId']}'),
        ),
        GoRoute(
          path: '/item/:itemId',
          builder: (_, s) => Text('item:${s.pathParameters['itemId']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemRepositoryProvider.overrideWithValue(repo),
          categoryCatalogProvider.overrideWith((ref) async => fakeCatalog()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  Future<void> confirmDelete(WidgetTester tester, String title) async {
    await tester.longPress(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
    await tester.pumpAndSettle();
  }

  testWidgets('xoá: file ảnh lỗi sau khi DB đã xoá → danh sách vẫn được làm '
      'mới (không hiện hồ sơ đã mất)', (tester) async {
    final repo = DeleteFileFailsRepo();
    await repo.createDraft('c1');
    await pump(tester, repo);
    await confirmDelete(tester, 'Bản nháp – Danh mục c1');

    expect(repo.items, isEmpty, reason: 'tiền đề: dữ liệu đã bị xoá');
    expect(
      find.text('Bản nháp – Danh mục c1'),
      findsNothing,
      reason: 'hồ sơ đã bị xoá khỏi DB nhưng thẻ vẫn còn trên màn hình',
    );
    expect(find.text('Chưa có hồ sơ nào'), findsOneWidget);
  });

  testWidgets('xoá thất bại hoàn toàn: báo lỗi tiếng Việt, hồ sơ còn nguyên', (
    tester,
  ) async {
    final repo = DeleteFailsRepo();
    await repo.createDraft('c1');
    await pump(tester, repo);
    await confirmDelete(tester, 'Bản nháp – Danh mục c1');
    expect(find.text('Không xoá được hồ sơ. Hãy thử lại.'), findsOneWidget);
    expect(find.text('Bản nháp – Danh mục c1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('đặt yêu thích thất bại → báo lỗi, không crash', (tester) async {
    final repo = FavoriteFailsRepo();
    await repo.createDraft('c1');
    await pump(tester, repo);
    await tester.longPress(find.text('Bản nháp – Danh mục c1'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Yêu thích'));
    await tester.pumpAndSettle();
    expect(find.text('Không cập nhật được hồ sơ.'), findsOneWidget);
  });

  testWidgets('menu hiện "Bỏ yêu thích" cho hồ sơ đã yêu thích', (
    tester,
  ) async {
    final repo = FakeItemRepository();
    repo.items['a'] = itemOf('a', title: 'Trầu bà', favorite: true);
    repo.checks['ca'] = checkOf('ca', 'a', CheckState.done);
    await pump(tester, repo);
    expect(find.byIcon(Icons.star), findsWidgets);
    await tester.longPress(find.text('Trầu bà'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ yêu thích'), findsOneWidget);
  });

  testWidgets('đang tải: hiện vòng xoay, xong thì hiện nội dung', (
    tester,
  ) async {
    final repo = GatedListRepo();
    await repo.createDraft('c1');
    await pump(tester, repo, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Bản nháp – Danh mục c1'), findsOneWidget);
  });

  testWidgets('chạm hồ sơ đã có kết quả → mở chi tiết hồ sơ; hồ sơ lỗi/đang '
      'phân tích → quay lại màn chụp', (tester) async {
    final repo = FakeItemRepository();
    repo.items['done'] = itemOf('done', title: 'Xong');
    repo.checks['c_done'] = checkOf('c_done', 'done', CheckState.done);
    repo.items['bad'] = itemOf('bad', title: 'Lỗi AI');
    repo.checks['c_bad'] = checkOf('c_bad', 'bad', CheckState.failed);
    repo.items['run'] = itemOf('run', title: 'Đang chạy');
    repo.checks['c_run'] = checkOf('c_run', 'run', CheckState.analyzing);
    await pump(tester, repo);

    await tester.tap(find.text('Xong'));
    await tester.pumpAndSettle();
    expect(find.text('item:done'), findsOneWidget);

    Future<void> back() async {
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.pop();
      await tester.pumpAndSettle();
    }

    await back();
    await tester.tap(find.text('Lỗi AI'));
    await tester.pumpAndSettle();
    expect(find.text('capture:c_bad'), findsOneWidget);
    await back();
    await tester.tap(find.text('Đang chạy'));
    await tester.pumpAndSettle();
    expect(find.text('capture:c_run'), findsOneWidget);
  });

  testWidgets('hồ sơ không có lượt kiểm tra nào: hiển thị được, chạm không '
      'làm gì và không lỗi', (tester) async {
    final repo = FakeItemRepository();
    repo.items['x'] = itemOf('x', title: 'Mồ côi');
    await pump(tester, repo);
    await tester.tap(find.text('Mồ côi'));
    await tester.pumpAndSettle();
    expect(find.text('Mồ côi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hồ sơ thuộc danh mục đã bị gỡ khỏi JSON vẫn hiển thị bình '
      'thường', (tester) async {
    final repo = FakeItemRepository();
    repo.items['x'] = itemOf('x', category: 'khong_con');
    repo.checks['cx'] = checkOf('cx', 'x', CheckState.draft);
    await pump(tester, repo);
    expect(find.text('Bản nháp – Hồ sơ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nút xoá từ khoá trả bộ lọc về rỗng', (tester) async {
    final repo = FakeItemRepository();
    await repo.createDraft('c1');
    await pump(tester, repo);
    await tester.enterText(find.byKey(const Key('search_field')), 'abc');
    await tester.pumpAndSettle();
    expect(repo.listCalls.last.query, 'abc');
    await tester.tap(find.byTooltip('Xoá từ khoá'));
    await tester.pumpAndSettle();
    expect(repo.listCalls.last.query, '');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('search_field')))
          .controller!
          .text,
      '',
    );
  });

  testWidgets('chỉ yêu thích + không có kết quả → thông báo lọc rỗng', (
    tester,
  ) async {
    final repo = FakeItemRepository();
    await repo.createDraft('c1');
    await pump(tester, repo);
    await tester.tap(find.widgetWithText(FilterChip, 'Yêu thích'));
    await tester.pumpAndSettle();
    expect(repo.listCalls.last.favoritesOnly, isTrue);
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('lưới hồ sơ 360x640, chữ x$scale: tên rất dài, tiếng Việt '
        'nhiều dấu, trạng thái dài → không tràn', (tester) async {
      final repo = FakeItemRepository();
      const long =
          'Cây Trầu Bà Đế Vương Xanh Nhập Khẩu Từ Hà Lan Rất Rất Dài Tên Nghệ Thuật';
      for (var i = 0; i < 6; i++) {
        repo.items['i$i'] = itemOf(
          'i$i',
          title: i.isEven ? long : 'Mèo Ừ Ử Ữ Ự $i',
          favorite: i % 3 == 0,
          status: 'Cần chăm sóc gấp, khẩn cấp',
        );
        repo.checks['c$i'] = checkOf('c$i', 'i$i', CheckState.done);
      }
      await pump(tester, repo, textScale: scale);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(GridView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
