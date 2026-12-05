/// Miễn trừ trách nhiệm cố định cho mọi màn kết quả và báo cáo (DEV_RULES §4.4).
const String baseDisclaimer =
    'Kết quả do AI tạo từ ảnh và thông tin bạn cung cấp, chỉ mang tính tham '
    'khảo và có thể sai.';

/// Các dòng miễn trừ theo danh mục: cây thêm cảnh báo ăn/uống/làm thuốc, động vật thêm thú y.
List<String> disclaimerLines(String categoryId) => [
  baseDisclaimer,
  if (categoryId == 'plant')
    'Không dùng kết quả để quyết định ăn, uống hay làm thuốc.',
  if (categoryId == 'animal') 'Kết quả không thay thế bác sĩ thú y; hãy đưa con vật đến thú y khi có dấu hiệu bất thường.',
];

/// Banner an toàn dùng chung cho màn Kết quả và báo cáo PDF.
const String urgentBannerTitle = 'Cần xử lý khẩn cấp';
const String urgentBannerMessage =
    'Có dấu hiệu nghiêm trọng. Hãy liên hệ chuyên gia hoặc bác sĩ '
    'thú y ngay thay vì chờ theo dõi thêm.';
const String dangerousBannerTitle = 'Có thể nguy hiểm';
const String dangerousBannerMessage =
    'Đối tượng này có thể độc hoặc gây hại. Tránh chạm, nhai hay ăn; '
    'giữ xa trẻ em và vật nuôi.';
