import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/m5_providers.dart';
import '../../app/providers.dart';
import '../../data/backup/backup_meta.dart';
import '../../data/backup/backup_service.dart';
import '../../data/backup/drive_backup_api.dart';
import '../../data/drive/drive_auth.dart';
import 'backup_file_io.dart';

final backupFileIoProvider = Provider<BackupFileIo>((ref) => const FilePickerBackupIo());

class BackupUiState {
  const BackupUiState({this.busy = false, this.info, this.error, this.driveBackups});

  final bool busy;
  final String? info, error;

  /// `null` = chưa tải danh sách Drive.
  final List<RemoteBackup>? driveBackups;

  BackupUiState copyWith({bool? busy, Object? info = _keep, Object? error = _keep, Object? driveBackups = _keep}) =>
      BackupUiState(
        busy: busy ?? this.busy,
        info: identical(info, _keep) ? this.info : info as String?,
        error: identical(error, _keep) ? this.error : error as String?,
        driveBackups: identical(driveBackups, _keep) ? this.driveBackups : driveBackups as List<RemoteBackup>?,
      );
}

const _keep = Object();

/// Điều phối các thao tác sao lưu/khôi phục cho màn hình (UI không gọi file/HTTP/DB trực tiếp).
class BackupController extends Notifier<BackupUiState> {
  @override
  BackupUiState build() => const BackupUiState();

  BackupService get _service => ref.read(backupServiceProvider);

  Future<T?> _run<T>(Future<T?> Function() body) async {
    if (state.busy) return null;
    state = state.copyWith(busy: true, info: null, error: null);
    try {
      return await body();
    } on BackupException catch (e) {
      state = state.copyWith(error: e.message);
    } on DriveAuthException catch (e) {
      state = state.copyWith(error: e.message);
    } on Object catch (e) {
      state = state.copyWith(error: 'Lỗi không mong đợi: $e');
    } finally {
      state = state.copyWith(busy: false);
    }
    return null;
  }

  /// Xuất ra file cục bộ (người dùng chọn nơi lưu).
  Future<void> exportLocal() => _run<void>(() async {
    final file = await _service.createBackup();
    try {
      final saved = await ref.read(backupFileIoProvider).save(file, p.basename(file.path));
      if (!saved) return;
      await _service.recordBackupDone();
      state = state.copyWith(info: 'Đã lưu bản sao lưu ${p.basename(file.path)}.');
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  });

  Future<String> _ensureDriveFolder({required bool create}) async {
    final parent = ref.read(settingsProvider).driveFolderId.trim();
    if (parent.isEmpty) {
      throw const BackupException('Chưa có Folder ID. Hãy nhập ở Quản lý gói nội dung → Google Drive trước.');
    }
    final auth = ref.read(driveAuthProvider);
    if (auth.current == null && await auth.trySilent() == null && await auth.signIn() == null) {
      throw const BackupException('Chưa đăng nhập Google.');
    }
    final api = ref.read(driveBackupApiProvider);
    if (create) return api.ensureBackupFolder(parent);
    final found = await api.findBackupFolder(parent);
    if (found == null) throw const BackupException('Chưa có bản sao lưu nào trên Drive (chưa có thư mục _Backups).');
    return found;
  }

  Future<void> uploadToDrive() => _run<void>(() async {
    final folder = await _ensureDriveFolder(create: true);
    final file = await _service.createBackup();
    try {
      final remote = await ref.read(driveBackupApiProvider).upload(file, folder);
      await _service.recordBackupDone();
      final list = await ref.read(driveBackupApiProvider).list(folder);
      state = state.copyWith(info: 'Đã upload ${remote.name} lên thư mục _Backups.', driveBackups: list);
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  });

  Future<void> refreshDriveList() => _run<void>(() async {
    final folder = await _ensureDriveFolder(create: false);
    state = state.copyWith(driveBackups: await ref.read(driveBackupApiProvider).list(folder));
  });

  /// Chọn file cục bộ và kiểm tra; trả bản xem trước để UI hỏi xác nhận (null nếu huỷ/lỗi).
  Future<BackupPreview?> previewLocal() => _run<BackupPreview>(() async {
    final file = await ref.read(backupFileIoProvider).pick();
    return file == null ? null : _service.inspect(file);
  });

  /// Tải bản sao lưu trên Drive về cache rồi kiểm tra.
  Future<BackupPreview?> previewDrive(RemoteBackup backup) => _run<BackupPreview>(() async {
    final dest = File(p.join(ref.read(appEnvProvider).storage.cacheDir.path, 'dl_${backup.id}.jpbackup'));
    try {
      await ref.read(driveBackupApiProvider).download(backup, dest);
      return await _service.inspect(dest);
    } finally {
      if (dest.existsSync()) dest.deleteSync();
    }
  });

  /// Thực hiện khôi phục sau khi người dùng xác nhận. Trả `true` nếu thành công.
  Future<bool> applyRestore(BackupPreview preview) async {
    final ok = await _run<bool>(() async {
      await _service.restore(preview);
      // Làm mới mọi thứ đang giữ tham chiếu DB cũ: provider DB, cài đặt (đọc lại từ DB mới).
      ref.read(progressEpochProvider.notifier).bump();
      ref.invalidate(settingsProvider);
      state = state.copyWith(info: 'Đã khôi phục dữ liệu học từ bản sao lưu.');
      return true;
    });
    if (ok != true) preview.dispose();
    return ok ?? false;
  }
}

final backupControllerProvider = NotifierProvider<BackupController, BackupUiState>(BackupController.new);
