import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/drive/drive_api.dart';
import '../../data/drive/drive_auth.dart';
import '../../data/packs/pack_source.dart';

class DriveUiState {
  const DriveUiState({this.email, this.loading = false, this.remotes, this.error, this.info});

  /// `null` = chưa đăng nhập.
  final String? email;
  final bool loading;

  /// `null` = chưa tải danh sách lần nào.
  final List<RemotePack>? remotes;
  final String? error;
  final String? info;

  bool get signedIn => email != null;

  DriveUiState copyWith({
    Object? email = _keep,
    bool? loading,
    Object? remotes = _keep,
    Object? error = _keep,
    Object? info = _keep,
  }) =>
      DriveUiState(
        email: identical(email, _keep) ? this.email : email as String?,
        loading: loading ?? this.loading,
        remotes: identical(remotes, _keep) ? this.remotes : remotes as List<RemotePack>?,
        error: identical(error, _keep) ? this.error : error as String?,
        info: identical(info, _keep) ? this.info : info as String?,
      );
}

const _keep = Object();

class DriveController extends Notifier<DriveUiState> {
  @override
  DriveUiState build() => DriveUiState(email: ref.read(driveAuthProvider).current?.email);

  DriveAuth get _auth => ref.read(driveAuthProvider);

  /// Khôi phục phiên (không UI); nếu đã có Folder ID thì nạp danh sách.
  Future<void> init() async {
    if (state.signedIn) return;
    final acc = await _auth.trySilent();
    if (acc == null) return;
    state = state.copyWith(email: acc.email);
    if (ref.read(settingsProvider).driveFolderId.isNotEmpty) await refresh();
  }

  Future<void> signIn() async {
    state = state.copyWith(loading: true, error: null, info: null);
    try {
      final acc = await _auth.signIn();
      state = state.copyWith(loading: false, email: acc?.email ?? state.email);
      if (acc != null && ref.read(settingsProvider).driveFolderId.isNotEmpty) await refresh();
    } on DriveAuthException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    state = const DriveUiState();
  }

  /// Lưu Folder ID (chấp nhận link thư mục). Trả `true` nếu hợp lệ.
  Future<bool> saveFolderId(String input) async {
    final id = parseDriveFolderId(input);
    if (id == null) {
      state = state.copyWith(error: 'Folder ID không hợp lệ. Hãy dán Folder ID hoặc link thư mục Drive.', info: null);
      return false;
    }
    await ref.read(settingsProvider.notifier).setDriveFolderId(id);
    state = state.copyWith(error: null, info: 'Đã lưu Folder ID.', remotes: null);
    return true;
  }

  Future<void> refresh() async {
    if (!state.signedIn) {
      state = state.copyWith(error: 'Hãy đăng nhập Google trước.');
      return;
    }
    state = state.copyWith(loading: true, error: null, info: null);
    try {
      final list = await ref.read(drivePackSourceProvider).list();
      state = state.copyWith(loading: false, remotes: list);
    } on PackSourceException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } on DriveAuthException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
    } catch (e) {
      state = state.copyWith(loading: false, error: 'Không lấy được danh sách gói: $e');
    }
  }
}

final driveControllerProvider = NotifierProvider<DriveController, DriveUiState>(DriveController.new);
