import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/clock.dart';
import '../models/cooking_session.dart';

class CookingSessionRepository {
  CookingSessionRepository(this._prefs, this._clock);

  static const String prefsKey = 'cooking_session';
  static const Duration maxAge = Duration(hours: 12);

  final SharedPreferences _prefs;
  final Clock _clock;

  Future<void> save({
    required String recipeId,
    required int stepIndex,
    required int servings,
  }) {
    final session = CookingSession(
      recipeId: recipeId,
      stepIndex: stepIndex,
      servings: servings,
      updatedAtMs: _clock.nowMs(),
    );
    return _prefs.setString(prefsKey, jsonEncode(session.toJson()));
  }

  /// null nếu chưa có, dữ liệu hỏng, hoặc đã quá 12 giờ.
  CookingSession? load() {
    final raw = _prefs.getString(prefsKey);
    if (raw == null) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    final session = CookingSession.tryParse(decoded);
    if (session == null) return null;
    final age = _clock.nowMs() - session.updatedAtMs;
    if (age < 0 || age >= maxAge.inMilliseconds) return null;
    return session;
  }

  Future<void> clear() => _prefs.remove(prefsKey);
}
