import 'chat_models.dart';

/// Thông báo tiếng Việt cho từng mã lỗi (kế hoạch §1.5). Không bao giờ chứa key hay nội dung do server trả.
String chatErrorMessage(ChatErrorCode code, {String? model, int? httpStatus, String? detail}) {
  final base = _baseMessage(code, model: model, httpStatus: httpStatus);
  // Chi tiết kỹ thuật để người dùng báo lại khi chẩn đoán (mã HTTP / loại lỗi), không bao giờ có key.
  final tech = [if (httpStatus != null) 'HTTP $httpStatus', if (detail != null && detail.isNotEmpty) detail];
  return tech.isEmpty ? base : '$base\n(Chi tiết: ${tech.join(', ')})';
}

/// Lỗi từ [ChatError] kèm chi tiết.
String chatErrorText(ChatError e, {String? model}) =>
    chatErrorMessage(e.code, model: model, httpStatus: e.httpStatus, detail: e.detail);

String _baseMessage(ChatErrorCode code, {String? model, int? httpStatus}) => switch (code) {
  ChatErrorCode.noKey => 'Chưa có API key. Hãy nhập API key Gemini trong Cài đặt > AI Sensei.',
  ChatErrorCode.invalidKey => 'API key không hợp lệ hoặc chưa bật Gemini API.',
  ChatErrorCode.modelNotFound =>
    'Model ${model == null || model.isEmpty ? '' : '"$model" '}không tồn tại hoặc đã ngừng — đổi model trong Cài đặt.',
  ChatErrorCode.rateLimited => 'Đã hết hạn mức miễn phí tạm thời, thử lại sau ít phút.',
  ChatErrorCode.server => 'Máy chủ Gemini đang lỗi hoặc quá tải. Thử lại sau ít phút, hoặc đổi sang model gemini-3.5-flash-lite trong Cài đặt.',
  ChatErrorCode.timeout => 'Quá 30 giây không nhận được phản hồi từ Sensei. Kiểm tra mạng rồi thử lại.',
  ChatErrorCode.network => 'Không kết nối được tới Sensei. Kiểm tra mạng, VPN hoặc DNS riêng (Private DNS) của máy.',
  ChatErrorCode.badRequest => 'Yêu cầu bị từ chối (400). Thử đổi model hoặc tắt "Gửi ngữ cảnh học".',
  ChatErrorCode.badResponse => 'Sensei trả về dữ liệu không đọc được. Hãy thử lại.',
  ChatErrorCode.other => 'Có lỗi không xác định khi gọi Sensei. Hãy thử lại.',
};

/// Thông báo khi model từ chối trả lời (bị chặn an toàn).
const chatBlockedMessage = 'Sensei không trả lời được câu này.';

/// Ghi chú khi model chính quá tải và lượt này đã tự chuyển sang model dự phòng (không gửi lên API).
String chatFallbackNote(String from, String to) =>
    'Model $from đang quá tải hoặc phản hồi quá chậm, lượt này Sensei trả lời bằng $to.';

/// Ghi chú khi Gemini dừng vì `MAX_TOKENS` (không gửi lên API).
const chatTruncatedNote = 'Câu trả lời bị cắt vì quá dài. Bấm "Thử lại" hoặc hỏi "Tiếp tục" để Sensei nói nốt.';

/// Lỗi mà đề xuất chuyển sang Bot đố offline là hợp lý (mất mạng/máy chủ lỗi/chưa có key).
bool suggestsOffline(ChatErrorCode code) =>
    code == ChatErrorCode.network ||
    code == ChatErrorCode.timeout ||
    code == ChatErrorCode.server ||
    code == ChatErrorCode.noKey;
