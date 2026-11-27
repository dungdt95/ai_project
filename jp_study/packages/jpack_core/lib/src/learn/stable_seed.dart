/// Hạt giống tất định từ chuỗi (FNV-1a 32 bit). Không dùng `String.hashCode` vì Dart không đảm bảo giá trị ổn định
/// giữa các lần chạy; dùng cho mọi lựa chọn "ngẫu nhiên" phải tái lập được (DEV_RULES §8.6).
int stableSeed(String s) {
  var h = 0x811C9DC5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}
