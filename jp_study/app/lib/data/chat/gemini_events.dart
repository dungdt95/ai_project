import 'dart:convert';

import 'chat_models.dart';

/// `finishReason` mà Gemini dùng để báo bị chặn (không phải kết thúc bình thường).
const _blockedFinish = {'SAFETY', 'PROHIBITED_CONTENT', 'BLOCKLIST', 'SPII', 'IMAGE_SAFETY', 'RECITATION'};

/// Chuyển một payload `data:` của stream Gemini thành các mảnh [ChatDelta]. Không ném lỗi:
/// JSON hỏng/khác cấu trúc → [ChatError] với [ChatErrorCode.badResponse].
List<ChatDelta> parseGeminiPayload(String payload) {
  final Object? json;
  try {
    json = jsonDecode(payload);
  } on FormatException {
    return const [ChatError(ChatErrorCode.badResponse)];
  }
  if (json is! Map) return const [ChatError(ChatErrorCode.badResponse)];

  final err = json['error'];
  if (err is Map) return [errorFromGeminiBody(err['code'] is int ? err['code'] as int : null, json)];

  final feedback = json['promptFeedback'];
  if (feedback is Map && feedback['blockReason'] is String) {
    return [ChatBlocked(feedback['blockReason'] as String)];
  }

  final candidates = json['candidates'];
  if (candidates is! List || candidates.isEmpty || candidates.first is! Map) {
    // Chunk chỉ có usageMetadata (hợp lệ) hoặc rỗng: không có gì để phát.
    return json.containsKey('candidates') || json.containsKey('usageMetadata')
        ? const []
        : const [ChatError(ChatErrorCode.badResponse)];
  }
  final cand = candidates.first as Map;
  final out = <ChatDelta>[];
  final content = cand['content'];
  if (content is Map && content['parts'] is List) {
    final text = StringBuffer();
    for (final part in content['parts'] as List) {
      // Bỏ phần "suy nghĩ" (thought) của model nếu có.
      if (part is Map && part['thought'] != true && part['text'] is String) text.write(part['text'] as String);
    }
    if (text.isNotEmpty) out.add(ChatText(text.toString()));
  }
  final finish = cand['finishReason'];
  if (finish is String && finish.isNotEmpty && finish != 'FINISH_REASON_UNSPECIFIED') {
    out.add(_blockedFinish.contains(finish) ? ChatBlocked(finish) : ChatFinish(finish));
  }
  return out;
}

/// Ánh xạ lỗi theo mã HTTP và thân JSON `{"error":{"code","message","status"}}` (thân có thể hỏng/rỗng).
/// Không đưa `message` của server vào kết quả (tránh lọt nội dung lạ lên UI).
ChatError errorFromGeminiBody(int? httpStatus, Object? body) {
  String? status;
  String? message;
  var bodyMap = body;
  if (bodyMap is String) {
    try {
      bodyMap = jsonDecode(bodyMap);
    } on FormatException {
      bodyMap = null;
    }
  }
  var code = httpStatus;
  if (bodyMap is Map && bodyMap['error'] is Map) {
    final e = bodyMap['error'] as Map;
    status = e['status'] is String ? e['status'] as String : null;
    message = e['message'] is String ? e['message'] as String : null;
    if (e['code'] is int) code ??= e['code'] as int;
  }
  final invalidKey =
      status == 'API_KEY_INVALID' ||
      (message?.contains('API key not valid') ?? false) ||
      (message?.contains('API_KEY_INVALID') ?? false) ||
      (bodyMap is Map && jsonEncode(bodyMap).contains('API_KEY_INVALID'));
  final c = switch (code) {
    400 when invalidKey => ChatErrorCode.invalidKey,
    400 => ChatErrorCode.badRequest,
    401 || 403 => ChatErrorCode.invalidKey,
    404 => ChatErrorCode.modelNotFound,
    429 => ChatErrorCode.rateLimited,
    final n? when n >= 500 && n < 600 => ChatErrorCode.server,
    _ => status == 'RESOURCE_EXHAUSTED' ? ChatErrorCode.rateLimited : ChatErrorCode.other,
  };
  return ChatError(c, httpStatus: code);
}
