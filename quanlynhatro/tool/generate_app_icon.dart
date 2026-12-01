// ignore_for_file: avoid_print
import 'dart:io';
import 'package:image/image.dart' as img;

// Vẽ ở 4096 rồi thu nhỏ để khử răng cưa.
const S = 4096;
img.Color c(int hex, [int a = 255]) =>
    img.ColorRgba8((hex >> 16) & 255, (hex >> 8) & 255, hex & 255, a);

/// Hình chữ nhật bo góc tự vẽ (2 hình chữ nhật chéo + 4 hình tròn ở góc).
/// KHÔNG dùng `fillRect(radius:)`: với gói image 4.3.0 tham số này vẽ rỗng.
void rrect(img.Image im, int x1, int y1, int x2, int y2, int r, img.Color col) {
  if (r <= 0) {
    img.fillRect(im, x1: x1, y1: y1, x2: x2, y2: y2, color: col);
    return;
  }
  img.fillRect(im, x1: x1 + r, y1: y1, x2: x2 - r, y2: y2, color: col);
  img.fillRect(im, x1: x1, y1: y1 + r, x2: x2, y2: y2 - r, color: col);
  for (final p in [
    [x1 + r, y1 + r],
    [x2 - r, y1 + r],
    [x1 + r, y2 - r],
    [x2 - r, y2 - r],
  ]) {
    img.fillCircle(im, x: p[0], y: p[1], radius: r, color: col);
  }
}

void poly(img.Image im, List<List<num>> pts, img.Color col) => img.fillPolygon(im,
    vertices: [for (final p in pts) img.Point(p[0], p[1])], color: col);

/// Vẽ biểu tượng (nhà + xu) vào khung vuông [ox,oy,size].
void drawMark(img.Image im, double ox, double oy, double size) {
  double X(double f) => ox + f * size;
  double Y(double f) => oy + f * size;
  int xi(double f) => X(f).round();
  int yi(double f) => Y(f).round();
  final white = c(0xFFFFFF);
  final blue = c(0x1565C0);
  final blueDark = c(0x0D47A1);

  // Mái nhà (tam giác bo bằng cách chồng)
  poly(im, [[X(0.10), Y(0.42)], [X(0.50), Y(0.10)], [X(0.90), Y(0.42)]], white);
  // Ống khói
  rrect(im, xi(0.70), yi(0.16), xi(0.78), yi(0.36), 0, white);
  // Thân nhà
  rrect(im, xi(0.18), yi(0.38), xi(0.82), yi(0.88), (size * 0.03).round(), white);
  // Cửa sổ 2 tầng x 2 = các phòng
  for (final row in [0.46, 0.62]) {
    for (final col in [0.26, 0.62]) {
      rrect(im, xi(col), yi(row), xi(col + 0.12), yi(row + 0.11),
          (size * 0.015).round(), blue);
    }
  }
  // Cửa ra vào
  rrect(im, xi(0.44), yi(0.66), xi(0.56), yi(0.88), (size * 0.02).round(), blueDark);

  // Đồng xu góc phải dưới
  final cx = X(0.80), cy = Y(0.80), r = size * 0.17;
  img.fillCircle(im, x: cx.round(), y: cy.round(), radius: (r + size * 0.025).round(), color: white);
  img.fillCircle(im, x: cx.round(), y: cy.round(), radius: r.round(), color: c(0xFFA726));
  img.fillCircle(im, x: cx.round(), y: cy.round(), radius: (r * 0.78).round(), color: c(0xFB8C00));
  // Ký hiệu "đ" đơn giản: thân dọc + vòng tròn + gạch ngang
  final s = r * 0.55;
  img.fillCircle(im, x: (cx - s * 0.18).round(), y: (cy + s * 0.25).round(), radius: (s * 0.42).round(), color: white);
  img.fillCircle(im, x: (cx - s * 0.18).round(), y: (cy + s * 0.25).round(), radius: (s * 0.22).round(), color: c(0xFB8C00));
  rrect(im, (cx + s * 0.16).round(), (cy - s * 0.75).round(), (cx + s * 0.34).round(), (cy + s * 0.67).round(), 0, white);
  rrect(im, (cx - s * 0.05).round(), (cy - s * 0.52).round(), (cx + s * 0.58).round(), (cy - s * 0.38).round(), 0, white);
}

img.Image down(img.Image big, int size) =>
    img.copyResize(big, width: size, height: size, interpolation: img.Interpolation.average);

/// Sinh icon app: `dart run tool/generate_app_icon.dart assets/icon`
/// (đã duyệt 2026-12-01). Sau đó chạy `dart run flutter_launcher_icons`.
void main(List<String> a) {
  final out = a[0];
  // 1) Icon đầy đủ (legacy + Windows): nền bo góc gradient xanh
  final full = img.Image(width: S, height: S, numChannels: 4);
  final mask = img.Image(width: S, height: S, numChannels: 4);
  rrect(mask, 0, 0, S - 1, S - 1, (S * 0.22).round(), c(0xFFFFFF));
  for (var y = 0; y < S; y++) {
    final t = y / S;
    final r = (0x1E + (0x0D - 0x1E) * t).round(), g = (0x88 + (0x47 - 0x88) * t).round(), b = (0xE5 + (0xA1 - 0xE5) * t).round();
    for (var x = 0; x < S; x++) {
      if (mask.getPixel(x, y).a > 0) full.setPixelRgba(x, y, r, g, b, 255);
    }
  }
  drawMark(full, S * 0.14, S * 0.12, S * 0.72);
  File('$out/icon_full_1024.png').writeAsBytesSync(img.encodePng(down(full, 1024)));

  // 2) Adaptive foreground: nền trong suốt, biểu tượng trong vùng an toàn 66%
  final fg = img.Image(width: S, height: S, numChannels: 4);
  // flutter_launcher_icons tự thụt 16% mỗi cạnh (drawable chiếm 68%): vẽ
  // biểu tượng 85% khung để sau thụt còn ~58% icon (trong vùng an toàn 61%).
  drawMark(fg, S * 0.075, S * 0.05, S * 0.85);
  File('$out/icon_foreground_1024.png').writeAsBytesSync(img.encodePng(down(fg, 1024)));

  // 3) Ảnh xem trước: các cỡ thật trên launcher (192, 96, 48) cạnh nhau, nền xám
  final prev = img.Image(width: 1024 + 192 + 96 + 48 + 100, height: 1024, numChannels: 4);
  img.fill(prev, color: c(0xECEFF1));
  img.compositeImage(prev, down(full, 1024), dstX: 0, dstY: 0);
  var x = 1044;
  for (final sz in [192, 96, 48]) {
    img.compositeImage(prev, down(full, sz), dstX: x, dstY: 400);
    x += sz + 20;
  }
  File('$out/icon_preview.png').writeAsBytesSync(img.encodePng(prev));
  print('Đã ghi icon vào $out');
}
