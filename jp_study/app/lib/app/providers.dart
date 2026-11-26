import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/content_db/content_database.dart';
import '../data/drive/drive_api.dart';
import '../data/drive/drive_auth.dart';
import '../data/drive/drive_pack_source.dart';
import '../data/packs/local_file_pack_source.dart';
import '../data/packs/pack_source.dart';
import '../data/settings/settings_repository.dart';
import 'app_env.dart';

/// Phụ thuộc cấp app; `main()` và test override bằng `overrideWithValue`.
final appEnvProvider = Provider<AppEnv>((ref) => throw UnimplementedError('appEnvProvider chưa được override'));

final installedPacksProvider = StreamProvider<List<PackRow>>(
  (ref) => ref.watch(appEnvProvider).packRepository.watchInstalled(),
);

// ------------------------------------------------------------------ Cài đặt
class SettingsController extends Notifier<AppSettingsData> {
  @override
  AppSettingsData build() => ref.read(appEnvProvider).initialSettings;

  SettingsRepository get _repo => ref.read(appEnvProvider).settingsRepository;

  Future<void> setShowFurigana(bool v) async {
    state = state.copyWith(showFurigana: v);
    await _repo.setShowFurigana(v);
  }

  Future<void> setThemeMode(ThemeMode m) async {
    state = state.copyWith(themeMode: m);
    await _repo.setThemeMode(m);
  }

  Future<void> setDriveFolderId(String id) async {
    state = state.copyWith(driveFolderId: id);
    await _repo.setDriveFolderId(id);
  }

  Future<void> setGoogleServerClientId(String id) async {
    state = state.copyWith(googleServerClientId: id);
    await _repo.setGoogleServerClientId(id);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettingsData>(SettingsController.new);

// ------------------------------------------------------------------ Nguồn gói
final localPackSourceProvider = Provider<PackSource>((ref) => LocalFilePackSource());

final httpClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

final driveAuthProvider = Provider<DriveAuth>((ref) => GoogleDriveAuth(
      serverClientId: () {
        final fromApp = ref.read(settingsProvider).googleServerClientId.trim();
        return fromApp.isEmpty ? defaultServerClientId : fromApp;
      },
    ));

final driveApiProvider = Provider<DriveApi>((ref) => DriveApi(
      client: ref.watch(httpClientProvider),
      tokenProvider: () => ref.read(driveAuthProvider).accessToken(),
    ));

final drivePackSourceProvider = Provider<PackSource>((ref) => DrivePackSource(
      api: ref.watch(driveApiProvider),
      folderId: () => ref.read(settingsProvider).driveFolderId,
      cacheDir: ref.watch(appEnvProvider).storage.cacheDir,
    ));
