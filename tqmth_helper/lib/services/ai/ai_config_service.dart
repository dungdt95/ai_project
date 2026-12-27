import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../../data/repositories/settings_repository.dart';
import 'ai_client.dart';
import 'gemini_client.dart';

/// Interface lưu bí mật (tách riêng để test không cần native plugin).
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
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Cấu hình Gemini Free: bật/tắt & model lưu ở SQLite settings; API key CHỈ lưu trong SecureStorage.
class AiConfigService {
  static const enabledKey = 'ai_enabled';
  static const modelKey = 'ai_model';
  static const _apiKeyName = 'gemini_api_key';

  final SettingsRepository _settings;
  final SecretStore _secrets;
  final http.Client? _httpClient;

  AiConfigService({
    SettingsRepository? settings,
    SecretStore? secrets,
    http.Client? httpClient,
  })  : _settings = settings ?? SettingsRepository(),
        _secrets = secrets ?? SecureSecretStore(),
        _httpClient = httpClient;

  Future<bool> isEnabled() async => (await _settings.get(enabledKey)) == 'true';

  Future<void> setEnabled(bool value) =>
      _settings.set(enabledKey, value.toString());

  Future<String> getModel() async {
    final m = (await _settings.get(modelKey))?.trim();
    return (m == null || !isValidModelName(m)) ? kDefaultGeminiModel : m;
  }

  Future<void> setModel(String model) async {
    final m = model.trim();
    await _settings.set(
        modelKey, isValidModelName(m) ? m : kDefaultGeminiModel);
  }

  Future<String?> getApiKey() async {
    final k = (await _secrets.read(_apiKeyName))?.trim();
    return (k == null || k.isEmpty) ? null : k;
  }

  Future<bool> hasApiKey() async => (await getApiKey()) != null;

  Future<void> setApiKey(String key) async {
    final k = key.trim();
    if (k.isEmpty) {
      await clearApiKey();
      return;
    }
    await _secrets.write(_apiKeyName, k);
  }

  Future<void> clearApiKey() => _secrets.delete(_apiKeyName);

  Future<bool> isReady() async => await isEnabled() && await hasApiKey();

  Future<AiClient> createClient() async {
    final key = await getApiKey();
    if (!await isEnabled() || key == null) {
      throw const AiException.disabled();
    }
    return GeminiClient(
      apiKey: key,
      model: await getModel(),
      httpClient: _httpClient,
    );
  }

  /// Kiểm tra kết nối API key với một câu lệnh JSON siêu nhẹ (~20 token).
  Future<String> testConnection(
      {String? overrideKey, String? overrideModel}) async {
    final key = (overrideKey ?? await getApiKey())?.trim();
    if (key == null || key.isEmpty) {
      throw const AiException(
          AiErrorCode.invalidKey, 'Vui lòng nhập khóa API Gemini Free.');
    }
    final model = (overrideModel ?? await getModel()).trim();
    final client = GeminiClient(
      apiKey: key,
      model: isValidModelName(model) ? model : kDefaultGeminiModel,
      httpClient: _httpClient,
    );
    final res = await client.generateJson(
      'Trả về JSON {"ok": true, "message": "Kết nối thành công"}',
      {
        'type': 'OBJECT',
        'properties': {
          'ok': {'type': 'BOOLEAN'},
          'message': {'type': 'STRING'},
        },
        'required': ['ok'],
      },
    );
    if (res['ok'] == true) {
      return 'Kết nối Gemini ($model) thành công!';
    }
    throw const AiException(
        AiErrorCode.badResponse, 'Phản hồi kiểm tra không hợp lệ.');
  }
}
