import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/packs/pack_importer.dart';
import '../../data/packs/pack_source.dart';

/// Trạng thái hiển thị của một lần nạp gói (dùng chung Pack Manager và màn Drive).
class InstallUiState {
  const InstallUiState({
    this.busy = false,
    this.label = '',
    this.progress,
    this.canCancel = false,
    this.error,
    this.errorDetails = const [],
    this.message,
  });

  final bool busy;
  final String label;

  /// 0..1 khi biết tỉ lệ (tải), null = không xác định.
  final double? progress;
  final bool canCancel;
  final String? error;
  final List<String> errorDetails;
  final String? message;
}

class InstallController extends Notifier<InstallUiState> {
  CancelToken? _cancel;

  @override
  InstallUiState build() => const InstallUiState();

  void dismiss() {
    if (!state.busy) state = const InstallUiState();
  }

  void cancel() => _cancel?.cancel();

  /// Chọn file `.jpack` trong máy rồi cài.
  Future<void> installFromLocalFile() async {
    if (state.busy) return;
    final source = ref.read(localPackSourceProvider);
    final storage = ref.read(appEnvProvider).storage;
    state = const InstallUiState(busy: true, label: 'Đang chọn tệp…');
    try {
      final picked = await source.list();
      if (picked.isEmpty) {
        state = const InstallUiState();
        return;
      }
      final file = await source.download(picked.single);
      await _install(file, source: 'local', deleteSource: storage.isInCache(file.path));
    } on PackSourceException catch (e) {
      state = InstallUiState(error: e.message);
    } catch (e) {
      state = InstallUiState(error: 'Không nạp được gói: $e');
    }
  }

  /// Tải [pack] từ [source] (Drive) rồi cài; có tiến trình % và huỷ được.
  Future<void> installRemote(RemotePack pack, PackSource source, {String sourceName = 'drive'}) async {
    if (state.busy) return;
    final token = _cancel = CancelToken();
    state = InstallUiState(busy: true, label: 'Đang tải ${pack.name}…', progress: 0, canCancel: true);
    try {
      final file = await source.download(
        pack,
        cancel: token,
        onProgress: (received, total) {
          if (token.isCancelled) return;
          state = InstallUiState(
            busy: true,
            label: 'Đang tải ${pack.name}… ${_mb(received)}${total == null ? '' : ' / ${_mb(total)}'}',
            progress: total == null || total == 0 ? null : (received / total).clamp(0.0, 1.0),
            canCancel: true,
          );
        },
      );
      await _install(file, source: sourceName, driveFileId: pack.id, expectedMd5: pack.md5, deleteSource: true);
    } on OperationCancelled {
      state = const InstallUiState(message: 'Đã huỷ tải gói.');
    } on PackSourceException catch (e) {
      state = InstallUiState(error: e.message);
    } catch (e) {
      state = InstallUiState(error: 'Không tải được gói: $e');
    } finally {
      _cancel = null;
    }
  }

  Future<void> _install(
    File file, {
    required String source,
    String? driveFileId,
    String? expectedMd5,
    required bool deleteSource,
  }) async {
    state = const InstallUiState(busy: true, label: 'Đang kiểm tra tệp…');
    try {
      final res = await ref.read(appEnvProvider).importer.install(
            file,
            source: source,
            driveFileId: driveFileId,
            expectedMd5: expectedMd5,
            deleteSourceFile: deleteSource,
            onProgress: (p) => state = InstallUiState(busy: true, label: p.label),
          );
      state = InstallUiState(
        message: res.isUpdate
            ? 'Đã cập nhật "${res.name}" ${res.previousVersion} → ${res.version}. Tiến độ học được giữ nguyên.'
            : 'Đã cài "${res.name}" ${res.version}.',
      );
    } on PackImportException catch (e) {
      state = InstallUiState(error: e.message, errorDetails: e.details);
    }
  }

  static String _mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

final installControllerProvider = NotifierProvider<InstallController, InstallUiState>(InstallController.new);
