import 'package:shared_preferences/shared_preferences.dart';

/// تنظیمات ساده برنامه (ذخیره محلی)
class SettingsService {
  SettingsService._();

  static final SettingsService instance = SettingsService._();

  static const String _kAllowNegative = 'allow_negative_balance';

  /// اجازه ثبت پرداخت/انتقال با مانده منفی (پیش‌فرض: خیر)
  Future<bool> allowNegativeBalance() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_kAllowNegative) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAllowNegativeBalance(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAllowNegative, value);
  }
}
