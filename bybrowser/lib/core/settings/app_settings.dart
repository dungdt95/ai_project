import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cài đặt người dùng (giao diện, cỡ chữ trình soạn thảo), lưu SharedPreferences.
class AppSettings extends ChangeNotifier {
  AppSettings() {
    _instance = this;
  }

  static AppSettings? _instance;

  /// Instance dùng chung (tạo trong `main`); khi test chưa có thì tạo mặc định.
  static AppSettings get instance => _instance ??= AppSettings();

  static const _keyTheme = 'theme_mode';
  static const _keyEditorFont = 'editor_font_size';

  static const double minEditorFont = 10;
  static const double maxEditorFont = 28;
  static const double defaultEditorFont = 14;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  double _editorFontSize = defaultEditorFont;
  double get editorFontSize => _editorFontSize;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_keyTheme);
    _themeMode = ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
    _editorFontSize = (prefs.getDouble(_keyEditorFont) ?? defaultEditorFont)
        .clamp(minEditorFont, maxEditorFont);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTheme, mode.name);
  }

  Future<void> setEditorFontSize(double size) async {
    final v = size.clamp(minEditorFont, maxEditorFont).toDouble();
    if (v == _editorFontSize) return;
    _editorFontSize = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyEditorFont, v);
  }
}

String themeModeLabel(ThemeMode m) => switch (m) {
      ThemeMode.system => 'Theo hệ thống',
      ThemeMode.light => 'Sáng',
      ThemeMode.dark => 'Tối',
    };
