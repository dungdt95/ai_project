import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../core/ai/ai_settings.dart';
import '../core/ai/gemini_client.dart';
import '../core/ai/secure_key_store.dart';
import '../core/database/app_database.dart';
import '../core/image/image_picker_service.dart';
import '../core/image/image_processor.dart';
import '../core/platform/backup_file_picker.dart';
import '../core/platform/link_opener.dart';
import '../core/utils/money_format.dart';
import '../core/utils/clock.dart';
import '../models/category.dart';
import 'ai_access.dart';
import 'analysis_service.dart';
import 'backup_service.dart';
import 'category_repository.dart';
import 'chat_repository.dart';
import 'chat_service.dart';
import 'currency_repository.dart';
import 'item_repository.dart';
import 'onboarding_repository.dart';
import 'photo_store.dart';
import 'price_service.dart';
import 'report_service.dart';
import 'share_service.dart';

/// Tắt tự thử lại của Riverpod 3 để màn hình hiện lỗi ngay kèm nút "Thử lại".
Duration? noAutoRetry(int retryCount, Object error) => null;

/// Được ghi đè trong `main()` sau khi mở DB.
final databaseProvider = Provider<Database>(
  (ref) => throw UnimplementedError('databaseProvider chưa được ghi đè.'),
);

/// Được ghi đè trong `main()` sau khi tải SharedPreferences.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw UnimplementedError('sharedPreferencesProvider chưa được ghi đè.'),
);

final clockProvider = Provider<Clock>((ref) => const SystemClock());

final photoStoreProvider = Provider<PhotoStore>(
  (ref) => PhotoStore(getApplicationSupportDirectory),
);

final itemRepositoryProvider = Provider<ItemRepository>(
  (ref) => ItemRepository(
    db: ref.watch(databaseProvider),
    photos: ref.watch(photoStoreProvider),
    clock: ref.watch(clockProvider),
  ),
);

final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => CategoryRepository(
    () => rootBundle.loadString('assets/categories/categories.json'),
  ),
);

final categoryCatalogProvider = FutureProvider<CategoryCatalog>(
  (ref) => ref.watch(categoryRepositoryProvider).load(),
  retry: noAutoRetry,
);

final imagePickerServiceProvider = Provider<ImagePickerService>((ref) {
  SharedPreferences? prefs;
  try {
    prefs = ref.read(sharedPreferencesProvider);
  } on Object {
    prefs = null; // chưa có kho cài đặt (ví dụ trong test): bỏ qua việc ghi nhớ lượt chụp
  }
  return PluginImagePickerService(null, prefs);
});

final imageProcessorProvider = Provider<ImageProcessor>(
  (ref) => const ImageProcessor(),
);

final onboardingRepositoryProvider = Provider<OnboardingRepository>(
  (ref) => OnboardingRepository(ref.watch(sharedPreferencesProvider)),
);

/// Đã bấm "Tôi hiểu" chưa; router đọc để chuyển sang /onboarding.
class OnboardingAcceptedNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(onboardingRepositoryProvider).isAccepted;

  Future<void> accept() async {
    await ref.read(onboardingRepositoryProvider).accept();
    state = true;
  }
}

final onboardingAcceptedProvider =
    NotifierProvider<OnboardingAcceptedNotifier, bool>(
      OnboardingAcceptedNotifier.new,
    );

/// File ảnh đã lưu của một ảnh (itemId, fileName) — record có value-equality.
final photoFileProvider = FutureProvider.family<File, (String, String)>(
  (ref, key) => ref.watch(photoStoreProvider).fileFor(key.$1, key.$2),
  retry: noAutoRetry,
);

final secureKeyStoreProvider = Provider<SecureKeyStore>(
  (ref) => FlutterSecureKeyStore(),
);

final geminiClientProvider = Provider<GeminiClient>(
  (ref) => GeminiClient(GeminiClient.createDio()),
);

/// Cài đặt model AI (không nhạy cảm, lưu SharedPreferences). Đọc lỗi → mặc định.
class AiSettingsNotifier extends Notifier<AiSettings> {
  @override
  AiSettings build() {
    try {
      return AiSettingsStore(ref.read(sharedPreferencesProvider)).load();
    } on Object {
      return const AiSettings();
    }
  }

  Future<void> setModel(String model) async {
    final next = state.copyWith(model: model);
    await AiSettingsStore(ref.read(sharedPreferencesProvider)).save(next);
    state = next;
  }
}

final aiSettingsProvider = NotifierProvider<AiSettingsNotifier, AiSettings>(
  AiSettingsNotifier.new,
);

final aiAccessProvider = Provider<AiAccess>(
  (ref) => AiAccess(
    keys: ref.watch(secureKeyStoreProvider),
    onboarding: ref.watch(onboardingRepositoryProvider),
  ),
);

final currencyRepositoryProvider = Provider<CurrencyRepository>(
  (ref) => CurrencyRepository(ref.watch(sharedPreferencesProvider)),
);

/// Tiền tệ đang chọn ("VND"/"USD"); đọc lỗi → VND.
class CurrencyNotifier extends Notifier<String> {
  @override
  String build() {
    try {
      return ref.read(currencyRepositoryProvider).load();
    } on Object {
      return defaultCurrency;
    }
  }

  Future<void> set(String currency) async {
    final next = normalizeCurrency(currency);
    await ref.read(currencyRepositoryProvider).save(next);
    state = next;
  }
}

final currencyProvider = NotifierProvider<CurrencyNotifier, String>(
  CurrencyNotifier.new,
);

final linkOpenerProvider = Provider<LinkOpener>(
  (ref) => const UrlLauncherOpener(),
);

final priceServiceProvider = Provider<PriceService>(
  (ref) => PriceService(
    items: ref.watch(itemRepositoryProvider),
    categories: ref.watch(categoryRepositoryProvider),
    client: ref.watch(geminiClientProvider),
    access: ref.watch(aiAccessProvider),
    settings: () => ref.read(aiSettingsProvider),
    currency: () => ref.read(currencyProvider),
  ),
);

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

final chatServiceProvider = Provider<ChatService>(
  (ref) => ChatService(
    items: ref.watch(itemRepositoryProvider),
    chats: ref.watch(chatRepositoryProvider),
    photos: ref.watch(photoStoreProvider),
    categories: ref.watch(categoryRepositoryProvider),
    client: ref.watch(geminiClientProvider),
    access: ref.watch(aiAccessProvider),
    processor: ref.watch(imageProcessorProvider),
    settings: () => ref.read(aiSettingsProvider),
  ),
);

final analysisServiceProvider = Provider<AnalysisService>(
  (ref) => AnalysisService(
    items: ref.watch(itemRepositoryProvider),
    photos: ref.watch(photoStoreProvider),
    categories: ref.watch(categoryRepositoryProvider),
    client: ref.watch(geminiClientProvider),
    keys: ref.watch(secureKeyStoreProvider),
    onboarding: ref.watch(onboardingRepositoryProvider),
    processor: ref.watch(imageProcessorProvider),
    settings: () => ref.read(aiSettingsProvider),
    prices: ref.watch(priceServiceProvider),
  ),
);

final shareServiceProvider = Provider<ShareService>(
  (ref) => const SharePlusShareService(),
);

final backupFilePickerProvider = Provider<BackupFilePicker>(
  (ref) => const PluginBackupFilePicker(),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    database: () => ref.read(databaseProvider),
    supportDir: getApplicationSupportDirectory,
    tempDir: getTemporaryDirectory,
    openDatabase: AppDatabase.open,
    clock: ref.watch(clockProvider),
  ),
);

/// Thay kết nối DB của cả app sau khi khôi phục (được ghi đè ở gốc trong `main.dart`
/// để dựng lại toàn bộ ProviderScope với DB mới).
final databaseSwapperProvider = Provider<void Function(Database)>(
  (ref) =>
      throw UnimplementedError('databaseSwapperProvider chưa được ghi đè.'),
);

final reportServiceProvider = Provider<ReportService>(
  (ref) => ReportService(
    items: ref.watch(itemRepositoryProvider),
    photos: ref.watch(photoStoreProvider),
    categories: ref.watch(categoryRepositoryProvider),
    clock: ref.watch(clockProvider),
    loadAsset: rootBundle.load,
    tempDir: getTemporaryDirectory,
  ),
);
