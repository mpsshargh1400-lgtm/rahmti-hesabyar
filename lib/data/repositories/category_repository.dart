import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../models.dart';

/// مدیریت دسته‌بندی کالاها
class CategoryRepository {
  CategoryRepository(this._db);

  final AppDatabase _db;
  static const Uuid _uuid = Uuid();

  Stream<List<Category>> watchCategories() {
    return (_db.select(_db.categories)
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .watch();
  }

  Future<void> add(String name, {String? description}) async {
    final clean = name.trim();
    final exists = await (_db.select(_db.categories)
          ..where((c) => c.name.equals(clean)))
        .getSingleOrNull();
    if (exists != null) {
      throw DuplicateFieldException('دسته‌بندی «$clean» قبلاً ثبت شده است.');
    }
    await _db.into(_db.categories).insert(CategoriesCompanion(
          id: Value(_uuid.v4()),
          name: Value(clean),
          description:
              description == null ? const Value.absent() : Value(description),
          createdAt: Value(DateTime.now()),
        ));
  }

  Future<void> update(String id, String name, {String? description}) async {
    final clean = name.trim();
    final duplicate = await (_db.select(_db.categories)
          ..where((c) => c.name.equals(clean) & c.id.equals(id).not()))
        .getSingleOrNull();
    if (duplicate != null) {
      throw DuplicateFieldException('دسته‌بندی «$clean» قبلاً ثبت شده است.');
    }
    await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        name: Value(clean),
        description:
            description == null ? const Value.absent() : Value(description),
      ),
    );
  }

  /// اگر دسته‌بندی در استفاده باشد حذف نمی‌شود (false برمی‌گردد).
  Future<bool> delete(String id) async {
    final inUse = await (_db.select(_db.products)
          ..where((p) => p.categoryId.equals(id)))
        .get();
    if (inUse.isNotEmpty) return false;
    await (_db.delete(_db.categories)..where((c) => c.id.equals(id))).go();
    return true;
  }
}
