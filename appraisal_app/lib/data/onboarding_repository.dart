import 'package:shared_preferences/shared_preferences.dart';

/// Lưu cờ "đã đọc lưu ý" của màn giới thiệu.
class OnboardingRepository {
  OnboardingRepository(this._prefs);

  static const String _key = 'onboarding_accepted_v1';

  final SharedPreferences _prefs;

  bool get isAccepted => _prefs.getBool(_key) ?? false;

  Future<void> accept() => _prefs.setBool(_key, true);
}
