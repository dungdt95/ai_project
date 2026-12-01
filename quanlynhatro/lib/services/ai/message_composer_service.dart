import '../../utils/format_utils.dart';
import 'ai_config_service.dart';
import 'gemini_client.dart';

/// Tình huống soạn tin nhắn.
enum MessageScenario {
  firstReminder,
  overdueReminder,
  renewalInquiry,
  maintenanceNotice,
  priceAdjustment,
}

extension MessageScenarioLabel on MessageScenario {
  String get label {
    switch (this) {
      case MessageScenario.firstReminder:
        return 'Nhắc đóng tiền (lần 1)';
      case MessageScenario.overdueReminder:
        return 'Nhắc quá hạn';
      case MessageScenario.renewalInquiry:
        return 'Hỏi gia hạn hợp đồng';
      case MessageScenario.maintenanceNotice:
        return 'Thông báo bảo trì';
      case MessageScenario.priceAdjustment:
        return 'Thông báo điều chỉnh giá';
    }
  }

  /// Tình huống cần người dùng nhập thêm nội dung (bảo trì/giá mới).
  bool get needsExtraNote =>
      this == MessageScenario.maintenanceNotice ||
      this == MessageScenario.priceAdjustment;
}

/// Giọng điệu tin nhắn.
enum MessageTone { polite, friendly, firm }

extension MessageToneLabel on MessageTone {
  String get label {
    switch (this) {
      case MessageTone.polite:
        return 'Lịch sự';
      case MessageTone.friendly:
        return 'Thân thiện';
      case MessageTone.firm:
        return 'Nghiêm túc';
    }
  }

  String get promptText {
    switch (this) {
      case MessageTone.polite:
        return 'lịch sự, nhã nhặn';
      case MessageTone.friendly:
        return 'thân thiện, gần gũi';
      case MessageTone.firm:
        return 'nghiêm túc, dứt khoát nhưng không thô lỗ';
    }
  }
}

/// Dữ liệu ngữ cảnh gửi cho AI. KHÔNG có SĐT/CCCD: chỉ tên + số phòng + số tiền.
class MessageContext {
  final String buildingName;
  final String roomNumber;
  final String? tenantName;
  final int? amount; // đồng (remaining)
  final int? month;
  final int? year;
  final int daysLate;
  final DateTime? contractEnd;
  final String? extraNote; // vd nội dung bảo trì / mức giá mới

  const MessageContext({
    required this.buildingName,
    required this.roomNumber,
    this.tenantName,
    this.amount,
    this.month,
    this.year,
    this.daysLate = 0,
    this.contractEnd,
    this.extraNote,
  });
}

/// Số ngày trễ: hóa đơn tháng [month]/[year] coi là đến hạn vào cuối tháng đó;
/// [now] sau hạn bao nhiêu ngày (>= 0).
int invoiceDaysLate(int month, int year, DateTime now) {
  final due = DateTime(year, month + 1, 0);
  final today = DateTime(now.year, now.month, now.day);
  final d = today.difference(due).inDays;
  return d < 0 ? 0 : d;
}

/// Prompt (thuần Dart, có test): chứa đúng dữ liệu cần thiết.
String buildMessagePrompt(
    MessageScenario scenario, MessageTone tone, MessageContext c) {
  final who = (c.tenantName ?? '').trim();
  final facts = <String>[
    'Nhà trọ: ${c.buildingName}',
    'Phòng: ${c.roomNumber}',
    if (who.isNotEmpty) 'Tên khách: $who',
    if (c.amount != null)
      'Số tiền còn phải đóng: ${FormatUtils.moneyVnd(c.amount)}',
    if (c.month != null && c.year != null)
      'Kỳ hóa đơn: tháng ${c.month}/${c.year}',
    if (scenario == MessageScenario.overdueReminder && c.daysLate > 0)
      'Số ngày đã trễ: ${c.daysLate}',
    if (c.contractEnd != null)
      'Hợp đồng hết hạn ngày: ${FormatUtils.date(c.contractEnd)}',
    if ((c.extraNote ?? '').trim().isNotEmpty)
      'Nội dung cần nêu: ${c.extraNote!.trim()}',
  ];
  const tasks = {
    MessageScenario.firstReminder:
        'Soạn tin nhắc khách đóng tiền nhà lần đầu, nhẹ nhàng.',
    MessageScenario.overdueReminder:
        'Soạn tin nhắc khách đã quá hạn đóng tiền nhà, nêu rõ số ngày trễ và '
            'số tiền.',
    MessageScenario.renewalInquiry:
        'Soạn tin hỏi khách có muốn gia hạn hợp đồng thuê không.',
    MessageScenario.maintenanceNotice:
        'Soạn thông báo bảo trì/sửa chữa gửi khách.',
    MessageScenario.priceAdjustment:
        'Soạn thông báo điều chỉnh giá thuê/dịch vụ gửi khách.',
  };
  return 'Bạn là chủ nhà trọ ở Việt Nam. ${tasks[scenario]}\n'
      'Giọng điệu: ${tone.promptText}. Viết bằng tiếng Việt, ngắn gọn (tối đa '
      '6 câu), xưng hô tự nhiên, phù hợp nhắn Zalo/SMS.\n'
      'Chỉ dùng các thông tin sau, KHÔNG bịa thêm số tiền, ngày tháng, số tài '
      'khoản hay số điện thoại:\n${facts.map((f) => '- $f').join('\n')}\n'
      'Chỉ trả về nội dung tin nhắn, không giải thích thêm.';
}

/// Soạn tin bằng AI. Kết quả để người dùng SỬA rồi tự gửi; app không tự gửi.
class MessageComposerService {
  final GeminiClient client;
  final AiConfigService config;

  MessageComposerService({required this.client, required this.config});

  Future<String> compose(
      MessageScenario scenario, MessageTone tone, MessageContext ctx) async {
    final key = await config.getApiKey();
    if (key == null) {
      throw GeminiException(GeminiErrorKind.notConfigured,
          'Chưa nhập API key. Vào Cài đặt > Trợ lý AI để nhập.');
    }
    final text = await client.generateText(
      apiKey: key,
      models: await config.getModels(),
      prompt: buildMessagePrompt(scenario, tone, ctx),
    );
    return text.trim();
  }
}
