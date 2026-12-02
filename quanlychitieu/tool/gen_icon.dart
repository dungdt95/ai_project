// Sinh ảnh nguồn cho icon ứng dụng (ví + đồng xu trên nền xanh).
// Chạy: dart run tool/gen_icon.dart  → rồi: dart run flutter_launcher_icons
import 'dart:io';
import 'package:image/image.dart' as img;

const _size = 1024;

img.Color _rgb(int hex, [int a = 255]) =>
    img.ColorRgba8((hex >> 16) & 0xFF, (hex >> 8) & 0xFF, hex & 0xFF, a);

/// Điểm (x, y) có nằm trong hình chữ nhật bo góc không.
bool _inRoundRect(int x, int y, int x1, int y1, int x2, int y2, int r) {
  if (x < x1 || x > x2 || y < y1 || y > y2) return false;
  final cx = x < x1 + r ? x1 + r : (x > x2 - r ? x2 - r : x);
  final cy = y < y1 + r ? y1 + r : (y > y2 - r ? y2 - r : y);
  final dx = x - cx, dy = y - cy;
  return dx * dx + dy * dy <= r * r;
}

/// `img.fillRect(radius:)` không tô được phần thân nên tự tô từng điểm.
void _fillRoundRect(img.Image im, int x1, int y1, int x2, int y2, int r, img.Color c) {
  for (var y = y1; y <= y2; y++) {
    for (var x = x1; x <= x2; x++) {
      if (_inRoundRect(x, y, x1, y1, x2, y2, r)) im.setPixel(x, y, c);
    }
  }
}

/// Nền gradient dọc xanh lá. [cornerRadius] > 0 → bo góc (icon legacy, Android < 8).
img.Image _background({int cornerRadius = 0}) {
  final im = img.Image(width: _size, height: _size, numChannels: 4);
  const top = 0x10B981, bottom = 0x047857;
  for (var y = 0; y < _size; y++) {
    final t = y / (_size - 1);
    int mix(int shift) {
      final a = (top >> shift) & 0xFF, b = (bottom >> shift) & 0xFF;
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

void _coin(img.Image im, int cx, int cy, int r) {
  img.fillCircle(im, x: cx, y: cy, radius: r, color: _rgb(0xD97706), antialias: true);
  img.fillCircle(im, x: cx, y: cy, radius: (r * 0.86).round(), color: _rgb(0xF59E0B), antialias: true);
  img.fillCircle(im, x: cx, y: cy, radius: (r * 0.62).round(), color: _rgb(0xFCD34D), antialias: true);
  // Vệt sáng
  img.fillCircle(im,
      x: cx - (r * 0.3).round(), y: cy - (r * 0.3).round(), radius: (r * 0.14).round(),
      color: _rgb(0xFFFFFF, 200), antialias: true);
}

/// Hình ví + 2 đồng xu, nằm gọn trong vùng an toàn của adaptive icon (bán kính ~300px).
img.Image _foreground() {
  final im = img.Image(width: _size, height: _size, numChannels: 4);
  _coin(im, 575, 365, 80);
  _coin(im, 430, 395, 95);
  // Thân ví
  _fillRoundRect(im, 300, 440, 724, 705, 48, _rgb(0xFFFFFF));
  img.fillRect(im, x1: 300, y1: 478, x2: 724, y2: 494, color: _rgb(0xD1FAE5));
  // Ngăn khóa bên phải
  _fillRoundRect(im, 610, 535, 760, 625, 30, _rgb(0xA7F3D0));
  img.fillCircle(im, x: 655, y: 580, radius: 17, color: _rgb(0x047857), antialias: true);
  return im;
}

void main() {
  final dir = Directory('assets/icon')..createSync(recursive: true);
  final fg = _foreground();
  File('${dir.path}/icon_foreground.png').writeAsBytesSync(img.encodePng(fg));
  File('${dir.path}/icon_background.png').writeAsBytesSync(img.encodePng(_background()));
  final legacy = _background(cornerRadius: 220);
  img.compositeImage(legacy, fg);
  File('${dir.path}/icon.png').writeAsBytesSync(img.encodePng(legacy));
  stdout.writeln('Đã tạo assets/icon/{icon,icon_foreground,icon_background}.png');
}
