import 'dart:async';
import 'dart:io';

import 'package:appraisal_app/core/database/app_database.dart';
import 'package:appraisal_app/core/router/app_router.dart';
import 'package:appraisal_app/data/backup_service.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/settings/settings_screen.dart';
import 'package:appraisal_app/root_app.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/m4_fakes.dart';

/// Dịch vụ sao lưu giả có thể giữ lại để kiểm tra trạng thái "đang chạy".
class SlowBackupService extends FakeBackupService {
  SlowBackupService({required super.database});

  int createCalls = 0;
  int restoreCalls = 0;
  Completer<void>? createGate;
  Completer<void>? restoreGate;

  @override
  Future<BackupResult> createBackup({
    void Function(BackupProgress progress)? onProgress,
  }) async {
    createCalls++;
    final g = createGate;
    if (g != null) {
      onProgress?.call(const BackupProgress('Đang nén dữ liệu…', 0.4));
      await g.future;
    }
    return super.createBackup(onProgress: onProgress);
  }

  @override
  Future<RestoreOutcome> restore(
    String zipPath, {
    void Function(BackupProgress progress)? onProgress,
  }) async {
    restoreCalls++;
    final g = restoreGate;
    if (g != null) {
      onProgress?.call(const BackupProgress('Đang giải nén…', 0.5));
      await g.future;
    }
    return super.restore(zipPath, onProgress: onProgress);
  }
}

void main() {
  late FakeDatabase newDb;
  late SlowBackupService backup;
  late FakeBackupFilePicker picker;
  late FakeShareService share;
  late List<Database> swapped;

  Future<void> pump(WidgetTester tester, {double textScale = 1.0}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    newDb = FakeDatabase();
    backup = SlowBackupService(database: newDb);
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
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(body: SettingsScreen()),
        ),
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
    await tester.pump();
  }

  bool createEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const Key('backup_create_button')))
          .onPressed !=
      null;
  bool restoreEnabled(WidgetTester tester) =>
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('backup_restore_button')),
          )
          .onPressed !=
      null;

  group('Mục Sao lưu khi đang chạy', () {
    testWidgets(
      'đang tạo: cả hai nút bị khoá, có tiến trình; bấm lại không tạo thêm',
      (tester) async {
        await pump(tester);
        backup.createGate = Completer<void>();
        await showBackup(tester);
        await tester.tap(find.byKey(const Key('backup_create_button')));
        await tester.pump();
        await tester.pump();

        expect(createEnabled(tester), isFalse);
        expect(restoreEnabled(tester), isFalse);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.text('Đang nén dữ liệu…'), findsOneWidget);

        // Bấm đúp / bấm nút khác khi đang chạy: không có gì xảy ra.
        await tester.tap(
          find.byKey(const Key('backup_create_button')),
          warnIfMissed: false,
        );
        await tester.tap(
          find.byKey(const Key('backup_restore_button')),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(backup.createCalls, 1);
        expect(picker.picks, 0);

        backup.createGate!.complete();
        await tester.pumpAndSettle();
        await showBackup(tester);
        expect(backup.creates, 1);
        expect(share.calls, hasLength(1));
        expect(createEnabled(tester), isTrue);
        expect(restoreEnabled(tester), isTrue);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      },
    );

    testWidgets(
      'đang khôi phục: nút bị khoá tới khi xong; DB chỉ đổi sau khi đóng thông báo',
      (tester) async {
        await pump(tester);
        backup.restoreGate = Completer<void>();
        await showBackup(tester);
        await tester.tap(find.byKey(const Key('backup_restore_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_restore_button')));
        await tester.pump();
        await tester.pump();

        expect(createEnabled(tester), isFalse);
        expect(restoreEnabled(tester), isFalse);
        expect(find.text('Đang giải nén…'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('backup_restore_button')),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(picker.picks, 1);
        expect(backup.restoreCalls, 1);

        backup.restoreGate!.complete();
        await tester.pumpAndSettle();
        expect(find.text('Đã khôi phục'), findsOneWidget);
        expect(swapped, isEmpty);
        await tester.tap(find.text('Đóng'));
        await tester.pumpAndSettle();
        expect(swapped, [newDb]);
        expect(backup.restoreCalls, 1);
      },
    );
  });

  group('Lỗi hiện tiếng Việt, không lộ lỗi kỹ thuật', () {
    testWidgets('tạo sao lưu ném lỗi bất ngờ (không phải BackupException)', (
      tester,
    ) async {
      await pump(tester);
      backup.createError = StateError('chi-tiet-ky-thuat-xyz');
      await showBackup(tester);
      await tester.tap(find.byKey(const Key('backup_create_button')));
      await tester.pumpAndSettle();
      await showBackup(tester);
      expect(find.byKey(const Key('backup_status')), findsOneWidget);
      expect(find.textContaining('chi-tiet-ky-thuat-xyz'), findsNothing);
      expect(find.textContaining('StateError'), findsNothing);
      expect(createEnabled(tester), isTrue);
      expect(share.calls, isEmpty);
    });

    testWidgets(
      'kiểm tra file ném lỗi bất ngờ → thông báo thân thiện, dữ liệu giữ nguyên',
      (tester) async {
        await pump(tester);
        backup.inspectError = const FileSystemException(
          'chi-tiet-ky-thuat-xyz',
        );
        await showBackup(tester);
        await tester.tap(find.byKey(const Key('backup_restore_button')));
        await tester.pumpAndSettle();
        await showBackup(tester);
        expect(
          find.text(
            'Không khôi phục được dữ liệu. Dữ liệu hiện tại vẫn được giữ nguyên.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('chi-tiet-ky-thuat-xyz'), findsNothing);
        expect(backup.restored, isEmpty);
        expect(swapped, isEmpty);
        expect(restoreEnabled(tester), isTrue);
      },
    );

    testWidgets(
      'khôi phục ném lỗi bất ngờ sau xác nhận → thông báo thân thiện, mở khoá nút',
      (tester) async {
        await pump(tester);
        backup.restoreError = StateError('chi-tiet-ky-thuat-xyz');
        await showBackup(tester);
        await tester.tap(find.byKey(const Key('backup_restore_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_restore_button')));
        await tester.pumpAndSettle();
        await showBackup(tester);
        expect(
          find.text(
            'Không khôi phục được dữ liệu. Dữ liệu hiện tại vẫn được giữ nguyên.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('chi-tiet-ky-thuat-xyz'), findsNothing);
        expect(createEnabled(tester), isTrue);
        expect(restoreEnabled(tester), isTrue);
        expect(swapped, isEmpty);
      },
    );
  });

  group('Bố cục 360×640, chữ 130%', () {
    testWidgets('trạng thái, tiến trình, lỗi dài và hộp thoại không tràn', (
      tester,
    ) async {
      await pump(tester, textScale: 1.3);
      final longError =
          'Bản sao lưu này được tạo bởi phiên bản mới hơn của ứng dụng. '
              'Hãy cập nhật ứng dụng rồi thử lại. ' *
          3;
      backup.inspectError = BackupException(longError);
      await showBackup(tester);
      await tester.tap(find.byKey(const Key('backup_restore_button')));
      await tester.pumpAndSettle();
      await showBackup(tester);
      expect(find.byKey(const Key('backup_status')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Hộp thoại xác nhận với chữ lớn.
      backup.inspectError = null;
      await tester.tap(find.byKey(const Key('backup_restore_button')));
      await tester.pumpAndSettle();
      expect(find.text('Thay thế toàn bộ dữ liệu?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();

      // Đang chạy với tiến trình.
      backup.createGate = Completer<void>();
      await tester.tap(find.byKey(const Key('backup_create_button')));
      await tester.pump();
      await tester.pump();
      await showBackup(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
      backup.createGate!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group(
    'Sau khôi phục, màn Hồ sơ hiển thị dữ liệu mới (RootApp + SQLite thật)',
    () {
      late Directory support;
      late Database oldDb;
      late Database freshDb;

      setUp(() async {
        support = await Directory.systemTemp.createTemp('rootapp_support_');
      });
      tearDown(() async {
        for (final d in [oldDb, freshDb]) {
          try {
            await d.close();
          } on Object {
            // đã đóng
          }
        }
        await support.delete(recursive: true);
      });

      Future<Database> dbWith(String title) async {
        sqfliteFfiInit();
        final db = await AppDatabase.open(
          factory: databaseFactoryFfi,
          path: p.join(support.path, '${title.hashCode}.db'),
        );
        final repo = ItemRepository(
          db: db,
          photos: PhotoStore(() async => support),
          clock: FakeClock(DateTime(2026, 12, 5, 9)),
        );
        final d = await repo.createDraft('plant');
        await repo.updateInfo(
          d.item.id,
          title: title,
          notes: '',
          tags: const [],
        );
        await repo.saveAnalysis(
          checkId: d.check.id,
          identifyJson: {
            'isAnalyzable': true,
            'categoryId': 'plant',
            'name': title,
            'identifyConfidence': 90,
            'possiblyDangerous': false,
            'keyFeatures': <String>[],
          },
          resultJson: {
            'summary': 'x',
            'confidence': 50,
            'photoIds': <String>[],
          },
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
          identifiedName: title,
          statusLabel: 'Khoẻ',
        );
        return db;
      }

      Future<void> until(WidgetTester tester, Finder f) async {
        for (var i = 0; i < 80 && f.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      testWidgets(
        'swap DB từ màn Cài đặt: về màn Hồ sơ, chỉ thấy dữ liệu mới',
        (tester) async {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          SharedPreferences.setMockInitialValues({
            'onboarding_accepted_v1': true,
          });
          final prefs = await SharedPreferences.getInstance();
          oldDb = (await tester.runAsync(() => dbWith('Hồ sơ cũ')))!;
          freshDb = (await tester.runAsync(() => dbWith('Hồ sơ mới')))!;

          await tester.pumpWidget(RootApp(database: oldDb, prefs: prefs));
          await until(tester, find.text('Hồ sơ cũ'));
          expect(find.text('Hồ sơ cũ'), findsOneWidget);

          ProviderContainer container() => ProviderScope.containerOf(
            tester.element(find.byType(MaterialApp)),
          );
          container().read(routerProvider).go(AppRoutes.settings);
          await tester.pumpAndSettle();
          expect(find.byType(SettingsScreen), findsOneWidget);

          container().read(databaseSwapperProvider)(freshDb);
          await tester.pump();
          await until(tester, find.text('Hồ sơ mới'));
          expect(find.text('Hồ sơ mới'), findsOneWidget);
          expect(find.text('Hồ sơ cũ'), findsNothing);
          expect(find.byType(SettingsScreen), findsNothing);
          expect(container().read(databaseProvider), same(freshDb));
          expect(tester.takeException(), isNull);
        },
      );
    },
  );
}
