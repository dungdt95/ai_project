import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/app_version.dart';
import '../data/backup/backup_service.dart';
import '../data/backup/drive_backup_api.dart';
import '../data/notes/notes_repository.dart';
import '../data/progress_db/progress_database.dart';
import '../data/settings/settings_repository.dart';
import '../data/stats/stats_calculator.dart';
import '../data/stats/stats_repository.dart';
import 'providers.dart';

// Provider của M5: sao lưu/khôi phục, sổ tay, thống kê.

// ------------------------------------------------------------------ Sao lưu
final backupServiceProvider = Provider<BackupService>((ref) {
  final env = ref.watch(appEnvProvider);
  return BackupService(
    host: env,
    workDir: Directory(p.join(env.storage.cacheDir.path, 'backup')),
    clock: env.clock,
    appVersion: appVersion,
  );
});

final driveBackupApiProvider = Provider<DriveBackupApi>((ref) => DriveBackupApi(ref.watch(driveApiProvider)));

/// Lần sao lưu gần nhất (null = chưa từng).
final lastBackupAtProvider = StreamProvider<DateTime?>((ref) {
  return ref.watch(progressDbProvider).watchSetting(SettingKeys.lastBackupAt).map((v) {
    final ms = int.tryParse(v ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  });
});

/// Người dùng đã tắt banner nhắc sao lưu trong phiên này.
class BackupReminderDismissed extends Notifier<bool> {
  @override
  bool build() => false;

  void dismiss() => state = true;
}

final backupReminderDismissedProvider = NotifierProvider<BackupReminderDismissed, bool>(BackupReminderDismissed.new);

/// Có nên hiện banner nhắc sao lưu ở Home không (quá 7 ngày hoặc chưa từng, và đã có dữ liệu).
final backupReminderProvider = Provider<bool>((ref) {
  if (ref.watch(backupReminderDismissedProvider)) return false;
  final last = ref.watch(lastBackupAtProvider);
  if (last.isLoading) return false;
  final cards = ref.watch(srsCardUidsProvider).asData?.value ?? const {};
  final notes = ref.watch(notesProvider).asData?.value ?? const [];
  return shouldRemindBackup(
    lastBackupAt: last.asData?.value,
    now: ref.watch(appEnvProvider).clock.now(),
    hasData: cards.isNotEmpty || notes.isNotEmpty,
  );
});

// ------------------------------------------------------------------ Sổ tay
final notesRepositoryProvider = Provider<NotesRepository>((ref) {
  final env = ref.watch(appEnvProvider);
  return NotesRepository(progress: ref.watch(progressDbProvider), clock: env.clock);
});

final notesProvider = StreamProvider<List<PersonalNoteRow>>((ref) => ref.watch(notesRepositoryProvider).watchAll());

/// Một ghi chú theo uid (cho thẻ ôn kiểu `note`); tự làm mới khi sổ tay đổi.
final personalNoteProvider = FutureProvider.autoDispose.family<PersonalNoteRow?, String>((ref, uid) {
  ref.watch(notesProvider);
  return ref.watch(notesRepositoryProvider).get(uid);
});

// ------------------------------------------------------------------ Thống kê
final statsRepositoryProvider = Provider<StatsRepository>((ref) {
  final env = ref.watch(appEnvProvider);
  return StatsRepository(progress: ref.watch(progressDbProvider), clock: env.clock);
});

final statsProvider = FutureProvider.autoDispose<StatsSnapshot>((ref) => ref.watch(statsRepositoryProvider).load());
