import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../../shared/auth/access_control.dart';
import '../../shared/services/auth_service.dart';
import '../database/app_database.dart';
import '../models.dart';
import 'audit_repository.dart';
import 'inventory_repository.dart';

bool _isUniqueConstraintError(Exception error) =>
    error.toString().contains('UNIQUE constraint failed');

/// ورودی ثبت/ویرایش کالا
class ProductInput {
  ProductInput({
    required this.name,
    this.code,
    this.barcode,
    this.categoryId,
    this.description,
    required this.unitId,
    required this.purchasePrice,
    required this.salePrice,
    this.wholesalePrice = 0,
    this.minSalePrice = 0,
    required this.minStock,
    this.initialStock = 0,
  });

  final String name;
  final String? code;
  final String? barcode;
  final String? categoryId;
  final String? description;
  final String unitId;
  final int purchasePrice;
  final int salePrice;
  final int wholesalePrice;
  final int minSalePrice;
  final double minStock;

  /// فقط در ثبت کالای جدید؛ به‌صورت گردش «ورود اولیه» ثبت می‌شود.
  final double initialStock;
}

/// مخزن کالاها — موجودی همیشه از روی گردش انبار محاسبه می‌شود.
/// مرحله ۵: تغییرات کالا از گیت دسترسی عبور و در حسابرسی ثبت می‌شوند.
class ProductRepository {
  ProductRepository(this._db, this._inventory);

  final AppDatabase _db;
  final InventoryRepository _inventory;
  late final AuditRepository _audit = AuditRepository(_db);
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── کوئری مشترک: کالا + دسته‌بندی + واحد + مجموع گردش‌ها ──
  _productRows() {
    return _db.select(_db.products).join([
      leftOuterJoin(
          _db.categories, _db.categories.id.equalsExp(_db.products.categoryId)),
      leftOuterJoin(_db.units, _db.units.id.equalsExp(_db.products.unitId)),
      leftOuterJoin(_db.inventoryMovements,
          _db.inventoryMovements.productId.equalsExp(_db.products.id)),
    ])
      ..groupBy([_db.products.id]);
  }

  ProductWithStock _mapRow(TypedResult row) {
    final product = row.readTable(_db.products);
    final category = row.readTableOrNull(_db.categories);
    final unit = row.readTableOrNull(_db.units);
    final stock = row.read(_db.inventoryMovements.quantity.sum()) ?? 0.0;
    return ProductWithStock(
      product: product,
      categoryName: category?.name,
      unitName: unit?.name ?? '',
      stock: stock,
    );
  }

  Stream<List<ProductWithStock>> watchProductsWithStock() {
    return _productRows().watch().map((rows) => rows.map(_mapRow).toList());
  }

  Future<List<ProductWithStock>> getProductsWithStock() async {
    final rows = await _productRows().get();
    return rows.map(_mapRow).toList();
  }

  Stream<ProductWithStock?> watchProduct(String id) {
    final query = _productRows()..where(_db.products.id.equals(id));
    return query
        .watch()
        .map((rows) => rows.isEmpty ? null : _mapRow(rows.first));
  }

  // ── ثبت کالای جدید (اتمیک: کالا + گردش موجودی اولیه) ──
  Future<void> createProduct(ProductInput input) {
    AccessControl.require(Permission.manageProducts);
    return _db.transaction(() async {
      await _ensureUnique(input, exceptId: null);
      final now = DateTime.now();
      final id = _uuid.v4();
      try {
        await _db.into(_db.products).insert(ProductsCompanion(
              id: Value(id),
              name: Value(input.name),
              code:
                  input.code == null ? const Value.absent() : Value(input.code),
              barcode: input.barcode == null
                  ? const Value.absent()
                  : Value(input.barcode),
              categoryId: input.categoryId == null
                  ? const Value.absent()
                  : Value(input.categoryId),
              description: input.description == null
                  ? const Value.absent()
                  : Value(input.description),
              unitId: Value(input.unitId),
              purchasePrice: Value(input.purchasePrice),
              salePrice: Value(input.salePrice),
              wholesalePrice: Value(input.wholesalePrice),
              minSalePrice: Value(input.minSalePrice),
              minStock: Value(input.minStock),
              isActive: const Value(true),
              createdAt: Value(now),
              updatedAt: Value(now),
            ));
      } on Exception catch (error) {
        if (_isUniqueConstraintError(error)) {
          throw DuplicateFieldException('کد کالا یا بارکد قبلاً ثبت شده است.');
        }
        rethrow;
      }
      // موجودی اولیه به‌عنوان گردش «ورود اولیه» ثبت می‌شود، نه عدد مستقل.
      if (input.initialStock > 0) {
        await _inventory.insertMovement(
          productId: id,
          type: MovementType.entry,
          operationCode: 'initial',
          delta: input.initialStock,
          qtyBefore: 0,
          qtyAfter: input.initialStock,
          unitPrice: input.purchasePrice,
          note: 'موجودی اولیه',
          createdAt: now,
        );
      }
      await _audit.log(
        action: 'create_product',
        section: 'products',
        recordId: id,
        actorName: SessionService.current?.name,
        afterValue:
            '${input.name} — خرید ${input.purchasePrice} / فروش ${input.salePrice}',
        description: 'ایجاد کالای جدید',
      );
    });
  }

  // ── ویرایش کالا (تغییر مشخصات؛ سوابق گردش دست‌نخورده می‌ماند) ──
  Future<void> updateProduct(String id, ProductInput input) {
    AccessControl.require(Permission.manageProducts);
    return _db.transaction(() async {
      final existing = await (_db.select(_db.products)
            ..where((p) => p.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) {
        throw ProductNotFoundException('کالا یافت نشد.');
      }
      await _ensureUnique(input, exceptId: id);
      try {
        await (_db.update(_db.products)..where((p) => p.id.equals(id)))
            .write(ProductsCompanion(
          name: Value(input.name),
          code: input.code == null ? const Value.absent() : Value(input.code),
          barcode: input.barcode == null
              ? const Value.absent()
              : Value(input.barcode),
          categoryId: input.categoryId == null
              ? const Value.absent()
              : Value(input.categoryId),
          description: input.description == null
              ? const Value.absent()
              : Value(input.description),
          unitId: Value(input.unitId),
          purchasePrice: Value(input.purchasePrice),
          salePrice: Value(input.salePrice),
          wholesalePrice: Value(input.wholesalePrice),
          minSalePrice: Value(input.minSalePrice),
          minStock: Value(input.minStock),
          updatedAt: Value(DateTime.now()),
        ));
      } on Exception catch (error) {
        if (_isUniqueConstraintError(error)) {
          throw DuplicateFieldException('کد کالا یا بارکد قبلاً ثبت شده است.');
        }
        rethrow;
      }
      // تاریخچه تغییر قیمت (مرحله ۴) — قیمت‌های فاکتورهای قبلی تغییر نمی‌کنند
      if (existing.purchasePrice != input.purchasePrice ||
          existing.salePrice != input.salePrice ||
          existing.wholesalePrice != input.wholesalePrice ||
          existing.minSalePrice != input.minSalePrice) {
        await _db.into(_db.priceHistories).insert(PriceHistoriesCompanion(
              id: Value(_uuid.v4()),
              productId: Value(id),
              purchasePrice: Value(existing.purchasePrice),
              salePrice: Value(existing.salePrice),
              wholesalePrice: Value(existing.wholesalePrice),
              minSalePrice: Value(existing.minSalePrice),
              changedAt: Value(DateTime.now()),
            ));
      }
      await _audit.log(
        action: 'update_product',
        section: 'products',
        recordId: id,
        actorName: SessionService.current?.name,
        beforeValue: existing.name,
        afterValue: input.name,
        description: 'ویرایش کالا',
      );
    });
  }

  /// کنترل یکتایی کد کالا و بارکد (خودِ کالا در حالت ویرایش کنار گذاشته می‌شود)
  Future<void> _ensureUnique(ProductInput input,
      {required String? exceptId}) async {
    if (input.code != null) {
      Expression<bool> condition;
      if (exceptId == null) {
        condition = _db.products.code.equals(input.code!);
      } else {
        condition = _db.products.code.equals(input.code!) &
            _db.products.id.equals(exceptId).not();
      }
      final query = _db.select(_db.products)..where((p) => condition);
      if (await query.getSingleOrNull() != null) {
        throw DuplicateFieldException(
            'کد کالا «${input.code}» قبلاً ثبت شده است.');
      }
    }
    if (input.barcode != null) {
      Expression<bool> condition;
      if (exceptId == null) {
        condition = _db.products.barcode.equals(input.barcode!);
      } else {
        condition = _db.products.barcode.equals(input.barcode!) &
            _db.products.id.equals(exceptId).not();
      }
      final query = _db.select(_db.products)..where((p) => condition);
      if (await query.getSingleOrNull() != null) {
        throw DuplicateFieldException(
            'بارکد «${input.barcode}» قبلاً ثبت شده است.');
      }
    }
  }

  // ── حذف یا غیرفعال‌سازی ──
  // کالای دارای سابقه گردش، غیرفعال می‌شود تا سوابق حفظ شود؛
  // کالای بدون هیچ گردشی کاملاً حذف می‌شود.
  Future<ProductRemovalResult> deleteOrDeactivate(String id) async {
    AccessControl.require(Permission.manageProducts);
    final countExp = _db.inventoryMovements.id.count();
    final countQuery = _db.selectOnly(_db.inventoryMovements)
      ..addColumns([countExp])
      ..where(_db.inventoryMovements.productId.equals(id));
    final row = await countQuery.getSingle();
    final count = row.read(countExp) ?? 0;

    if (count > 0) {
      await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
        ProductsCompanion(
          isActive: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );
      await _audit.log(
        action: 'deactivate_product',
        section: 'products',
        recordId: id,
        actorName: SessionService.current?.name,
        description: 'کالای دارای سابقه غیرفعال شد (سوابق حفظ شد).',
      );
      return ProductRemovalResult.deactivated;
    }

    final product = await (_db.select(_db.products)
          ..where((p) => p.id.equals(id)))
        .getSingleOrNull();
    await (_db.delete(_db.products)..where((p) => p.id.equals(id))).go();
    await _audit.log(
      action: 'delete_product',
      section: 'products',
      recordId: id,
      actorName: SessionService.current?.name,
      beforeValue: product?.name,
      description: 'کالای بدون گردش حذف شد.',
    );
    return ProductRemovalResult.deleted;
  }

  Future<void> setActive(String id, bool active) async {
    AccessControl.require(Permission.manageProducts);
    await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
      ProductsCompanion(
        isActive: Value(active),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _audit.log(
      action: active ? 'activate_product' : 'deactivate_product',
      section: 'products',
      recordId: id,
      actorName: SessionService.current?.name,
      description: active ? 'فعال‌سازی کالا' : 'غیرفعال‌سازی کالا',
    );
  }
}
