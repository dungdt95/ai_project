/// Chia sẻ qua share sheet; widget chỉ phụ thuộc interface này.
/// Bản thật (`SharePlusService`) được override trong main(), giống
/// `timerNotificationServiceProvider`, để test không phải nạp plugin.
abstract class ShareService {
  Future<void> shareText(String text, {String? subject});

  /// Chia sẻ một file văn bản (file sao lưu `.json`) tạo từ [content].
  Future<void> shareTextFile(
    String fileName,
    String content, {
    String? subject,
  });
}
