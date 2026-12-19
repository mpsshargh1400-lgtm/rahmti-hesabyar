import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../../core/utils/persian_utils.dart';
import '../../data/database/app_database.dart';
import '../auth/access_control.dart';

/// نشست کاربر فعلی — برای انتساب رخدادهای حسابرسی به کاربر
/// (نسخه فعلی: تک‌کاربره روی دستگاه؛ پایه احراز هویت چندکاربره آماده است)
class SessionService {
  SessionService._();

  static AppUser? current;

  static void setCurrent(AppUser? user) {
    current = user;
    AccessControl.syncFromUser(user);
  }

  static void signIn(AppUser user) => setCurrent(user);

  static String? get currentName => current?.name;

  static void logout() => setCurrent(null);
}

/// خطاهای سرویس کاربران با پیام فارسی
class AuthServiceException implements Exception {
  const AuthServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// سرویس کاربران و ورود (بند ۵ و ۶ مرحله ۵)
/// - رمزها فقط به‌صورت هش sha256 با salt تصادفی ذخیره می‌شوند؛
///   هیچ رمز خامی در پایگاه داده یا کد قرار نمی‌گیرد.
/// - جدول app_users و کاربر «مدیر اصلی» با رمز پیش‌فرض ۱۲۳۴ ساخته می‌شود
///   (تغییر رمز پس از اولین ورود در مستندات الزامی شده است).
class AuthService {
  AuthService(this._db);

  final AppDatabase _db;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  static const List<String> knownRoles = [
    'admin',
    'sales',
    'warehouse',
    'accountant',
    'viewer',
  ];

  Stream<List<AppUser>> watchUsers() {
    return (_db.select(_db.appUsers)
          ..orderBy([(u) => OrderingTerm.asc(u.createdAt)]))
        .watch();
  }

  Future<List<AppUser>> listUsers() => _db.select(_db.appUsers).get();

  Future<AppUser?> byName(String name) async {
    final query = _db.select(_db.appUsers)
      ..where((u) => u.name.equals(name.trim()));
    return query.getSingleOrNull();
  }

  Future<AppUser?> byId(String id) async {
    final query = _db.select(_db.appUsers)..where((u) => u.id.equals(id));
    return query.getSingleOrNull();
  }

  /// بررسی رمز و ورود — در موفقیت، نشست و زمان آخرین ورود به‌روز می‌شود
  Future<AppUser?> verifyPin({required String name, required String pin}) async {
    final user = await byName(name);
    if (user == null || !user.isActive) return null;
    final hash = AppDatabase.hashPin(enDigits(pin.trim()), user.pinSalt);
    if (hash != user.pinHash) return null;
    await (_db.update(_db.appUsers)..where((u) => u.id.equals(user.id)))
        .write(AppUsersCompanion(lastLoginAt: Value(DateTime.now())));
    SessionService.setCurrent(user);
    return user;
  }

  Future<AppUser?> login(String pin) async {
    final normalizedPin = enDigits(pin.trim());
    final users = await listUsers();
    final matches = users
        .where(
          (user) =>
              user.isActive &&
              AppDatabase.hashPin(normalizedPin, user.pinSalt) == user.pinHash,
        )
        .toList();
    if (matches.length != 1) return null;
    return verifyPin(name: matches.single.name, pin: normalizedPin);
  }

  bool defaultPinInUse(AppUser user) =>
      AppDatabase.hashPin(AppDatabase.defaultAdminPin, user.pinSalt) ==
      user.pinHash;

  /// ایجاد کاربر جدید (نام یکتا، نقش معتبر، رمز حداقل ۴ رقم)
  Future<void> createUser({
    required String name,
    required String role,
    required String pin,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const AuthServiceException('نام کاربر را وارد کنید.');
    }
    if (!knownRoles.contains(role)) {
      throw const AuthServiceException('نقش انتخاب‌شده معتبر نیست.');
    }
    final digits = enDigits(pin.trim());
    if (digits.length < 4 || int.tryParse(digits) == null) {
      throw const AuthServiceException(
          'رمز باید حداقل ۴ رقم عددی باشد.');
    }
    if (await byName(trimmed) != null) {
      throw const AuthServiceException('این نام کاربر قبلاً ثبت شده است.');
    }
    final salt = _uuid.v4();
    await _db.into(_db.appUsers).insert(AppUsersCompanion(
          id: Value(_uuid.v4()),
          name: Value(trimmed),
          role: Value(role),
          pinSalt: Value(salt),
          pinHash: Value(AppDatabase.hashPin(digits, salt)),
          isActive: const Value(true),
          createdAt: Value(DateTime.now()),
        ));
  }

  /// تغییر رمز — رمز فعلی باید درست باشد
  Future<void> changePin({
    required String userId,
    required String oldPin,
    required String newPin,
  }) async {
    final user = await byId(userId);
    if (user == null) {
      throw const AuthServiceException('کاربر یافت نشد.');
    }
    if (AppDatabase.hashPin(enDigits(oldPin.trim()), user.pinSalt) != user.pinHash) {
      throw const AuthServiceException('رمز فعلی درست نیست.');
    }
    final digits = enDigits(newPin.trim());
    if (digits.length < 4 || int.tryParse(digits) == null) {
      throw const AuthServiceException(
          'رمز جدید باید حداقل ۴ رقم عددی باشد.');
    }
    final salt = _uuid.v4();
    await (_db.update(_db.appUsers)..where((u) => u.id.equals(userId)))
        .write(AppUsersCompanion(
      pinSalt: Value(salt),
      pinHash: Value(AppDatabase.hashPin(digits, salt)),
    ));
  }

  Future<void> setRole({required String userId, required String role}) async {
    if (!knownRoles.contains(role)) {
      throw const AuthServiceException('نقش انتخاب‌شده معتبر نیست.');
    }
    await (_db.update(_db.appUsers)..where((u) => u.id.equals(userId)))
        .write(AppUsersCompanion(role: Value(role)));
    if (SessionService.current?.id == userId) {
      SessionService.setCurrent(await byId(userId));
    }
  }

  Future<void> setActive({
    required String userId,
    required bool active,
  }) async {
    await (_db.update(_db.appUsers)..where((u) => u.id.equals(userId)))
        .write(AppUsersCompanion(isActive: Value(active)));
  }
}
