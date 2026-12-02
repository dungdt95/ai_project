import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/app/app_env.dart';
import 'package:jpstudy/app/m5_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/features/backup/backup_controller.dart';
import 'package:jpstudy/features/backup/backup_file_io.dart';
import 'package:path/path.dart' as p;

import '../learn/learn_test_support.dart';
import '../support/pack_fixtures.dart';

/// Thay hộp thoại hệ thống: "lưu" = sao chép vào [saved], "chọn" = trả [saved].
class FakeBackupIo implements BackupFileIo {
  FakeBackupIo(this.saved);

  final File saved;

  @override
  Future<bool> save(File file, String fileName) async {
    file.copySync(saved.path);
    return true;
  }

  @override
  Future<File?> pick() async => saved;
}

void main() {
  late TestEnv env;
  late AppEnv appEnv;

  ProgressDatabase openFile(File f) => ProgressDatabase(NativeDatabase(f));

  setUp(() {
    env = TestEnv.create();
    final file = File(p.join(env.tmp.path, 'databases', 'progress.db'))..createSync(recursive: true);
    appEnv = AppEnv(
      clock: env.clock,
      content: env.content,
      progress: openFile(file),
      storage: env.storage,
      initialSettings: const AppSettingsData(),
      progressFile: file,
      openProgress: openFile,
    );
  });

  tearDown(() async {
    await appEnv.progress.close();
    await env.dispose();
  });

  test(
    'export → xoá → restore qua BackupController: provider thấy DB mới, cài đặt nạp lại, last_backup_at ghi',
    () async {
      final saved = File(p.join(env.tmp.path, 'out.jpbackup'));
      final container = ProviderContainer(
        overrides: [
          appEnvProvider.overrideWithValue(appEnv),
          backupFileIoProvider.overrideWithValue(FakeBackupIo(saved)),
        ],
      );
      addTearDown(container.dispose);

      final oldDb = container.read(progressDbProvider);
      final uid = await container
          .read(notesRepositoryProvider)
          .add(itemType: 'vocab', title: '会社', meaningVi: 'công ty', addToReview: true);
      await container.read(settingsProvider.notifier).setDailyNewCards(33);

      final ctl = container.read(backupControllerProvider.notifier);
      await ctl.exportLocal();
      expect(container.read(backupControllerProvider).error, isNull);
      expect(saved.existsSync(), isTrue);
      expect(await oldDb.getSetting('last_backup_at'), env.clock.nowMs().toString());

      // Làm mất dữ liệu: xoá ghi chú + thẻ, đổi cài đặt.
      await container.read(notesRepositoryProvider).delete(uid, deleteCard: true);
      await container.read(settingsProvider.notifier).setDailyNewCards(5);

      final preview = await ctl.previewLocal();
      expect(preview, isNotNull);
      expect((preview!.meta.cardCount, preview.meta.noteCount), (1, 1));
      expect(await ctl.applyRestore(preview), isTrue);

      final newDb = container.read(progressDbProvider);
      expect(identical(newDb, oldDb), isFalse, reason: 'DB đã được mở lại');
      expect(identical(newDb, appEnv.progress), isTrue);
      expect((await container.read(notesRepositoryProvider).get(uid))?.meaningVi, 'công ty');
      expect(await container.read(notesRepositoryProvider).isInReview(uid), isTrue);
      expect(container.read(settingsProvider).dailyNewCards, 33, reason: 'cài đặt được nạp lại từ bản sao lưu');
      expect(container.read(backupControllerProvider).info, contains('Đã khôi phục'));
    },
  );

  test('file sao lưu hỏng: controller báo lỗi tiếng Việt, DB hiện tại không đổi', () async {
    final bad = File(p.join(env.tmp.path, 'bad.jpbackup'))..writeAsStringSync('rác');
    final container = ProviderContainer(
      overrides: [appEnvProvider.overrideWithValue(appEnv), backupFileIoProvider.overrideWithValue(FakeBackupIo(bad))],
    );
    addTearDown(container.dispose);
    final uid = await container.read(notesRepositoryProvider).add(itemType: 'vocab', title: 'a');

    final preview = await container.read(backupControllerProvider.notifier).previewLocal();
    expect(preview, isNull);
    expect(container.read(backupControllerProvider).error, contains('không phải bản sao lưu'));
    expect(await container.read(notesRepositoryProvider).get(uid), isNotNull);
  });

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('Home: banner nhắc sao lưu khi chưa từng/quá 7 ngày, tắt được; nút Ghi nhanh', (tester) async {
    await tester.pumpWidget(providerScope(appEnv, FakeAudioService(), const JpStudyApp()));
    await settle(tester);
    expect(find.byKey(const ValueKey('backup_banner')), findsNothing, reason: 'app trống không cần nhắc');
    expect(find.byKey(const ValueKey('home_quick_add')), findsOneWidget);

    await tester.runAsync(
      () => appEnv.progress.addSrsCardIfAbsent(
        SrsCardsCompanion.insert(itemUid: 'n5s_v_0001', itemType: 'vocab', dueAt: 0, createdAt: 0),
      ),
    );
    await pumpUntil(tester, find.byKey(const ValueKey('backup_banner')));

    await tester.tap(find.byKey(const ValueKey('backup_banner_dismiss')));
    await settle(tester);
    expect(find.byKey(const ValueKey('backup_banner')), findsNothing);
    await finish(tester);
  });

  testWidgets('Home: sao lưu gần đây (≤ 7 ngày) thì không hiện banner', (tester) async {
    await tester.runAsync(() async {
      await appEnv.progress.addSrsCardIfAbsent(
        SrsCardsCompanion.insert(itemUid: 'n5s_v_0001', itemType: 'vocab', dueAt: 0, createdAt: 0),
      );
      final recent = env.clock.now().subtract(const Duration(days: 2)).millisecondsSinceEpoch;
      await appEnv.progress.setSetting('last_backup_at', '$recent');
    });
    await tester.pumpWidget(providerScope(appEnv, FakeAudioService(), const JpStudyApp()));
    await settle(tester);
    await settle(tester);
    expect(find.byKey(const ValueKey('backup_banner')), findsNothing);
    await finish(tester);
  });
}
