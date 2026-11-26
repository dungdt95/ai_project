import 'package:flutter/material.dart';

/// Font dự phòng cho chữ Nhật (Android có sẵn Noto Sans CJK; máy khác dùng font hệ thống).
const japaneseFontFallback = ['Noto Sans CJK JP', 'Noto Sans JP', 'Hiragino Sans', 'Yu Gothic UI', 'Meiryo'];

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFFB7312C), brightness: brightness); // đỏ Nhật Bản
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamilyFallback: japaneseFontFallback),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamilyFallback: japaneseFontFallback),
    appBarTheme: AppBarTheme(backgroundColor: scheme.surface, scrolledUnderElevation: 1),
    cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
  );
}
