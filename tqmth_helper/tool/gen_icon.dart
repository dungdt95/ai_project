// Sinh ảnh nguồn cho icon ứng dụng Trợ Lý TQMĐTH (khiên son đỏ + ấn vàng kim Tam Quốc).
// Chạy: dart run tool/gen_icon.dart  → rồi: dart run flutter_launcher_icons
import 'dart:io';
import 'dart:math' as math;
import 'package:image/image.dart' as img;

const _size = 1024;

img.Color _rgb(int hex, [int a = 255]) =>
    img.ColorRgba8((hex >> 16) & 0xFF, (hex >> 8) & 0xFF, hex & 0xFF, a);

bool _inRoundRect(int x, int y, int x1, int y1, int x2, int y2, int r) {
  if (x < x1 || x > x2 || y < y1 || y > y2) return false;
  final cx = x < x1 + r ? x1 + r : (x > x2 - r ? x2 - r : x);
  final cy = y < y1 + r ? y1 + r : (y > y2 - r ? y2 - r : y);
  final dx = x - cx;
  final dy = y - cy;
  return dx * dx + dy * dy <= r * r;
}

void _fillRoundRect(
  img.Image im,
  int x1,
  int y1,
  int x2,
  int y2,
  int r,
  img.Color c,
) {
  for (var y = y1; y <= y2; y++) {
    for (var x = x1; x <= x2; x++) {
      if (_inRoundRect(x, y, x1, y1, x2, y2, r)) im.setPixel(x, y, c);
    }
  }
}

/// Nền gradient đỏ son đậm (chủ đề chiến trận Tam Quốc).
img.Image _background({int cornerRadius = 0}) {
  final im = img.Image(width: _size, height: _size, numChannels: 4);
  const top = 0xB91C1C;
  const bottom = 0x450A0A;
  for (var y = 0; y < _size; y++) {
    final t = y / (_size - 1);
    int mix(int shift) {
      final a = (top >> shift) & 0xFF;
      final b = (bottom >> shift) & 0xFF;
      return (a + (b - a) * t).round();
    }

    final c = img.ColorRgba8(mix(16), mix(8), mix(0), 255);
    for (var x = 0; x < _size; x++) {
      im.setPixel(x, y, c);
    }
  }
  if (cornerRadius == 0) return im;
  for (var y = 0; y < _size; y++) {
    for (var x = 0; x < _size; x++) {
      if (!_inRoundRect(x, y, 0, 0, _size - 1, _size - 1, cornerRadius)) {
        im.setPixel(x, y, img.ColorRgba8(0, 0, 0, 0));
      }
    }
  }
  return im;
}

/// Vẽ vòng tròn viền vàng + biểu tượng khiên chiến thuật & ngôi sao 3 cánh (Tam Quốc).
img.Image _foreground() {
  final im = img.Image(width: _size, height: _size, numChannels: 4);
  const cx = 512;
  const cy = 512;

  // Vòng tròn ấn vàng bên ngoài (trong vùng an toàn bán kính ~295px)
  img.fillCircle(im,
      x: cx, y: cy, radius: 285, color: _rgb(0xD97706), antialias: true);
  img.fillCircle(im,
      x: cx, y: cy, radius: 262, color: _rgb(0xF59E0B), antialias: true);
  img.fillCircle(im,
      x: cx, y: cy, radius: 236, color: _rgb(0x7F1D1D), antialias: true);

  // Khiên chiến thuật ở trung tâm
  _fillRoundRect(im, 372, 345, 652, 575, 42, _rgb(0xFCD34D));
  _fillRoundRect(im, 392, 365, 632, 555, 32, _rgb(0x991B1B));

  // Mũi nhọn dưới khiên
  for (var y = 550; y <= 690; y++) {
    final progress = (y - 550) / 140.0;
    final halfW = ((1.0 - progress) * 140).round();
    for (var x = cx - halfW; x <= cx + halfW; x++) {
      final isBorder =
          (x <= cx - halfW + 18) || (x >= cx + halfW - 18) || (y >= 672);
      im.setPixel(x, y, isBorder ? _rgb(0xFCD34D) : _rgb(0x991B1B));
    }
  }

  // Biểu tượng chữ "MƯU" hình học: 3 trụ tam quốc + thanh ngang vàng sáng
  _fillRoundRect(im, 425, 410, 599, 438, 12, _rgb(0xFEF3C7));
  _fillRoundRect(im, 440, 448, 468, 565, 10, _rgb(0xFCD34D));
  _fillRoundRect(im, 498, 438, 526, 610, 10, _rgb(0xFEF3C7));
  _fillRoundRect(im, 556, 448, 584, 565, 10, _rgb(0xFCD34D));

  // 3 chấm sao vàng tượng trưng 3 thế lực Ngụy - Thục - Ngô
  for (var i = 0; i < 3; i++) {
    final angle = -math.pi / 2 + i * (2 * math.pi / 3);
    final sx = cx + (248 * math.cos(angle)).round();
    final sy = cy + (248 * math.sin(angle)).round();
    img.fillCircle(im,
        x: sx, y: sy, radius: 18, color: _rgb(0xFEF3C7), antialias: true);
  }

  return im;
}

void main() {
  final dir = Directory('assets/icon')..createSync(recursive: true);
  final fg = _foreground();
  File('${dir.path}/icon_foreground.png').writeAsBytesSync(img.encodePng(fg));
  File('${dir.path}/icon_background.png')
      .writeAsBytesSync(img.encodePng(_background()));
  final legacy = _background(cornerRadius: 220);
  img.compositeImage(legacy, fg);
  File('${dir.path}/icon.png').writeAsBytesSync(img.encodePng(legacy));
  stdout
      .writeln('Đã tạo assets/icon/{icon,icon_foreground,icon_background}.png');
}
