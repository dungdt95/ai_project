import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../repositories/settings_repository.dart';
import 'ai_feature_flags.dart';
import 'gemini_client.dart';

/// Cấu hình trợ lý AI. API key nằm trong flutter_secure_storage; các thiết lập
/// khác (bật/tắt, chuỗi model, thời điểm đồng ý quyền riêng tư) nằm trong bảng
/// `settings`. KHÔNG bao giờ log hay hiển thị key ngoài ô nhập.
class AiConfigService {
  static const List<String> defaultModels = kDefaultGeminiModels;

  static const String _keySecret = 'gemini_api_key';
  static const String keyEnabled = 'ai_enabled';
  static const String keyModels = 'ai_models';
  static const String keyConsentAt = 'ai_privacy_consent_at';
  static const String keyFeatMeter = 'ai_feat_meter';
  static const String keyFeatIdCard = 'ai_feat_idcard';
  static const String keyFeatBank = 'ai_feat_bank';
  static const String keyFeatExpense = 'ai_feat_expense';
  static const String keyFeatMessage = 'ai_feat_message';
  static const String keyFeatAssistant = 'ai_feat_assistant';

  final SettingsRepository _settings;
  final FlutterSecureStorage _secure;

  AiConfigService(this._settings,
      {FlutterSecureStorage secure = const FlutterSecureStorage()})
      : _secure = secure;

  Future<String?> getApiKey() async {
    try {
      final v = await _secure.read(key: _keySecret);
      return (v == null || v.trim().isEmpty) ? null : v.trim();
    } catch (_) {
      return null;
    }
  }

  Future<void> setApiKey(String? key) async {
    final k = key?.trim() ?? '';
    if (k.isEmpty) {
      await _secure.delete(key: _keySecret);
    } else {
      await _secure.write(key: _keySecret, value: k);
    }
  }

  Future<bool> isEnabled() async => (await _settings.get(keyEnabled)) == '1';

  Future<void> setEnabled(bool v) => _settings.set(keyEnabled, v ? '1' : '0');

  Future<List<String>> getModels() async {
    final raw = await _settings.get(keyModels);
    if (raw == null || raw.isEmpty) return defaultModels;
    try {
      final list = (jsonDecode(raw) as List).cast<String>();
      final cleaned = parseModels(list.join(','));
      return cleaned.isEmpty ? defaultModels : cleaned;
    } catch (_) {
      return defaultModels;
    }
  }

  Future<void> setModels(List<String> models) async {
    final cleaned = parseModels(models.join(','));
    await _settings.set(
        keyModels, jsonEncode(cleaned.isEmpty ? defaultModels : cleaned));
  }

  /// Tách chuỗi người dùng nhập (phân tách bằng dấu phẩy/xuống dòng).
  static List<String> parseModels(String input) => input
      .split(RegExp(r'[,\n;]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<DateTime?> getConsentAt() async {
    final raw = await _settings.get(keyConsentAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<bool> hasConsent() async => (await getConsentAt()) != null;

  Future<void> recordConsent() =>
      _settings.set(keyConsentAt, DateTime.now().toIso8601String());

  /// Đã bật + có key: đủ điều kiện gọi AI (chưa tính đồng ý quyền riêng tư).
  Future<bool> isReady() async =>
      await isEnabled() && await getApiKey() != null;

  static String featureKey(AiFeature f) {
    switch (f) {
      case AiFeature.meterOcr:
        return keyFeatMeter;
      case AiFeature.idCardOcr:
        return keyFeatIdCard;
      case AiFeature.bankReconcile:
        return keyFeatBank;
      case AiFeature.expenseScan:
        return keyFeatExpense;
      case AiFeature.messageComposer:
        return keyFeatMessage;
      case AiFeature.assistantChat:
        return keyFeatAssistant;
    }
  }

  /// Công tắc riêng của một tính năng (chưa lưu -> giá trị mặc định).
  Future<bool> isFeatureOn(AiFeature f) async {
    final v = await _settings.get(featureKey(f));
    if (v == null) return const AiFeatureFlags().isSwitchOn(f);
    return v == '1';
  }

  Future<void> setFeatureOn(AiFeature f, bool on) =>
      _settings.set(featureKey(f), on ? '1' : '0');

  /// Gom AI tổng + key + các công tắc để UI quyết định hiện/ẩn nút AI.
  Future<AiFeatureFlags> getFeatureFlags() async => AiFeatureFlags(
        aiEnabled: await isEnabled(),
        hasKey: await getApiKey() != null,
        meterOcr: await isFeatureOn(AiFeature.meterOcr),
        idCardOcr: await isFeatureOn(AiFeature.idCardOcr),
        bankReconcile: await isFeatureOn(AiFeature.bankReconcile),
        expenseScan: await isFeatureOn(AiFeature.expenseScan),
        messageComposer: await isFeatureOn(AiFeature.messageComposer),
        assistantChat: await isFeatureOn(AiFeature.assistantChat),
      );

  /// Gọi thử một câu hỏi ngắn qua chuỗi model. Trả tên model đã phản hồi.
  /// Ném [GeminiException] (tiếng Việt) khi lỗi.
  Future<String> testConnection(GeminiClient client,
      {String? apiKey, List<String>? models}) async {
    final key = apiKey ?? await getApiKey();
    final list = models ?? await getModels();
    if (key == null || key.isEmpty) {
      throw GeminiException(GeminiErrorKind.notConfigured, 'Chưa nhập API key.');
    }
    // generateText không trả tên model; thử lần lượt từng model để biết model nào sống.
    GeminiException? last;
    for (final m in list) {
      try {
        await client.generateText(
            apiKey: key, models: [m], prompt: 'Trả lời đúng một từ: OK');
        return m;
      } on GeminiException catch (e) {
        if (e.kind == GeminiErrorKind.invalidKey) rethrow;
        last = e;
      }
    }
    throw last ??
        GeminiException(GeminiErrorKind.temporary, 'Không kết nối được AI.');
  }
}
