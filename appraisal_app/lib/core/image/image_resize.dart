import 'dart:math' as math;

/// Kích thước sau khi thu cạnh dài về tối đa [maxSide], giữ tỉ lệ.
/// Mỗi cạnh luôn ≥ 1 để ảnh siêu dẹt (ví dụ 10000×1) không bị co về 0 px.
({int width, int height}) fitWithin(int width, int height, int maxSide) {
  final longSide = math.max(width, height);
  if (longSide <= maxSide || longSide <= 0) {
    return (width: width, height: height);
  }
  final scale = maxSide / longSide;
  return (
    width: math.max(1, (width * scale).round()),
    height: math.max(1, (height * scale).round()),
  );
}
