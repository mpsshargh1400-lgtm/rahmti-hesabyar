import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_strings.dart';

class ProfileData {
  const ProfileData({
    this.name = 'کاربر نمونه',
    this.phone = '09121234567',
    this.business = AppStrings.demoBusiness,
  });

  final String name;
  final String phone;
  final String business;
}

/// اطلاعات پروفایل؛ ذخیره محلی با SharedPreferences
class ProfileNotifier extends AsyncNotifier<ProfileData> {
  static const _kName = 'profile_name';
  static const _kPhone = 'profile_phone';
  static const _kBusiness = 'profile_business';

  @override
  Future<ProfileData> build() async {
    final prefs = await SharedPreferences.getInstance();
    return ProfileData(
      name: prefs.getString(_kName) ?? 'کاربر نمونه',
      phone: prefs.getString(_kPhone) ?? '09121234567',
      business: prefs.getString(_kBusiness) ?? AppStrings.demoBusiness,
    );
  }

  Future<void> saveProfile({
    required String name,
    required String phone,
    required String business,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kName, name);
    await prefs.setString(_kPhone, phone);
    await prefs.setString(_kBusiness, business);
    state = AsyncData(ProfileData(name: name, phone: phone, business: business));
  }
}

final profileProvider =
    AsyncNotifierProvider<ProfileNotifier, ProfileData>(ProfileNotifier.new);
