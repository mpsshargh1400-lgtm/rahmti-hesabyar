import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

import '../../data/database/app_database.dart';
import '../auth/access_control.dart';

/// نتیجه بررسی سلامت فایل پشتیبان
class BackupHealth {
  const BackupHealth({required this.isHealthy, required this.message});

  final bool isHealthy;
  final String message;
}

/// نتیجه بازیابی
class RestoreResult {
  const RestoreResult({required this.success, required this.message});

  final bool success;
  final String message;
}

/// پشتیبان‌گیری و بازیابی محلی (بند ۱۰ و ۱۶)
/// - کل فایل پایگاه داده (همه جداول) کپی می‌شود.
/// - نسخه ساختار دیتابیس داخل خود فایل SQLite ذخیره است و در نام فایل هم زمان ثبت می‌شود.
/// - قبل از هر بازیابی، از وضعیت فعلی یک پشتیبان امنیتی گرفته می‌شود.
/// - بازیابی ناقص، وضعیت قبلی را برمی‌گرداند.
/// - بازیابی عملیات حساس است و مجوز «بازیابی اطلاعات» را در لایه منطق کنترل می‌کند (بند ۶).
/// - هیچ رمز یا کلیدی در کد قرار نمی‌گیرد (رمزگذاری اختیاری و مشروط به پشتیبانی فنی است).
class BackupService {
  BackupService({
    required Future<String> Function() databasePath,
    required Future<Directory> Function() backupsDirectory,
  })  : _databasePath = databasePath,
        _backupsDirectory = backupsDirectory;

  /// نمونه استاندارد برنامه (مسیر واقعی پایگاه داده و پوشه پشتیبان‌ها)
  BackupService.standard()
      : this(
          databasePath: AppDatabase.databaseFilePath,
          backupsDirectory: () async {
            final dir = await getApplicationDocumentsDirectory();
            final backups = Directory(p.join(dir.path, 'backups'));
            if (!backups.existsSync()) backups.createSync(recursive: true);
            return backups;
          },
        );

  final Future<String> Function() _databasePath;
  final Future<Directory> Function() _backupsDirectory;

  static const _lastBackupKey = 'last_backup_at';

  // ── تهیه نسخه پشتیبان ──
  Future<File> createBackup() async {
    final dbPath = await _databasePath();
    final source = File(dbPath);
    if (!source.existsSync()) {
      throw const FileSystemException('پایگاه داده هنوز ساخته نشده است.');
    }
    final backups = await _backupsDirectory();
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        'rahmati-backup-${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}.sqlite';
    final target = File(p.join(backups.path, name));
    await source.copy(target.path);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastBackupKey, now.toIso8601String());
    return target;
  }

  // ── فهرست پشتیبان‌ها (جدیدترین اول) ──
  Future<List<File>> listBackups() async {
    final backups = await _backupsDirectory();
    if (!backups.existsSync()) return const [];
    final files = backups
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sqlite'))
        .toList();
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return files;
  }

  // ── تاریخ آخرین پشتیبان‌گیری ──
  Future<DateTime?> lastBackupTime() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastBackupKey);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  // ── بررسی سلامت: سرصفحه SQLite + بررسی درون‌ساختار ──
  Future<BackupHealth> checkHealth(File backupFile) async {
    if (!backupFile.existsSync()) {
      return const BackupHealth(isHealthy: false, message: 'فایل پشتیبان وجود ندارد.');
    }
    final length = backupFile.lengthSync();
    if (length < 16) {
      return const BackupHealth(isHealthy: false, message: 'فایل پشتیبان ناقص است.');
    }
    final randomAccess = backupFile.openSync();
    try {
      final header = randomAccess.readSync(16);
      final headerText = String.fromCharCodes(header.take(15));
      if (headerText != 'SQLite format 3') {
        return const BackupHealth(
            isHealthy: false, message: 'ساختار فایل پشتیبان معتبر نیست.');
      }
    } finally {
      randomAccess.closeSync();
    }
    sqlite3.Database? db;
    try {
      db = sqlite3.sqlite3.open(backupFile.path, mode: sqlite3.OpenMode.readOnly);
      final result = db.select('PRAGMA integrity_check;');
      final status =
          result.isEmpty ? '' : (result.first.values.first as String? ?? '');
      if (status == 'ok') {
        return const BackupHealth(isHealthy: true, message: 'فایل پشتیبان سالم است.');
      }
      return BackupHealth(
          isHealthy: false, message: 'بررسی درون‌ساختار ناموفق بود: $status');
    } catch (error) {
      return BackupHealth(
          isHealthy: false, message: 'باز کردن فایل پشتیبان ممکن نشد: $error');
    } finally {
      db?.dispose();
    }
  }

  // ── بازیابی: ابتدا کنترل مجوز، سپس پشتیبان امنیتی از وضعیت فعلی ──
  /// فراخواننده باید پیش از فراخوانی، اتصال فعلی پایگاه داده را ببندد
  /// و پس از بازگشت، ارائه‌دهنده پایگاه داده را نوسازی کند.
  Future<RestoreResult> restoreFrom(
    File backupFile, {
    required Future<void> Function() closeDatabase,
  }) async {
    // بند ۶: عملیات حساس فقط با مجوز «بازیابی اطلاعات» (مدیر اصلی)
    AccessControl.require(Permission.restoreBackup);
    final health = await checkHealth(backupFile);
    if (!health.isHealthy) {
      return RestoreResult(success: false, message: health.message);
    }
    final dbPath = await _databasePath();
    final current = File(dbPath);
    File? safety;
    if (current.existsSync()) {
      safety = await createBackup(); // پشتیبان امنیتی قبل از بازیابی
    }
    try {
      await closeDatabase();
      final backups = await _backupsDirectory();
      final target = File(p.join(
          backups.path, 'pre-restore-${DateTime.now().millisecondsSinceEpoch}.sqlite'));
      if (current.existsSync()) {
        await current.copy(target.path);
      }
      await backupFile.copy(dbPath);
      // فایل‌های wal/shm قدیمی باید حذف شوند تا نسخه بازیابی‌شده معتبر بماند.
      final wal = File('$dbPath-wal');
      final shm = File('$dbPath-shm');
      if (wal.existsSync()) await wal.delete();
      if (shm.existsSync()) await shm.delete();
      final after = await checkHealth(File(dbPath));
      if (!after.isHealthy) {
        // بازیابی ناقص: وضعیت قبلی برمی‌گردد
        if (safety != null) {
          await safety.copy(dbPath);
        }
        return const RestoreResult(
          success: false,
          message: 'بازیابی ناقص بود؛ وضعیت قبلی بازگردانده شد.',
        );
      }
      return const RestoreResult(
        success: true,
        message: 'بازیابی با موفقیت انجام شد.',
      );
    } catch (error) {
      if (safety != null && !File(dbPath).existsSync()) {
        await safety.copy(dbPath);
      }
      return RestoreResult(success: false, message: 'بازیابی انجام نشد: $error');
    }
  }
}
