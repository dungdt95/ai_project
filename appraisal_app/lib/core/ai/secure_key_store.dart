import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Nơi lưu Gemini API key. Chỉ dùng kho an toàn của hệ điều hành; không bao giờ
/// đưa key vào shared_preferences, log hay backup (DEV_RULES §4).
abstract class SecureKeyStore {
  Future<String?> read();
  Future<void> write(String key);
  Future<void> delete();
}

class FlutterSecureKeyStore implements SecureKeyStore {
  FlutterSecureKeyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _name = 'gemini_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      final v = await _storage.read(key: _name);
      return v == null || v.trim().isEmpty ? null : v.trim();
    } on Object {
      // Kho bị hỏng (đổi máy/khôi phục): coi như chưa có key, không crash.
      return null;
    }
  }

  @override
  Future<void> write(String key) =>
      _storage.write(key: _name, value: key.trim());

  @override
  Future<void> delete() => _storage.delete(key: _name);
}
