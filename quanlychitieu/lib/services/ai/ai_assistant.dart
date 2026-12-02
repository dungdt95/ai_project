import 'package:flutter/foundation.dart';
import '../../core/utils/formatters.dart';
import 'ai_client.dart';
import 'ai_tools.dart';

/// Hỏi đáp có gọi hàm. Lịch sử chỉ giữ trong bộ nhớ của đối tượng này.
class AiAssistant {
  /// Số vòng gọi hàm tối đa cho mỗi câu hỏi.
  static const maxToolRounds = 5;
  static const limitReply =
      'Mình cần tra cứu quá nhiều bước để trả lời câu này. Bạn thử hỏi cụ thể hơn '
      '(ví dụ chỉ một tháng hoặc một danh mục) nhé.';

  final AiClient _client;
  final AiTools _tools;
  final DateTime Function() _now;
  final List<AiMessage> _history = [];

  AiAssistant(this._client, this._tools, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  int get historyLength => _history.length;

  String get _system => 'Bạn là trợ lý tài chính cá nhân trong ứng dụng quản lý thu chi, trả lời '
      'bằng tiếng Việt, ngắn gọn, số tiền ghi theo đồng. Hôm nay là ${toIso(_now())}. '
      'Chỉ dùng các hàm được cung cấp để lấy số liệu, không bịa số. '
      'Nếu thiếu dữ liệu thì nói rõ.';

  Future<String> ask(String question) async {
    final checkpoint = _history.length;
    _history.add(AiMessage.user(question));
    try {
      var rounds = 0;
      while (true) {
        final reply = await _client.chat(_history,
            systemInstruction: _system, tools: AiTools.declarations);
        if (reply.calls.isEmpty) {
          final text = (reply.text ?? '').trim();
          final answer = text.isEmpty ? 'Mình chưa có câu trả lời cho câu này.' : text;
          _history.add(AiMessage.model(text: answer));
          return answer;
        }
        if (rounds >= maxToolRounds) {
          _history.add(const AiMessage.model(text: limitReply));
          return limitReply;
        }
        rounds++;
        _history.add(AiMessage.model(text: reply.text, calls: reply.calls, raw: reply.raw));
        final results = <AiToolResult>[];
        for (final call in reply.calls) {
          results.add(AiToolResult(call.name, await _run(call)));
        }
        _history.add(AiMessage.tool(results));
      }
    } catch (_) {
      // Giữ lịch sử hợp lệ: bỏ phần dở dang của câu hỏi lỗi.
      _history.removeRange(checkpoint, _history.length);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _run(AiToolCall call) async {
    try {
      return await _tools.call(call.name, call.args);
    } on AiToolArgException catch (e) {
      return {'error': e.message};
    } catch (e) {
      debugPrint('Hàm AI lỗi: ${e.runtimeType}');
      return {'error': 'Không lấy được dữ liệu'};
    }
  }

  void clear() => _history.clear();
}
