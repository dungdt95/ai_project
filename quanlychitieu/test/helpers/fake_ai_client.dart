import 'dart:typed_data';
import 'package:quanlychitieu/services/ai/ai_client.dart';

/// Client giả: trả lần lượt kết quả cấu hình sẵn, ghi lại các lần gọi. Không có mạng.
class FakeAiClient implements AiClient {
  final List<Object> jsonResults; // Map<String, dynamic> hoặc AiException
  final List<AiChatReply Function(List<AiMessage>)> chatScript;
  final AiChatReply Function(List<AiMessage>)? chatLoop;

  final jsonPrompts = <String>[];
  Uint8List? lastImage;
  var chatCalls = 0;

  FakeAiClient({this.jsonResults = const [], this.chatScript = const [], this.chatLoop});

  @override
  Future<Map<String, dynamic>> generateJson(
    String prompt,
    Map<String, dynamic> schema, {
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    jsonPrompts.add(prompt);
    lastImage = imageBytes;
    final r = jsonResults[(jsonPrompts.length - 1).clamp(0, jsonResults.length - 1)];
    if (r is AiException) throw r;
    return r as Map<String, dynamic>;
  }

  @override
  Future<AiChatReply> chat(
    List<AiMessage> history, {
    String? systemInstruction,
    List<AiToolDeclaration> tools = const [],
  }) async {
    final i = chatCalls++;
    if (i < chatScript.length) return chatScript[i](history);
    return chatLoop!(history);
  }
}
