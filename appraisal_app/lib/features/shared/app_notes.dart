import 'package:flutter/material.dart';

/// Các lưu ý ban đầu (dùng ở Giới thiệu và Cài đặt → Xem lại lưu ý).
class AppNote {
  const AppNote(this.icon, this.text);

  final IconData icon;
  final String text;
}

const List<AppNote> appNotes = [
  AppNote(
    Icons.info_outline,
    'Kết quả chỉ để tham khảo, không thay thế bác sĩ thú y, chuyên gia hay '
    'thẩm định viên.',
  ),
  AppNote(
    Icons.cloud_upload_outlined,
    'Khi bạn bấm phân tích, ảnh và câu trả lời được gửi tới Google Gemini bằng '
    'API key của bạn. Ảnh gửi đi đã bỏ thông tin vị trí.',
  ),
  AppNote(
    Icons.lock_outline,
    'Hồ sơ và ảnh lưu trên máy bạn. Xem và xoá chúng bất cứ lúc nào.',
  ),
];
