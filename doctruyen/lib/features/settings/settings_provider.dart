import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/data_providers.dart';
import '../../domain/models/reading_settings.dart';
import '../../domain/reader/auto_scroll_logic.dart';

class SettingsNotifier extends Notifier<ReadingSettings> {
  late SharedPreferences _prefs;

  @override
  ReadingSettings build() {
    _prefs = ref.watch(sharedPreferencesProvider);
    const d = ReadingSettings();
    return ReadingSettings(
      fontSize: _prefs.getDouble('fontSize') ?? d.fontSize,
      font: ReaderFont.values.firstWhere(
        (f) => f.name == _prefs.getString('font'),
        orElse: () => d.font,
      ),
      lineHeight: _prefs.getDouble('lineHeight') ?? d.lineHeight,
      margin: _prefs.getDouble('margin') ?? d.margin,
      theme: ReaderThemeId.values.firstWhere(
        (t) => t.name == _prefs.getString('theme'),
        orElse: () => d.theme,
      ),
      keepScreenOn: _prefs.getBool('keepScreenOn') ?? d.keepScreenOn,
      pageMode: _prefs.getBool('pageMode') ?? d.pageMode,
      autoScrollSpeed: AutoScrollLogic.clampSpeed(
        _prefs.getDouble('autoScrollSpeed') ?? d.autoScrollSpeed,
      ),
      ttsSpeed: _prefs.getDouble('ttsSpeed') ?? d.ttsSpeed,
      ttsPitch: _prefs.getDouble('ttsPitch') ?? d.ttsPitch,
      ttsVoiceName: _prefs.getString('ttsVoiceName'),
      ttsVoiceLocale: _prefs.getString('ttsVoiceLocale'),
      ttsEngine: _prefs.getString('ttsEngine'),
    );
  }

  void update(ReadingSettings s) {
    final speed = AutoScrollLogic.clampSpeed(s.autoScrollSpeed);
    final normalized = speed == s.autoScrollSpeed
        ? s
        : s.copyWith(autoScrollSpeed: speed);
    state = normalized;
    _prefs.setDouble('fontSize', normalized.fontSize);
    _prefs.setString('font', normalized.font.name);
    _prefs.setDouble('lineHeight', normalized.lineHeight);
    _prefs.setDouble('margin', normalized.margin);
    _prefs.setString('theme', normalized.theme.name);
    _prefs.setBool('keepScreenOn', normalized.keepScreenOn);
    _prefs.setBool('pageMode', normalized.pageMode);
    _prefs.setDouble('autoScrollSpeed', speed);
    _prefs.setDouble('ttsSpeed', normalized.ttsSpeed);
    _prefs.setDouble('ttsPitch', normalized.ttsPitch);
    final vn = normalized.ttsVoiceName;
    if (vn != null) _prefs.setString('ttsVoiceName', vn);
    final vl = normalized.ttsVoiceLocale;
    if (vl != null) _prefs.setString('ttsVoiceLocale', vl);
    final en = normalized.ttsEngine;
    if (en != null) _prefs.setString('ttsEngine', en);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, ReadingSettings>(
  SettingsNotifier.new,
);
