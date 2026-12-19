import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/app_database.dart';

/// مجوزهای عملیاتی (بند ۶) — کنترل در لایه منطق، نه فقط مخفی‌کردن دکمه
enum Permission {
  viewReports,
  manageProducts,
  manageInventory,
  recordPurchase,
  recordSale,
  recordReceipt,
  recordPayment,
  viewFinancials,
  cancelInvoices,
  manageUsers,
  backup,
  restoreBackup,
}

extension PermissionX on Permission {
  String get label => switch (this) {
        Permission.viewReports => 'مشاهده گزارش‌ها',
        Permission.manageProducts => 'ثبت و ویرایش کالا',
        Permission.manageInventory => 'ثبت ورود و خروج انبار',
        Permission.recordPurchase => 'ثبت خرید',
        Permission.recordSale => 'ثبت فروش',
        Permission.recordReceipt => 'ثبت دریافت',
        Permission.recordPayment => 'ثبت پرداخت',
        Permission.viewFinancials => 'مشاهده اطلاعات مالی',
        Permission.cancelInvoices => 'لغو/ابطال فاکتور',
        Permission.manageUsers => 'مدیریت کاربران',
        Permission.backup => 'پشتیبان‌گیری',
        Permission.restoreBackup => 'بازیابی اطلاعات',
      };
}

/// نقش‌های پیشنهادی (بند ۶) — کدها با ستون role جدول app_users هم‌خوان‌اند
enum AppRole { admin, salesManager, warehouseKeeper, accountant, viewer }

extension AppRoleX on AppRole {
  String get code => switch (this) {
        AppRole.admin => 'admin',
        AppRole.salesManager => 'sales',
        AppRole.warehouseKeeper => 'warehouse',
        AppRole.accountant => 'accountant',
        AppRole.viewer => 'viewer',
      };

  String get label => switch (this) {
        AppRole.admin => 'مدیر اصلی',
        AppRole.salesManager => 'مدیر فروش',
        AppRole.warehouseKeeper => 'مسئول انبار',
        AppRole.accountant => 'حسابدار',
        AppRole.viewer => 'کاربر مشاهده‌گر',
      };

  String get description => switch (this) {
        AppRole.admin =>
          'دسترسی کامل به همه عملیات، تنظیمات، کاربران و بازیابی اطلاعات.',
        AppRole.salesManager =>
          'ثبت فروش و دریافت، مشاهده گزارش‌ها و اطلاعات مالی.',
        AppRole.warehouseKeeper =>
          'مدیریت کالاها و ثبت ورود و خروج انبار و مشاهده گزارش‌ها.',
        AppRole.accountant =>
          'ثبت دریافت و پرداخت، مشاهده اطلاعات مالی و گزارش‌ها و پشتیبان‌گیری.',
        AppRole.viewer => 'فقط مشاهده گزارش‌ها؛ هیچ تغییری ثبت نمی‌کند.',
      };

  Set<Permission> get permissions => switch (this) {
        AppRole.admin => Set<Permission>.from(Permission.values),
        AppRole.salesManager => const {
            Permission.viewReports,
            Permission.recordSale,
            Permission.recordReceipt,
            Permission.viewFinancials,
          },
        AppRole.warehouseKeeper => const {
            Permission.viewReports,
            Permission.manageProducts,
            Permission.manageInventory,
          },
        AppRole.accountant => const {
            Permission.viewReports,
            Permission.viewFinancials,
            Permission.recordReceipt,
            Permission.recordPayment,
            Permission.backup,
          },
        AppRole.viewer => const {Permission.viewReports},
      };

  static AppRole fromCode(String code) => switch (code) {
        'admin' => AppRole.admin,
        'sales' => AppRole.salesManager,
        'warehouse' => AppRole.warehouseKeeper,
        'accountant' => AppRole.accountant,
        'viewer' => AppRole.viewer,
        _ => AppRole.admin,
      };
}

/// خطای دسترسی با پیام فارسی
class PermissionDeniedException implements Exception {
  const PermissionDeniedException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// کنترل دسترسی عملیات حساس در لایه منطق.
/// نقش فعلی به‌صورت سراسری نگه‌داری می‌شود تا مخزن‌ها و سرویس‌ها
/// بدون تغییر سازنده بتوانند مجوز را کنترل کنند.
/// توجه (مستند در گزارش امنیت): احراز هویت واقعی مبتنی بر جدول app_users
/// آماده است (رمز هش‌شده) ولی صفحه ورود فعلی نمایشی است؛ نقش نشست،
/// کنترل عملیات حساس (فعلاً بازیابی اطلاعات) را در لایه منطق اعمال می‌کند.
class AccessControl {
  AccessControl._();

  static AppRole _currentRole = AppRole.admin;

  static AppRole get currentRole => _currentRole;

  static set currentRole(AppRole role) => _currentRole = role;

  static bool can(Permission permission) =>
      _currentRole.permissions.contains(permission);

  static void require(Permission permission) {
    if (!can(permission)) {
      throw PermissionDeniedException(
        'نقش فعلی «${_currentRole.label}» اجازه «${permission.label}» را ندارد.',
      );
    }
  }

  static void requireAny(Set<Permission> permissions) {
    if (permissions.any(can)) return;
    final labels = permissions.map((permission) => permission.label).join('، ');
    throw PermissionDeniedException(
      'نقش فعلی «${_currentRole.label}» اجازه هیچ‌یک از این عملیات را ندارد: $labels',
    );
  }

  /// هم‌گام‌سازی نقش کنترل دسترسی با کاربر واردشده (پس از ورود واقعی)
  static void syncFromUser(AppUser? user) {
    _currentRole =
        user == null ? AppRole.admin : AppRoleX.fromCode(user.role);
  }
}

/// نشست فعلی (نقش انتخابی) — ذخیره در SharedPreferences
class SessionController extends AsyncNotifier<AppRole> {
  static const _key = 'app_active_role';

  @override
  Future<AppRole> build() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key);
    final role =
        stored == null ? AppRole.admin : AppRoleX.fromCode(stored);
    AccessControl.currentRole = role;
    return role;
  }

  Future<void> setRole(AppRole role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, role.code);
    AccessControl.currentRole = role;
    state = AsyncData(role);
  }
}

final sessionRoleProvider =
    AsyncNotifierProvider<SessionController, AppRole>(SessionController.new);
