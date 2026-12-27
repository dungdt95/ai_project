import '../../domain/models/quiz_models.dart';

/// Dữ liệu truyền từ màn chơi sang màn kết quả (qua `extra` của go_router).
class ResultArgs {
  const ResultArgs({
    required this.result,
    this.newSticker,
    this.saveFailed = false,
  });

  final QuizResult result;

  /// Đường dẫn sticker vừa mở khóa (tương đối trong chủ đề), null nếu đã đủ.
  final String? newSticker;

  /// Không lưu được tiến độ (vẫn cho bé xem kết quả).
  final bool saveFailed;
}
