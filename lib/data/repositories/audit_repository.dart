import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../database/app_database.dart';

/// مخزن حسابرسی (بند ۷ مرحله ۵)
/// - فقط درج: هیچ متد حذف یا ویرایشی وجود ندارد تا سوابق از طریق
///   عملیات عادی برنامه قابل دستکاری نباشند.
/// - ثبت در همان تراکنشِ خودِ عملیات انجام می‌شود؛ اگر عملیات Rollback شود،
///   ردیف حسابرسی آن هم ثبت نمی‌شود (هیچ ردیفی برای عملیات ناموفق نمی‌ماند).
class AuditRepository {
  AuditRepository(this._db);

  final AppDatabase _db;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  Future<void> log({
    required String action,
    required String section,
    String? actorName,
    String? recordId,
    String? beforeValue,
    String? afterValue,
    String? description,
  }) {
    return _db.into(_db.auditLogs).insert(AuditLogsCompanion(
          id: Value(_uuid.v4()),
          actorName:
              actorName == null ? const Value.absent() : Value(actorName),
          action: Value(action),
          section: Value(section),
          recordId:
              recordId == null ? const Value.absent() : Value(recordId),
          beforeValue: beforeValue == null
              ? const Value.absent()
              : Value(beforeValue),
          afterValue:
              afterValue == null ? const Value.absent() : Value(afterValue),
          description: description == null
              ? const Value.absent()
              : Value(description),
          createdAt: Value(DateTime.now()),
        ));
  }

  /// آخرین رخدادها برای نمایش (جدیدترین اول)
  Stream<List<AuditLog>> watchRecent({int limit = 100}) {
    return (_db.select(_db.auditLogs)
          ..orderBy([(a) => OrderingTerm.desc(a.createdAt)])
          ..limit(limit))
        .watch();
  }

  /// شمارش رخدادهای یک بخش (برای گزارش)
  Future<int> countForSection(String section) async {
    final countExp = _db.auditLogs.id.count();
    final query = _db.selectOnly(_db.auditLogs)
      ..addColumns([countExp])
      ..where(_db.auditLogs.section.equals(section));
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }
}
