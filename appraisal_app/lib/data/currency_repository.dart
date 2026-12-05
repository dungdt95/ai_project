import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/money_format.dart';

/// Tiền tệ hiển thị cho giá (Cài đặt: VND/USD, mặc định VND).
class CurrencyRepository {
  CurrencyRepository(this._prefs);

  static const String prefsKey = 'currency_v1';

  final SharedPreferences _prefs;

  /// Giá trị lạ/thiếu → mặc định.
  String load() => normalizeCurrency(_prefs.getString(prefsKey));

  Future<void> save(String currency) =>
      _prefs.setString(prefsKey, normalizeCurrency(currency));
}
