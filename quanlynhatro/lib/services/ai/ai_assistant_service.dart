import 'ai_config_service.dart';
import 'assistant_tools.dart';
import 'gemini_client.dart';

const String kAssistantSystemPrompt =
    'Bạn là trợ lý của chủ nhà trọ, trả lời bằng tiếng Việt, ngắn gọn, dễ hiểu. '
    'Mọi con số, tên phòng, tên khách, ngày tháng trong câu trả lời PHẢI lấy từ '
    'kết quả các hàm; tuyệt đối không bịa hay ước đoán. Cần dữ liệu thì gọi hàm '
    'phù hợp. Nếu hàm không trả đủ dữ liệu để trả lời (hoặc báo lỗi) thì nói rõ '
    'là chưa đủ dữ liệu. Số tiền ghi dạng 1.234.000đ. Bạn chỉ được đọc dữ liệu, '
    'không thể sửa, xóa hay gửi tin nhắn.';

/// Một câu trả lời của trợ lý.
class AssistantAnswer {
  final String text;
  final List<GeminiToolCall> calls;
  final String model;
  const AssistantAnswer(this.text, this.calls, this.model);
}

/// Hỏi đáp dữ liệu qua Gemini Function Calling. Lịch sử chỉ nằm trong bộ nhớ
/// của đối tượng này.
class AiAssistantService {
  final GeminiClient client;
  final AssistantTools tools;
  final AiConfigService config;

  final List<Map<String, dynamic>> _history = [];

  AiAssistantService(
      {required this.client, required this.tools, required this.config});

  /// Số lượt hội thoại đã lưu (để test).
  int get historyLength => _history.length;

  void clear() => _history.clear();

  /// Hỏi một câu. Lỗi -> ném [GeminiException] (tiếng Việt), lịch sử giữ nguyên.
  Future<AssistantAnswer> ask(String question) async {
    final key = await config.getApiKey();
    if (key == null) {
      throw GeminiException(GeminiErrorKind.notConfigured,
          'Chưa nhập API key. Vào Cài đặt > Trợ lý AI để nhập.');
    }
    final models = await config.getModels();
    final contents = <Map<String, dynamic>>[
      ..._history,
      {
        'role': 'user',
        'parts': [
          {'text': question}
        ]
      },
    ];
    final r = await client.generateWithTools(
      apiKey: key,
      models: models,
      systemPrompt: kAssistantSystemPrompt,
      contents: contents,
      functionDeclarations: assistantFunctionDeclarations,
      executor: tools.execute,
    );
    _history
      ..clear()
      ..addAll(r.contents);
    return AssistantAnswer(r.text, r.calls, r.model);
  }
}
