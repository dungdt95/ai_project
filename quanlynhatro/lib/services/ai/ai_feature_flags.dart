// Thuần Dart: quyết định nút AI nào được hiện. Có unit test.

/// Các tính năng AI có công tắc riêng.
enum AiFeature {
  meterOcr,
  idCardOcr,
  bankReconcile,
  expenseScan,
  messageComposer,
  assistantChat
}

/// Trạng thái cấu hình AI + công tắc từng tính năng.
/// Một nút AI chỉ hiện khi AI tổng đang bật, đã có API key và công tắc của
/// chính tính năng đó bật. Ngược lại màn hình giữ nguyên như khi chưa có AI.
class AiFeatureFlags {
  final bool aiEnabled;
  final bool hasKey;
  final bool meterOcr;
  final bool idCardOcr;
  final bool bankReconcile;
  final bool expenseScan;
  final bool messageComposer;
  final bool assistantChat;

  const AiFeatureFlags({
    this.aiEnabled = false,
    this.hasKey = false,
    this.meterOcr = defaultMeterOcr,
    this.idCardOcr = defaultIdCardOcr,
    this.bankReconcile = defaultBankReconcile,
    this.expenseScan = defaultExpenseScan,
    this.messageComposer = defaultMessageComposer,
    this.assistantChat = defaultAssistantChat,
  });

  /// Mặc định từng công tắc: đọc số giữ hành vi 2A (bật), các tính năng mới tắt.
  static const bool defaultMeterOcr = true;
  static const bool defaultIdCardOcr = false;
  static const bool defaultBankReconcile = false;
  static const bool defaultExpenseScan = false;
  static const bool defaultMessageComposer = false;
  static const bool defaultAssistantChat = false;

  /// Chưa cấu hình AI: không nút nào hiện.
  static const AiFeatureFlags off = AiFeatureFlags();

  bool isSwitchOn(AiFeature f) {
    switch (f) {
      case AiFeature.meterOcr:
        return meterOcr;
      case AiFeature.idCardOcr:
        return idCardOcr;
      case AiFeature.bankReconcile:
        return bankReconcile;
      case AiFeature.expenseScan:
        return expenseScan;
      case AiFeature.messageComposer:
        return messageComposer;
      case AiFeature.assistantChat:
        return assistantChat;
    }
  }

  /// Nút của tính năng [f] có được hiện không.
  bool isVisible(AiFeature f) => aiEnabled && hasKey && isSwitchOn(f);

  AiFeatureFlags withSwitch(AiFeature f, bool value) => AiFeatureFlags(
        aiEnabled: aiEnabled,
        hasKey: hasKey,
        meterOcr: f == AiFeature.meterOcr ? value : meterOcr,
        idCardOcr: f == AiFeature.idCardOcr ? value : idCardOcr,
        bankReconcile: f == AiFeature.bankReconcile ? value : bankReconcile,
        expenseScan: f == AiFeature.expenseScan ? value : expenseScan,
        messageComposer:
            f == AiFeature.messageComposer ? value : messageComposer,
        assistantChat: f == AiFeature.assistantChat ? value : assistantChat,
      );
}
