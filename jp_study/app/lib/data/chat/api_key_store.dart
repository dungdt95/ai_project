import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Nơi giữ API key Gemini. CHỈ ở kho an toàn của thiết bị — không bao giờ ở `progress.db`/`app_settings`
/// (vì progress.db đi vào sao lưu/Drive), không log, không đưa vào URL.
abstract interface class ApiKeyStore {
  Future<String?> read();

  Future<void> write(String key);

  Future<void> delete();
}

/// Bản thật: Android Keystore qua `flutter_secure_storage`.
class SecureApiKeyStore implements ApiKeyStore {
  SecureApiKeyStore({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  static const _name = 'gemini_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      final v = await _storage.read(key: _name);
      return v == null || v.trim().isEmpty ? null : v.trim();
    } on Object {
      return null; // kho lỗi/bị xoá: coi như chưa có key, không làm sập app
    }
  }

  @override
  Future<void> write(String key) => _storage.write(key: _name, value: key.trim());

  @override
  Future<void> delete() => _storage.delete(key: _name);
}

/// Bản trong bộ nhớ, dùng cho test.
class MemoryApiKeyStore implements ApiKeyStore {
  MemoryApiKeyStore([this._key]);

  String? _key;

  @override
  Future<String?> read() async => _key;

  @override
  Future<void> write(String key) async => _key = key.trim();

  @override
  Future<void> delete() async => _key = null;
}

/// Dạng hiển thị an toàn của key: chỉ tối đa 4 ký tự cuối (`••••abcd`). Key quá ngắn (≤ 4) → chỉ dấu chấm.
String maskApiKey(String key) {
  final k = key.trim();
  if (k.isEmpty) return '';
  final tail = k.length > 8 ? k.substring(k.length - 4) : '';
  return '••••••••$tail';
}
