import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/media.dart';
import '../data/content_repository.dart';
import '../data/drive_sync_service.dart';
import '../data/languages.dart';
import '../data/pack_installer.dart';
import '../data/models.dart';
import '../data/review_planner.dart';
import '../data/storage.dart';

/// Được ghi đè trong main() sau khi mở Hive.
final storageProvider = Provider<Storage>((ref) => throw UnimplementedError('storageProvider chưa được override'));

/// Thư mục chứa các gói đã cài (`<appSupport>/packs`). Được ghi đè trong main().
final packsDirProvider = Provider<Directory>((ref) => throw UnimplementedError('packsDirProvider chưa được override'));

/// Danh sách nguồn nội dung: built-in trước, gói đã cài sau (gói ghi đè chủ đề built-in cùng id).
final contentSourcesProvider = Provider<List<ContentSource>>(
  (ref) => [AssetContentSource(), FileContentSource(ref.watch(packsDirProvider))],
);

final packInstallerProvider = Provider<PackInstaller>((ref) => PackInstaller(ref.watch(packsDirProvider)));

final driveSyncServiceProvider = Provider<DriveSyncService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final storage = ref.read(storageProvider);
  return DriveSyncService(
    auth: GoogleDriveAuth(),
    installer: ref.watch(packInstallerProvider),
    client: client,
    folderId: () => ref.read(settingsProvider).driveFolderId,
    readVersions: storage.installedPackVersions,
    writeVersions: storage.putInstalledPackVersions,
  );
});

/// Chỉ đồng bộ ngầm một lần trong mỗi phiên chạy app.
final driveBackgroundSyncDoneProvider = NotifierProvider<_FlagNotifier, bool>(_FlagNotifier.new);

class _FlagNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void mark() => state = true;
}


/// Toàn bộ chủ đề đã cài của MỌI ngôn ngữ (dùng cho Khu phụ huynh: Gói chủ đề, xoá gói, đồng bộ Drive).
/// Sau khi cài/xoá gói: invalidate provider này ([topicsProvider] tự tính lại).
final allTopicsProvider =
    FutureProvider<List<Topic>>((ref) => ContentRegistry(ref.watch(contentSourcesProvider)).load());

/// Chủ đề của ngôn ngữ đang học — dùng cho Bản đồ, bài học, bài hát, Ôn tập, Học cùng con, Báo cáo.
final topicsProvider = FutureProvider<List<Topic>>((ref) async {
  // Theo dõi ngôn ngữ TRƯỚC await để đổi ngôn ngữ luôn làm danh sách tính lại.
  final lang = ref.watch(settingsProvider.select((s) => s.activeLanguage));
  final all = await ref.watch(allTopicsProvider.future);
  return [for (final t in all) if (t.lang == lang) t];
});

// ---------------- Cài đặt ----------------
class AppSettings {
  final bool viHints;
  final int dailyLimitMin;
  final bool musicOn;
  final bool autoSyncDrive;
  final String driveFolderId;
  final String? lastDriveSyncAt;
  final String activeLanguage;
  final List<String> enabledSyncLanguages;
  AppSettings({
    this.viHints = false,
    this.dailyLimitMin = 60,
    this.musicOn = true,
    this.autoSyncDrive = false,
    this.driveFolderId = SettingKeys.defaultDriveFolderId,
    this.lastDriveSyncAt,
    this.activeLanguage = 'en',
    List<String>? enabledSyncLanguages,
  }) : enabledSyncLanguages = enabledSyncLanguages ?? LanguageRegistry.codes;

  AppSettings copyWith({
    bool? viHints,
    int? dailyLimitMin,
    bool? musicOn,
    bool? autoSyncDrive,
    String? driveFolderId,
    String? lastDriveSyncAt,
    String? activeLanguage,
    List<String>? enabledSyncLanguages,
  }) =>
      AppSettings(
        viHints: viHints ?? this.viHints,
        dailyLimitMin: dailyLimitMin ?? this.dailyLimitMin,
        musicOn: musicOn ?? this.musicOn,
        autoSyncDrive: autoSyncDrive ?? this.autoSyncDrive,
        driveFolderId: driveFolderId ?? this.driveFolderId,
        lastDriveSyncAt: lastDriveSyncAt ?? this.lastDriveSyncAt,
        activeLanguage: activeLanguage ?? this.activeLanguage,
        enabledSyncLanguages: enabledSyncLanguages ?? this.enabledSyncLanguages,
      );
}

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final s = ref.read(storageProvider);
    return AppSettings(
      viHints: s.setting(SettingKeys.viHints, false),
      dailyLimitMin: s.setting(SettingKeys.dailyLimitMin, 60),
      musicOn: s.setting(SettingKeys.musicOn, true),
      autoSyncDrive: s.setting(SettingKeys.autoSyncDrive, false),
      driveFolderId: s.setting(SettingKeys.driveFolderId, SettingKeys.defaultDriveFolderId),
      lastDriveSyncAt: s.setting<String?>(SettingKeys.lastDriveSyncAt, null),
      activeLanguage: _readActiveLanguage(s),
      enabledSyncLanguages: _readSyncLanguages(s),
    );
  }

  /// Đọc phòng thủ: giá trị hỏng / không hỗ trợ → 'en'.
  static String _readActiveLanguage(Storage s) {
    try {
      final v = s.setting<Object?>(SettingKeys.activeLanguage, null);
      return v is String && LanguageRegistry.isSupported(v) ? v : kEnglish.code;
    } catch (_) {
      return kEnglish.code;
    }
  }

  /// Đọc phòng thủ: không có / hỏng → mọi ngôn ngữ hỗ trợ; bỏ mã lạ.
  static List<String> _readSyncLanguages(Storage s) {
    try {
      final v = s.setting<Object?>(SettingKeys.enabledSyncLanguages, null);
      if (v is List) {
        return [
          for (final c in LanguageRegistry.codes)
            if (v.contains(c)) c,
        ];
      }
    } catch (_) {}
    return LanguageRegistry.codes;
  }

  Future<void> setActiveLanguage(String code) async {
    final lang = LanguageRegistry.of(code).code;
    state = state.copyWith(activeLanguage: lang);
    await ref.read(storageProvider).putSetting(SettingKeys.activeLanguage, lang);
  }

  Future<void> setEnabledSyncLanguages(List<String> codes) async {
    final clean = [
      for (final c in LanguageRegistry.codes)
        if (codes.contains(c)) c,
    ];
    state = state.copyWith(enabledSyncLanguages: clean);
    await ref.read(storageProvider).putSetting(SettingKeys.enabledSyncLanguages, clean);
  }

  Future<void> setViHints(bool v) async {
    state = state.copyWith(viHints: v);
    await ref.read(storageProvider).putSetting(SettingKeys.viHints, v);
  }

  Future<void> setDailyLimit(int min) async {
    state = state.copyWith(dailyLimitMin: min);
    await ref.read(storageProvider).putSetting(SettingKeys.dailyLimitMin, min);
  }

  Future<void> setMusic(bool v) async {
    state = state.copyWith(musicOn: v);
    await ref.read(storageProvider).putSetting(SettingKeys.musicOn, v);
  }

  Future<void> setAutoSyncDrive(bool v) async {
    state = state.copyWith(autoSyncDrive: v);
    await ref.read(storageProvider).putSetting(SettingKeys.autoSyncDrive, v);
  }

  Future<void> markDriveSynced([DateTime? at]) async {
    final iso = (at ?? DateTime.now()).toIso8601String();
    state = state.copyWith(lastDriveSyncAt: iso);
    await ref.read(storageProvider).putSetting(SettingKeys.lastDriveSyncAt, iso);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

// ---------------- Hồ sơ ----------------
class ProfilesNotifier extends Notifier<List<ChildProfile>> {
  @override
  List<ChildProfile> build() => ref.read(storageProvider).profiles();

  Future<ChildProfile> add(String nickname, String avatarId) async {
    final p = await ref.read(storageProvider).addProfile(nickname, avatarId);
    state = ref.read(storageProvider).profiles();
    return p;
  }

  Future<void> remove(String id) async {
    await ref.read(storageProvider).deleteProfile(id);
    state = ref.read(storageProvider).profiles();
    if (ref.read(activeProfileIdProvider) == id) ref.read(activeProfileIdProvider.notifier).set(null);
  }
}

final profilesProvider = NotifierProvider<ProfilesNotifier, List<ChildProfile>>(ProfilesNotifier.new);

class ActiveProfileIdNotifier extends Notifier<String?> {
  @override
  String? build() {
    final id = ref.read(storageProvider).setting<String?>(SettingKeys.activeProfile, null);
    return ref.read(storageProvider).profiles().any((p) => p.id == id) ? id : null;
  }

  Future<void> set(String? id) async {
    state = id;
    await ref.read(storageProvider).putSetting(SettingKeys.activeProfile, id ?? '');
  }
}

final activeProfileIdProvider = NotifierProvider<ActiveProfileIdNotifier, String?>(ActiveProfileIdNotifier.new);

final activeProfileProvider = Provider<ChildProfile?>((ref) {
  final id = ref.watch(activeProfileIdProvider);
  for (final p in ref.watch(profilesProvider)) {
    if (p.id == id) return p;
  }
  return null;
});

/// Tăng mỗi khi tiến độ thay đổi để UI vẽ lại.
class ProgressVersion extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final progressVersionProvider = NotifierProvider<ProgressVersion, int>(ProgressVersion.new);

/// Kho từ đã học của hồ sơ đang chọn, chia nhóm theo Leitner. Tính lại khi chủ đề, hồ sơ hoặc tiến độ đổi.
final reviewSummaryProvider = Provider<ReviewSummary>((ref) {
  final topics = ref.watch(topicsProvider).value;
  final profile = ref.watch(activeProfileProvider);
  ref.watch(progressVersionProvider);
  if (topics == null || profile == null) return ReviewSummary.empty;
  final storage = ref.read(storageProvider);
  return buildReviewSummary(
    topics: topics,
    isLessonDone: (lessonId) => storage.isLessonDone(profile.id, lessonId),
    wordStat: (wordId) => storage.wordStat(profile.id, wordId),
    now: DateTime.now(),
  );
});

// ---------------- Âm thanh ----------------
final audioProvider = Provider<AudioService>((ref) {
  // Đọc cài đặt tại thời điểm phát → bật/tắt gợi ý tiếng Việt và đổi ngôn ngữ học có hiệu lực ngay.
  final svc = AudioService(
    viHintsEnabled: () => ref.read(settingsProvider).viHints,
    activeLanguageCode: () => ref.read(settingsProvider).activeLanguage,
  );
  ref.onDispose(svc.dispose);
  return svc;
});

// ---------------- Ngôn ngữ học ----------------
/// Cấu hình (câu Momo, TTS, cờ...) của ngôn ngữ bé đang học.
final activeLanguageConfigProvider = Provider<LanguageConfig>(
  (ref) => LanguageRegistry.of(ref.watch(settingsProvider.select((s) => s.activeLanguage))),
);
