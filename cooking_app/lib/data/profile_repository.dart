import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/family_profile.dart';

/// Hồ sơ gia đình trong shared_preferences (JSON). Dữ liệu hỏng → hồ sơ mặc định.
class ProfileRepository {
  ProfileRepository(this._prefs);

  static const String prefsKey = 'family_profile';

  final SharedPreferences _prefs;

  FamilyProfile load() {
    final raw = _prefs.getString(prefsKey);
    if (raw == null) return const FamilyProfile();
    try {
      return FamilyProfile.fromJson(jsonDecode(raw));
    } on FormatException {
      return const FamilyProfile();
    }
  }

  Future<void> save(FamilyProfile profile) =>
      _prefs.setString(prefsKey, jsonEncode(profile.toJson()));
}
