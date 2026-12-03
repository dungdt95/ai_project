import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kDefaultGeminiModel = 'gemini-flash-lite-latest';

/// Trừu tượng hóa lưu trữ bảo mật để có thể mock trong unit/widget test.
abstract class SecureKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyStore implements SecureKeyStore {
  const FlutterSecureKeyStore([
    this._storage = const FlutterSecureStorage(),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Quản lý cấu hình Trợ lý AI: API Key (lưu bảo mật), model và xác nhận
/// quyền riêng tư trước lần gửi dữ liệu đầu tiên.
class AiSettings extends ChangeNotifier {
  AiSettings({SecureKeyStore? secureStore})
      : _secure = secureStore ?? const FlutterSecureKeyStore();

  static const _apiKeyStorageKey = 'gemini_api_key_v1';
  static const _modelPrefKey = 'gemini_model_v1';
  static const _privacyPrefKey = 'ai_privacy_accepted_v1';

  final SecureKeyStore _secure;

  String _apiKey = '';
  String _model = kDefaultGeminiModel;
  bool _hasAcceptedPrivacy = false;
  bool _loaded = false;

  String get apiKey => _apiKey;
  bool get hasApiKey => _apiKey.trim().isNotEmpty;
  String get model => _model;
  bool get hasAcceptedPrivacy => _hasAcceptedPrivacy;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    try {
      _apiKey = (await _secure.read(_apiKeyStorageKey))?.trim() ?? '';
    } catch (_) {
      _apiKey = '';
    }
    final prefs = await SharedPreferences.getInstance();
    final savedModel = prefs.getString(_modelPrefKey)?.trim();
    _model = (savedModel != null && savedModel.isNotEmpty)
        ? savedModel
        : kDefaultGeminiModel;
    _hasAcceptedPrivacy = prefs.getBool(_privacyPrefKey) ?? false;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setApiKey(String key) async {
    final trimmed = key.trim();
    _apiKey = trimmed;
    if (trimmed.isEmpty) {
      await _secure.delete(_apiKeyStorageKey);
    } else {
      await _secure.write(_apiKeyStorageKey, trimmed);
    }
    notifyListeners();
  }

  Future<void> clearApiKey() => setApiKey('');

  Future<void> setModel(String model) async {
    final trimmed = model.trim();
    _model = trimmed.isEmpty ? kDefaultGeminiModel : trimmed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modelPrefKey, _model);
    notifyListeners();
  }

  Future<void> acceptPrivacy() async {
    if (_hasAcceptedPrivacy) return;
    _hasAcceptedPrivacy = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_privacyPrefKey, true);
    notifyListeners();
  }
}

/// Singleton tiện lợi dùng chung trong app (có thể thay bằng instance riêng khi test).
final AiSettings appAiSettings = AiSettings();
