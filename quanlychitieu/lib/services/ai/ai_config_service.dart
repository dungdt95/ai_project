import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../data/repositories/settings_repository.dart';
import 'ai_client.dart';
import 'gemini_client.dart';

/// Nơi giữ bí mật (khóa API). Tách interface để test không cần plugin.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSecretStore implements SecretStore {
  final _storage = const FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Cấu hình AI. Bật/tắt và tên model nằm trong bảng `settings`; khóa API **chỉ** nằm trong
/// secure storage nên không bao giờ vào SQLite hay file backup.
class AiConfigService {
  static const enabledKey = 'ai_enabled';
  static const modelKey = 'ai_model';
  static const _apiKeyName = 'gemini_api_key';

  final SettingsRepository _settings;
  final SecretStore _secrets;

  AiConfigService({SettingsRepository? settings, SecretStore? secrets})
      : _settings = settings ?? SettingsRepository(),
        _secrets = secrets ?? SecureSecretStore();

  Future<bool> isEnabled() async => (await _settings.get(enabledKey)) == 'true';
  Future<void> setEnabled(bool v) => _settings.set(enabledKey, v.toString());

  Future<String> getModel() async {
    final m = (await _settings.get(modelKey))?.trim();
    return (m == null || !isValidModelName(m)) ? kDefaultGeminiModel : m;
  }

  /// Model không hợp lệ (ký tự lạ) thì dùng mặc định.
  Future<void> setModel(String model) async {
    final m = model.trim();
    await _settings.set(modelKey, isValidModelName(m) ? m : kDefaultGeminiModel);
  }

  Future<String?> getApiKey() async {
    final k = (await _secrets.read(_apiKeyName))?.trim();
    return (k == null || k.isEmpty) ? null : k;
  }

  Future<bool> hasApiKey() async => (await getApiKey()) != null;

  Future<void> setApiKey(String key) async {
    final k = key.trim();
    if (k.isEmpty) return clearApiKey();
    await _secrets.write(_apiKeyName, k);
  }

  Future<void> clearApiKey() => _secrets.delete(_apiKeyName);

  /// AI dùng được: đã bật và có khóa.
  Future<bool> isReady() async => await isEnabled() && await hasApiKey();

  /// Client Gemini theo cấu hình; ném [AiException.disabled] nếu AI tắt hoặc thiếu khóa.
  Future<AiClient> createClient() async {
    final key = await getApiKey();
    if (!await isEnabled() || key == null) throw const AiException.disabled();
    return GeminiClient(apiKey: key, model: await getModel());
  }
}
