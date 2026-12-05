// Sinh icon launcher Android (không thuộc app, không import Flutter).
// Chạy: dart run tool/gen_icon.dart
// Thiết kế: kính lúp trắng có dấu tích bên trong, nền xanh lá (màu seed của app).
import 'dart:io';

import 'package:image/image.dart' as img;

const _bgTop = (0x2E, 0x7D, 0x32); // xanh lá đậm (seed)
const _bgBottom = (0x66, 0xBB, 0x6A); // xanh lá sáng
const _ss = 4; // siêu lấy mẫu để viền mịn

/// Vẽ biểu tượng (kính lúp + dấu tích) lên [c] trong vùng vuông cạnh [size],
/// tâm ở giữa, chiếm tỉ lệ [scale] của cạnh.
void _drawGlyph(img.Image c, int size, double scale) {
  final white = img.ColorRgba8(255, 255, 255, 255);
  final s = size * scale; // cạnh vùng biểu tượng
  final ox = (size - s) / 2, oy = (size - s) / 2;
  double x(double f) => ox + f * s;
  double y(double f) => oy + f * s;

  // Vòng kính: tâm (0.42, 0.42), bán kính ngoài 0.30, độ dày 0.085.
  final cx = x(0.42), cy = y(0.42);
  final rOut = 0.30 * s, rIn = (0.30 - 0.085) * s;
  for (var py = (cy - rOut).floor(); py <= (cy + rOut).ceil(); py++) {
    for (var px = (cx - rOut).floor(); px <= (cx + rOut).ceil(); px++) {
      final d2 = (px - cx) * (px - cx) + (py - cy) * (py - cy);
      if (d2 <= rOut * rOut && d2 >= rIn * rIn) c.setPixel(px, py, white);
    }
  }

  // Tay cầm: đoạn thẳng dày, đầu tròn, từ mép vòng ra góc dưới phải.
  void thickLine(double x1, double y1, double x2, double y2, double w) {
    final steps = ((x2 - x1).abs() + (y2 - y1).abs()).ceil();
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      img.fillCircle(
        c,
        x: (x1 + (x2 - x1) * t).round(),
        y: (y1 + (y2 - y1) * t).round(),
        radius: (w / 2).round(),
        color: white,
      );
    }
  }

  thickLine(x(0.64), y(0.64), x(0.86), y(0.86), 0.13 * s);

  // Dấu tích trong lòng kính.
  thickLine(x(0.30), y(0.43), x(0.39), y(0.52), 0.065 * s);
  thickLine(x(0.39), y(0.52), x(0.56), y(0.33), 0.065 * s);
}

img.Image _background(int size) {
  final c = img.Image(width: size, height: size, numChannels: 4);
  for (var py = 0; py < size; py++) {
    final t = py / (size - 1);
    final r = (_bgTop.$1 + (_bgBottom.$1 - _bgTop.$1) * t).round();
    final g = (_bgTop.$2 + (_bgBottom.$2 - _bgTop.$2) * t).round();
    final b = (_bgTop.$3 + (_bgBottom.$3 - _bgTop.$3) * t).round();
    for (var px = 0; px < size; px++) {
      c.setPixelRgba(px, py, r, g, b, 255);
    }
  }
  return c;
}

img.Image _render(
  int size, {
  required bool withBackground,
  required double scale,
}) {
  final big = size * _ss;
  final c = withBackground
      ? _background(big)
      : img.Image(width: big, height: big, numChannels: 4);
  if (scale > 0) _drawGlyph(c, big, scale);
  return img.copyResize(
    c,
    width: size,
    height: size,
    interpolation: img.Interpolation.average,
  );
}

void _write(String path, img.Image image) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(image));
  stdout.writeln('Đã ghi $path');
}

void main() {
  const res = 'android/app/src/main/res';
  // Icon thường (Android < 8): 48dp.
  const legacy = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  // Adaptive foreground: 108dp, nội dung nằm trong vùng an toàn 66dp (~0.61).
  const adaptive = {
    'mdpi': 108,
    'hdpi': 162,
    'xhdpi': 216,
    'xxhdpi': 324,
    'xxxhdpi': 432,
  };

  legacy.forEach((d, px) {
    _write(
      '$res/mipmap-$d/ic_launcher.png',
      _render(px, withBackground: true, scale: 0.78),
    );
  });
  adaptive.forEach((d, px) {
    _write(
      '$res/mipmap-$d/ic_launcher_foreground.png',
      _render(px, withBackground: false, scale: 0.56),
    );
    _write(
      '$res/mipmap-$d/ic_launcher_background.png',
      _render(px, withBackground: true, scale: 0),
    );
  });
  _write(
    'assets/icon/app_icon_1024.png',
    _render(1024, withBackground: true, scale: 0.78),
  );

  File('$res/mipmap-anydpi-v26/ic_launcher.xml')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''');
  stdout.writeln('Đã ghi $res/mipmap-anydpi-v26/ic_launcher.xml');
}
