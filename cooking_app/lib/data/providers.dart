import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/ai/ai_settings.dart';
import '../core/ai/gemini_client.dart';
import '../core/ai/secure_key_store.dart';
import '../core/database/app_database.dart';
import '../core/services/image_service.dart';
import '../core/services/timer_notification_service.dart';
import '../core/services/tts_service.dart';
import '../core/services/voice_command_service.dart';
import '../core/services/wakelock_service.dart';
import '../core/utils/clock.dart';
import '../models/cooking_session.dart';
import '../models/family_profile.dart';
import '../models/recipe.dart';
import 'cooking_flow.dart';
import 'cooking_session_repository.dart';
import 'profile_repository.dart';
import 'recipe_ai_service.dart';
import 'recipe_repository.dart';
import 'timer_repository.dart';

// Các provider gốc được override trong main() (hoặc trong test).
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw UnimplementedError('sharedPreferencesProvider chưa được override'),
);

final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('appDatabaseProvider chưa được override'),
);

final clockProvider = Provider<Clock>((ref) => const SystemClock());

final recipeRepositoryProvider = Provider<RecipeRepository>(
  (ref) => RecipeRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  ),
);

final cookingSessionRepositoryProvider = Provider<CookingSessionRepository>(
  (ref) => CookingSessionRepository(
    ref.watch(sharedPreferencesProvider),
    ref.watch(clockProvider),
  ),
);

/// Tăng mỗi khi dữ liệu món đổi (yêu thích, lưu mới) để các danh sách tự tải lại.
class RecipeRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final recipeRevisionProvider = NotifierProvider<RecipeRevision, int>(
  RecipeRevision.new,
);

final recipeListProvider = FutureProvider.autoDispose
    .family<List<Recipe>, RecipeQuery>((ref, query) {
      ref.watch(recipeRevisionProvider);
      return ref.watch(recipeRepositoryProvider).query(query);
    });

final recipeByIdProvider = FutureProvider.autoDispose.family<Recipe?, String>((
  ref,
  id,
) {
  if (isDraftId(id)) {
    final draft = ref.watch(draftRecipesProvider.select((m) => m[id]));
    return Future.value(draft);
  }
  ref.watch(recipeRevisionProvider);
  return ref.watch(recipeRepositoryProvider).getById(id);
});

/// Phiên nấu còn hiệu lực (< 12 giờ) cùng món tương ứng; null nếu không có.
class ResumeCooking {
  const ResumeCooking(this.session, this.recipe);
  final CookingSession session;
  final Recipe recipe;
}

final resumeCookingProvider = FutureProvider.autoDispose<ResumeCooking?>((
  ref,
) async {
  ref.watch(recipeRevisionProvider);
  final session = ref.watch(cookingSessionRepositoryProvider).load();
  if (session == null) return null;
  final recipe = await ref
      .watch(recipeRepositoryProvider)
      .getById(session.recipeId);
  if (recipe == null) return null;
  return ResumeCooking(session, recipe);
});

Future<void> setRecipeFavorite(WidgetRef ref, String id, bool value) async {
  await ref.read(recipeRepositoryProvider).setFavorite(id, value);
  ref.read(recipeRevisionProvider.notifier).bump();
}

final timerRepositoryProvider = Provider<TimerRepository>(
  (ref) => TimerRepository(ref.watch(sharedPreferencesProvider)),
);

final cookingFlowProvider = Provider<CookingFlow>(
  (ref) => CookingFlow(
    ref.watch(cookingSessionRepositoryProvider),
    ref.watch(recipeRepositoryProvider),
  ),
);

// Dịch vụ thiết bị: test override bằng bản giả.
final ttsServiceProvider = Provider<TtsService>((ref) => FlutterTtsService());

final voiceCommandServiceProvider = Provider<VoiceCommandService>(
  (ref) => SpeechVoiceCommandService(),
);

final wakelockServiceProvider = Provider<WakelockService>(
  (ref) => const PlusWakelockService(),
);

/// Được override trong main() sau khi khởi tạo plugin (hoặc trong test).
final timerNotificationServiceProvider = Provider<TimerNotificationService>(
  (ref) => throw UnimplementedError(
    'timerNotificationServiceProvider chưa được override',
  ),
);

// ---- AI, hồ sơ, bản nháp ----

final secureKeyStoreProvider = Provider<SecureKeyStore>(
  (ref) => FlutterSecureKeyStore(),
);

final geminiClientProvider = Provider<GeminiClient>(
  (ref) => GeminiClient(GeminiClient.createDio()),
);

final aiSettingsStoreProvider = Provider<AiSettingsStore>(
  (ref) => AiSettingsStore(ref.watch(sharedPreferencesProvider)),
);

final recipeAiServiceProvider = Provider<RecipeAiService>(
  (ref) => RecipeAiService(
    client: ref.watch(geminiClientProvider),
    keys: ref.watch(secureKeyStoreProvider),
    settings: ref.watch(aiSettingsStoreProvider),
    clock: ref.watch(clockProvider),
  ),
);

final imageServiceProvider = Provider<ImageService>(
  (ref) => PluginImageService(),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(sharedPreferencesProvider)),
);

class FamilyProfileNotifier extends Notifier<FamilyProfile> {
  @override
  FamilyProfile build() => ref.watch(profileRepositoryProvider).load();

  Future<void> update(FamilyProfile profile) async {
    state = profile;
    await ref.read(profileRepositoryProvider).save(profile);
  }
}

final familyProfileProvider =
    NotifierProvider<FamilyProfileNotifier, FamilyProfile>(
      FamilyProfileNotifier.new,
    );

class AiSettingsNotifier extends Notifier<AiSettings> {
  @override
  AiSettings build() => ref.watch(aiSettingsStoreProvider).load();

  Future<void> setModel(String model) async {
    state = state.copyWith(model: model);
    await ref.read(aiSettingsStoreProvider).save(state);
  }
}

final aiSettingsProvider = NotifierProvider<AiSettingsNotifier, AiSettings>(
  AiSettingsNotifier.new,
);

/// Có API key hay chưa (không giữ giá trị key trong state).
class ApiKeyStatus extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final key = await ref.watch(secureKeyStoreProvider).read();
    return key != null && key.trim().isNotEmpty;
  }

  Future<void> save(String key) async {
    await ref.read(secureKeyStoreProvider).write(key);
    state = const AsyncData(true);
  }

  Future<void> clear() async {
    await ref.read(secureKeyStoreProvider).delete();
    state = const AsyncData(false);
  }
}

final apiKeyStatusProvider = AsyncNotifierProvider<ApiKeyStatus, bool>(
  ApiKeyStatus.new,
);

/// Bản nháp AI chưa lưu (id `draft-...`), chỉ sống trong bộ nhớ.
class DraftRecipes extends Notifier<Map<String, Recipe>> {
  @override
  Map<String, Recipe> build() => const {};

  void put(Recipe r) => state = {...state, r.id: r};
}

final draftRecipesProvider =
    NotifierProvider<DraftRecipes, Map<String, Recipe>>(DraftRecipes.new);

bool isDraftId(String id) => id.startsWith(RecipeAiService.draftPrefix);

/// Lưu bản nháp vào Sổ tay (ai_saved, id `ai-<uuid>`) (bản nháp vẫn nằm trong bộ nhớ tạm để màn đang mở không bị trống).
Future<Recipe> saveDraftRecipe(WidgetRef ref, Recipe draft) async {
  final saved = await ref.read(recipeRepositoryProvider).saveDraft(draft);
  ref.read(recipeRevisionProvider.notifier).bump();
  return saved;
}
