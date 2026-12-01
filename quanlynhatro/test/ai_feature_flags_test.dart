import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/repositories/settings_repository.dart';
import 'package:quanlynhatro/services/ai/ai_config_service.dart';
import 'package:quanlynhatro/services/ai/ai_feature_flags.dart';

/// SettingsRepository giữ trong bộ nhớ (không cần DB).
class _MemSettings extends SettingsRepository {
  final Map<String, String> store = {};
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async => store[key] = value;
}

void main() {
  group('AiFeatureFlags.isVisible (hàm thuần)', () {
    test('mặc định: đọc số BẬT, quét CCCD TẮT, đối khớp TẮT', () {
      const f = AiFeatureFlags();
      expect(f.meterOcr, isTrue);
      expect(f.idCardOcr, isFalse);
      expect(f.bankReconcile, isFalse);
    });

    test('AI sẵn sàng + mặc định: chỉ nút đọc số hiện', () {
      const f = AiFeatureFlags(aiEnabled: true, hasKey: true);
      expect(f.isVisible(AiFeature.meterOcr), isTrue);
      expect(f.isVisible(AiFeature.idCardOcr), isFalse);
      expect(f.isVisible(AiFeature.bankReconcile), isFalse);
    });

    test('mỗi công tắc độc lập với nhau', () {
      const base = AiFeatureFlags(aiEnabled: true, hasKey: true);
      final f = base
          .withSwitch(AiFeature.meterOcr, false)
          .withSwitch(AiFeature.idCardOcr, true)
          .withSwitch(AiFeature.bankReconcile, false);
      expect(f.isVisible(AiFeature.meterOcr), isFalse);
      expect(f.isVisible(AiFeature.idCardOcr), isTrue);
      expect(f.isVisible(AiFeature.bankReconcile), isFalse);
    });

    test('AI tổng tắt hoặc chưa có key -> KHÔNG nút nào hiện dù công tắc bật',
        () {
      for (final (en, key) in [(false, true), (true, false), (false, false)]) {
        final f = AiFeatureFlags(
            aiEnabled: en,
            hasKey: key,
            meterOcr: true,
            idCardOcr: true,
            bankReconcile: true);
        for (final feat in AiFeature.values) {
          expect(f.isVisible(feat), isFalse,
              reason: 'aiEnabled=$en hasKey=$key $feat');
        }
      }
    });

    test('cả 3 công tắc tắt -> không nút AI nào hiện (màn hình y như trước)',
        () {
      const f = AiFeatureFlags(
          aiEnabled: true,
          hasKey: true,
          meterOcr: false,
          idCardOcr: false,
          bankReconcile: false);
      for (final feat in AiFeature.values) {
        expect(f.isVisible(feat), isFalse, reason: '$feat');
      }
    });

    test('AiFeatureFlags.off: không nút nào hiện', () {
      for (final feat in AiFeature.values) {
        expect(AiFeatureFlags.off.isVisible(feat), isFalse);
      }
    });
  });

  group('AiConfigService lưu công tắc', () {
    late _MemSettings settings;
    late AiConfigService cfg;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      settings = _MemSettings();
      cfg = AiConfigService(settings);
    });

    test('chưa lưu gì -> giá trị mặc định', () async {
      expect(await cfg.isFeatureOn(AiFeature.meterOcr), isTrue);
      expect(await cfg.isFeatureOn(AiFeature.idCardOcr), isFalse);
      expect(await cfg.isFeatureOn(AiFeature.bankReconcile), isFalse);
      final flags = await cfg.getFeatureFlags();
      expect(flags.aiEnabled, isFalse);
      expect(flags.hasKey, isFalse);
      for (final f in AiFeature.values) {
        expect(flags.isVisible(f), isFalse);
      }
    });

    test('bật/tắt từng công tắc được lưu và đọc lại đúng', () async {
      await cfg.setFeatureOn(AiFeature.idCardOcr, true);
      await cfg.setFeatureOn(AiFeature.meterOcr, false);
      expect(await cfg.isFeatureOn(AiFeature.idCardOcr), isTrue);
      expect(await cfg.isFeatureOn(AiFeature.meterOcr), isFalse);
      expect(await cfg.isFeatureOn(AiFeature.bankReconcile), isFalse);
      // khóa lưu riêng biệt
      expect(settings.store.keys.toSet(), {
        AiConfigService.keyFeatIdCard,
        AiConfigService.keyFeatMeter,
      });
      await cfg.setFeatureOn(AiFeature.idCardOcr, false);
      expect(await cfg.isFeatureOn(AiFeature.idCardOcr), isFalse);
    });

    test('đủ điều kiện (AI bật + có key + công tắc) mới hiện nút', () async {
      await cfg.setEnabled(true);
      await cfg.setApiKey('KEY-GIA');
      await cfg.setFeatureOn(AiFeature.bankReconcile, true);
      final flags = await cfg.getFeatureFlags();
      expect(flags.isVisible(AiFeature.meterOcr), isTrue); // mặc định bật
      expect(flags.isVisible(AiFeature.idCardOcr), isFalse);
      expect(flags.isVisible(AiFeature.bankReconcile), isTrue);

      await cfg.setEnabled(false); // tắt AI tổng -> ẩn hết
      final off = await cfg.getFeatureFlags();
      for (final f in AiFeature.values) {
        expect(off.isVisible(f), isFalse);
      }
    });
  });

  group('Phase 4B: Soạn tin AI + Hỏi đáp dữ liệu AI', () {
    test('mặc định TẮT cả hai (kể cả khi AI tổng bật + có key)', () {
      const f = AiFeatureFlags(aiEnabled: true, hasKey: true);
      expect(f.messageComposer, isFalse);
      expect(f.assistantChat, isFalse);
      expect(f.isVisible(AiFeature.messageComposer), isFalse);
      expect(f.isVisible(AiFeature.assistantChat), isFalse);
    });

    test('công tắc độc lập, lưu khóa riêng, cần AI tổng + key', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final settings = _MemSettings();
      final cfg = AiConfigService(settings);
      await cfg.setEnabled(true);
      await cfg.setApiKey('KEY-GIA');
      await cfg.setFeatureOn(AiFeature.assistantChat, true);
      var flags = await cfg.getFeatureFlags();
      expect(flags.isVisible(AiFeature.assistantChat), isTrue);
      expect(flags.isVisible(AiFeature.messageComposer), isFalse);
      await cfg.setFeatureOn(AiFeature.messageComposer, true);
      flags = await cfg.getFeatureFlags();
      expect(flags.isVisible(AiFeature.messageComposer), isTrue);
      expect(settings.store[AiConfigService.keyFeatAssistant], '1');
      expect(settings.store[AiConfigService.keyFeatMessage], '1');
      await cfg.setEnabled(false);
      flags = await cfg.getFeatureFlags();
      expect(flags.isVisible(AiFeature.assistantChat), isFalse);
      expect(flags.isVisible(AiFeature.messageComposer), isFalse);
    });

    test('withSwitch giữ nguyên các công tắc khác', () {
      const base = AiFeatureFlags(aiEnabled: true, hasKey: true);
      final f = base.withSwitch(AiFeature.assistantChat, true);
      expect(f.assistantChat, isTrue);
      expect(f.messageComposer, isFalse);
      expect(f.meterOcr, isTrue);
    });
  });
}
