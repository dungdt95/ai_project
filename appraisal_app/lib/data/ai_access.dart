import '../core/ai/gemini_client.dart';
import '../core/ai/secure_key_store.dart';
import 'onboarding_repository.dart';

/// Điều kiện để gọi AI (DEV_CHECKLIST M2: chặn luồng khi chưa có key).
enum AiReadiness { ready, needsConsent, missingKey }

/// Kiểm tra đã đồng ý lưu ý + có API key; dùng chung cho phân tích, ước giá, hỏi đáp.
class AiAccess {
  const AiAccess({required this.keys, required this.onboarding});

  final SecureKeyStore keys;
  final OnboardingRepository onboarding;

  Future<AiReadiness> readiness() async {
    if (!onboarding.isAccepted) return AiReadiness.needsConsent;
    final key = await keys.read();
    if (key == null || key.trim().isEmpty) return AiReadiness.missingKey;
    return AiReadiness.ready;
  }

  /// Trả API key hoặc ném [AiException] tiếng Việt.
  Future<String> requireKey() async {
    switch (await readiness()) {
      case AiReadiness.needsConsent:
        throw const AiException(
          'Bạn cần đọc và đồng ý lưu ý ban đầu trước khi dùng AI.',
        );
      case AiReadiness.missingKey:
        throw const MissingApiKeyException();
      case AiReadiness.ready:
        return (await keys.read())?.trim() ?? '';
    }
  }
}
