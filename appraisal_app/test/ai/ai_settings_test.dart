import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/core/ai/secure_key_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

void main() {
  group('AiSettings', () {
    test('dữ liệu hỏng hoặc thiếu -> model mặc định', () {
      expect(AiSettings.fromJson(null).model, AiSettings.defaultModel);
      expect(AiSettings.fromJson('abc').model, AiSettings.defaultModel);
      expect(AiSettings.fromJson({'model': 5}).model, AiSettings.defaultModel);
      expect(
        AiSettings.fromJson({'model': '  '}).model,
        AiSettings.defaultModel,
      );
    });

    test('round-trip qua SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final store = AiSettingsStore(await SharedPreferences.getInstance());
      expect(store.load().model, AiSettings.defaultModel);
      await store.save(const AiSettings(model: 'gemini-x'));
      expect(store.load().model, 'gemini-x');
    });

    test('JSON lưu hỏng -> mặc định, không ném lỗi', () async {
      SharedPreferences.setMockInitialValues({
        AiSettingsStore.prefsKey: '{không phải json',
      });
      final store = AiSettingsStore(await SharedPreferences.getInstance());
      expect(store.load().model, AiSettings.defaultModel);
    });
  });

  group('SecureKeyStore (bộ nhớ giả)', () {
    test('ghi, đọc, xoá; key được cắt khoảng trắng', () async {
      final store = MemoryKeyStore();
      expect(await store.read(), isNull);
      await store.write('  abc  ');
      expect(await store.read(), 'abc');
      await store.delete();
      expect(await store.read(), isNull);
    });

    test('FlutterSecureKeyStore là SecureKeyStore', () {
      expect(FlutterSecureKeyStore(), isA<SecureKeyStore>());
    });
  });
}
