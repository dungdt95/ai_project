import 'package:appraisal_app/core/router/app_router.dart';
import 'package:appraisal_app/data/backup_service.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../helpers/fakes.dart';
import '../helpers/m4_fakes.dart';

void main() {
  late FakeDatabase newDb;
  late FakeBackupService backup;
  late FakeBackupFilePicker picker;
  late FakeShareService share;
  late List<Database> swapped;

  Future<void> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    newDb = FakeDatabase();
    backup = FakeBackupService(database: newDb);
    picker = FakeBackupFilePicker('/cache/file_picker/backup.zip');
    share = FakeShareService();
    swapped = [];
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          secureKeyStoreProvider.overrideWithValue(MemoryKeyStore()),
          sharedPreferencesProvider.overrideWithValue(prefs),
          backupServiceProvider.overrideWithValue(backup),
          backupFilePickerProvider.overrideWithValue(picker),
          shareServiceProvider.overrideWithValue(share),
          databaseSwapperProvider.overrideWithValue(swapped.add),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> showBackup(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byKey(const Key('backup_restore_button')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'hiện mục Sao lưu với 2 nút và ghi chú không gồm API key (360×640)',
    (tester) async {
      await pump(tester);
      await showBackup(tester);
      expect(find.text('Sao lưu & khôi phục'), findsOneWidget);
      expect(find.text('Tạo bản sao lưu'), findsOneWidget);
      expect(find.text('Khôi phục từ file'), findsOneWidget);
      expect(
        find.textContaining('Không gồm API key, model và tiền tệ'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Tạo bản sao lưu: chia sẻ file zip và hiện trạng thái', (
    tester,
  ) async {
    await pump(tester);
    await showBackup(tester);
    await tester.tap(find.byKey(const Key('backup_create_button')));
    await tester.pumpAndSettle();

    expect(backup.creates, 1);
    expect(share.calls, hasLength(1));
    expect(share.calls.single.mimeType, 'application/zip');
    expect(share.calls.single.path, contains('giamdinh-backup-test.zip'));
    await showBackup(tester);
    expect(
      find.text('Đã tạo bản sao lưu: 2 hồ sơ, 5 ảnh (3.0 MB).'),
      findsOneWidget,
    );
    // Nút dùng lại được sau khi xong.
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('backup_create_button')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('Tạo bản sao lưu lỗi → thông báo tiếng Việt, không chia sẻ', (
    tester,
  ) async {
    await pump(tester);
    backup.createError = const BackupException(
      'Không tạo được bản sao lưu. Hãy kiểm tra dung lượng trống rồi thử lại.',
    );
    await showBackup(tester);
    await tester.tap(find.byKey(const Key('backup_create_button')));
    await tester.pumpAndSettle();
    await showBackup(tester);
    expect(find.textContaining('dung lượng trống'), findsOneWidget);
    expect(share.calls, isEmpty);
  });

  testWidgets('Chia sẻ lỗi (plugin) → thông báo, không lộ lỗi kỹ thuật', (
    tester,
  ) async {
    await pump(tester);
    share.error = Exception('boom');
    await showBackup(tester);
    await tester.tap(find.byKey(const Key('backup_create_button')));
    await tester.pumpAndSettle();
    await showBackup(tester);
    expect(
      find.text('Không chia sẻ được bản sao lưu. Hãy thử lại.'),
      findsOneWidget,
    );
    expect(find.textContaining('boom'), findsNothing);
  });

  testWidgets('Khôi phục: hỏi xác nhận; Huỷ thì không làm gì', (tester) async {
    await pump(tester);
    await showBackup(tester);
    await tester.tap(find.byKey(const Key('backup_restore_button')));
    await tester.pumpAndSettle();

    expect(find.text('Thay thế toàn bộ dữ liệu?'), findsOneWidget);
    expect(find.textContaining('2 hồ sơ và 5 ảnh'), findsOneWidget);
    expect(find.textContaining('không thể hoàn tác'), findsOneWidget);
    expect(backup.inspected, ['/cache/file_picker/backup.zip']);
    expect(backup.restored, isEmpty);

    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(backup.restored, isEmpty);
    expect(swapped, isEmpty);
    expect(backup.discarded, ['/cache/file_picker/backup.zip']);
    expect(find.text('Thay thế toàn bộ dữ liệu?'), findsNothing);
    await showBackup(tester);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('backup_restore_button')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'Khôi phục: xác nhận → khôi phục, báo kết quả rồi đổi sang DB mới',
    (tester) async {
      await pump(tester);
      await showBackup(tester);
      await tester.tap(find.byKey(const Key('backup_restore_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_restore_button')));
      await tester.pumpAndSettle();

      expect(backup.restored, ['/cache/file_picker/backup.zip']);
      expect(find.text('Đã khôi phục'), findsOneWidget);
      expect(find.text('Đã khôi phục 2 hồ sơ và 5 ảnh.'), findsOneWidget);
      expect(
        swapped,
        isEmpty,
        reason: 'chưa đổi DB khi người dùng chưa đóng thông báo',
      );
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(swapped, [newDb]);
    },
  );

  testWidgets(
    'Khôi phục thất bại giữa chừng: báo dữ liệu cũ còn nguyên, vẫn nhận DB đã mở lại',
    (tester) async {
      await pump(tester);
      backup.restoreSucceeds = false;
      await showBackup(tester);
      await tester.tap(find.byKey(const Key('backup_restore_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_restore_button')));
      await tester.pumpAndSettle();
      expect(find.text('Chưa khôi phục được'), findsOneWidget);
      expect(
        find.textContaining('Dữ liệu cũ đã được giữ nguyên'),
        findsOneWidget,
      );
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(swapped, [newDb]);
    },
  );

  testWidgets(
    'File sao lưu sai → báo lỗi, không hiện xác nhận, không khôi phục',
    (tester) async {
      await pump(tester);
      backup.inspectError = const BackupException(
        'Bản sao lưu này được tạo bởi phiên bản mới hơn của ứng dụng. Hãy cập nhật ứng dụng rồi thử lại.',
      );
      await showBackup(tester);
      await tester.tap(find.byKey(const Key('backup_restore_button')));
      await tester.pumpAndSettle();
      expect(find.text('Thay thế toàn bộ dữ liệu?'), findsNothing);
      await showBackup(tester);
      expect(find.textContaining('phiên bản mới hơn'), findsOneWidget);
      expect(backup.restored, isEmpty);
      expect(swapped, isEmpty);
      expect(backup.discarded, isNotEmpty);
    },
  );

  testWidgets(
    'Khôi phục ném lỗi bất ngờ → thông báo thân thiện, dữ liệu giữ nguyên',
    (tester) async {
      await pump(tester);
      backup.restoreError = const BackupException(
        'Khôi phục thất bại và không mở lại được dữ liệu. Hãy đóng và mở lại ứng dụng.',
      );
      await showBackup(tester);
      await tester.tap(find.byKey(const Key('backup_restore_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_restore_button')));
      await tester.pumpAndSettle();
      await showBackup(tester);
      expect(find.textContaining('đóng và mở lại ứng dụng'), findsOneWidget);
      expect(swapped, isEmpty);
    },
  );

  testWidgets('Người dùng huỷ chọn file → không làm gì', (tester) async {
    await pump(tester);
    picker.path = null;
    await showBackup(tester);
    await tester.tap(find.byKey(const Key('backup_restore_button')));
    await tester.pumpAndSettle();
    expect(picker.picks, 1);
    expect(backup.inspected, isEmpty);
    expect(find.text('Thay thế toàn bộ dữ liệu?'), findsNothing);
  });

  testWidgets('Trình chọn tệp lỗi → thông báo thân thiện', (tester) async {
    await pump(tester);
    picker.error = Exception('plugin lỗi');
    await showBackup(tester);
    await tester.tap(find.byKey(const Key('backup_restore_button')));
    await tester.pumpAndSettle();
    await showBackup(tester);
    expect(
      find.text('Không mở được trình chọn tệp. Hãy thử lại.'),
      findsOneWidget,
    );
    expect(find.textContaining('plugin lỗi'), findsNothing);
  });

  test('route báo cáo có tham số lượt kiểm tra', () {
    expect(AppRoutes.report('a'), '/item/a/report');
    expect(AppRoutes.report('a', checkId: 'x y'), '/item/a/report?check=x+y');
  });
}
