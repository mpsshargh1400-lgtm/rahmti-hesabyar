import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../../shared/auth/access_control.dart';
import '../../shared/services/auth_service.dart';
import '../database/app_database.dart';
import '../models.dart';
import 'audit_repository.dart';

/// مخزن گردش انبار — هر تغییر موجودی فقط از طریق ثبت گردش انجام می‌شود.
/// ارزش‌گذاری موجودی: میانگین موزون متحرک (مرحله ۴) — کاملاً از روی
/// گردش‌های معتبر قابل بازسازی است.
/// مرحله ۵: هر تغییر موجودی از گیت دسترسی عبور می‌کند و عملیات دستی
/// (ورود، خروج، اصلاح) در حسابرسی ثبت می‌شود.
class InventoryRepository {
  InventoryRepository(this._db);

  final AppDatabase _db;
  late final AuditRepository _audit = AuditRepository(_db);
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── موجودی فعلی = مجموع گردش‌های کالا ──
  Future<double> currentStock(String productId) async {
    final sumExp = _db.inventoryMovements.quantity.sum();
    final query = _db.selectOnly(_db.inventoryMovements)
      ..addColumns([sumExp])
      ..where(_db.inventoryMovements.productId.equals(productId));
    final row = await query.getSingle();
    return row.read(sumExp) ?? 0.0;
  }

  // ── میانگین موزون متحرک بهای تمام‌شده ──
  // ورودها ارزش را به بهای ورود اضافه می‌کنند؛ خروج/ضایعات/اصلاح با
  // میانگین لحظه‌ای کاسته می‌شوند. نتیجه فقط تابع گردش‌هاست و همیشه
  // از روی سوابق قابل بازسازی است (بدون Float در مبالغ مالی؛ این عدد
  // فقط برای محاسبه بهای ردیف‌ها به نزدیک‌ترین تومان گرد می‌شود).
  Future<double> weightedAverageCost(String productId) async {
    final movements = await (_db.select(_db.inventoryMovements)
          ..where((m) => m.productId.equals(productId))
          ..orderBy([(m) => OrderingTerm.asc(m.createdAt)]))
        .get();
    double qty = 0;
    double value = 0;
    for (final movement in movements) {
      final delta = movement.quantity;
      if (delta > 0) {
        final unit =
            (movement.unitPrice ?? (qty > 0 ? value / qty : 0)).toDouble();
        qty += delta;
        value += delta * unit;
      } else if (delta < 0) {
        final avg = qty > 0 ? value / qty : 0.0;
        final out = -delta;
        qty = (qty - out) < 0 ? 0 : qty - out;
        value = (value - out * avg) < 0 ? 0 : value - out * avg;
      }
    }
    return qty > 1e-9 ? value / qty : 0.0;
  }

  /// ارزش کل موجودی یک کالا = موجودی × میانگین بهای تمام‌شده
  Future<int> stockValue(String productId) async {
    final qty = await currentStock(productId);
    if (qty <= 0) return 0;
    final avg = await weightedAverageCost(productId);
    return (qty * avg).round();
  }

  // ── موجودی رزروشده سفارش‌های فعال (تأییدشده تا آماده تحویل) ──
  Future<double> reservedStock(String productId) async {
    final sumExp = _db.orderItems.quantity.sum();
    final query = _db.select(_db.orderItems).join([
      innerJoin(_db.orders, _db.orders.id.equalsExp(_db.orderItems.orderId)),
    ])
      ..where(_db.orderItems.productId.equals(productId) &
          _db.orders.direction.equals('sale') &
          _db.orders.convertedInvoiceId.isNull() &
          _db.orders.status.isIn(const ['confirmed', 'preparing', 'ready']));
    final rows = await query.get();
    double total = 0;
    for (final row in rows) {
      total += row.read(sumExp) ?? 0;
    }
    return total;
  }

  /// موجودی قابل فروش = موجودی واقعی − رزروشده
  Future<double> sellableStock(String productId) async {
    final stock = await currentStock(productId);
    final reserved = await reservedStock(productId);
    final value = stock - reserved;
    return value < 0 ? 0 : value;
  }

  // ── ثبت گردش (بدون تراکنش مستقل؛ فراخواننده تراکنش را مدیریت می‌کند) ──
  // گیت منطقی: همه تغییرات موجودی — دستی یا از مسیر فروش/خرید —
  // فقط با یکی از مجوزهای انبار/فروش/خرید ممکن است.
  Future<void> insertMovement({
    required String productId,
    required MovementType type,
    required String operationCode,
    required double delta,
    double? qtyBefore,
    double? qtyAfter,
    int? unitPrice,
    String? note,
    String? referenceId,
    required DateTime createdAt,
  }) async {
    if (!AccessControl.can(Permission.manageInventory) &&
        !AccessControl.can(Permission.recordSale) &&
        !AccessControl.can(Permission.recordPurchase)) {
      throw const PermissionDeniedException(
          'نقش فعلی اجازه ثبت گردش انبار را ندارد.');
    }
    await _db.into(_db.inventoryMovements).insert(InventoryMovementsCompanion(
          id: Value(_uuid.v4()),
          productId: Value(productId),
          movementType: Value(type.code),
          quantity: Value(delta),
          operationType: Value(operationCode),
          note: note == null ? const Value.absent() : Value(note),
          unitPrice:
              unitPrice == null ? const Value.absent() : Value(unitPrice),
          qtyBefore:
              qtyBefore == null ? const Value.absent() : Value(qtyBefore),
          qtyAfter: qtyAfter == null ? const Value.absent() : Value(qtyAfter),
          referenceId:
              referenceId == null ? const Value.absent() : Value(referenceId),
          createdAt: Value(createdAt),
        ));
  }

  // ── ثبت ورود کالا (ورود دستی یا برگشت) — اتمیک + حسابرسی ──
  Future<void> registerEntry({
    required String productId,
    required double quantity,
    required EntryOperation operation,
    int? unitPrice,
    required DateTime date,
    String? note,
  }) async {
    if (quantity <= 0) {
      throw ArgumentError('تعداد ورودی باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final before = await currentStock(productId);
      await insertMovement(
        productId: productId,
        type: operation.movementType,
        operationCode: operation.operationCode,
        delta: quantity,
        qtyBefore: before,
        qtyAfter: before + quantity,
        unitPrice: unitPrice,
        note: note,
        createdAt: date,
      );
      await _audit.log(
        action: 'stock_entry',
        section: 'inventory',
        recordId: productId,
        actorName: SessionService.current?.name,
        afterValue: '+$quantity (موجودی: ${before + quantity})',
        description: note ?? operation.label,
      );
    });
  }

  // ── ثبت خروج کالا — با کنترل موجودی و اتمیک + حسابرسی ──
  Future<void> registerExit({
    required String productId,
    required double quantity,
    required ExitReason reason,
    required DateTime date,
    String? note,
  }) async {
    if (quantity <= 0) {
      throw ArgumentError('تعداد خروجی باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final before = await currentStock(productId);
      if (quantity > before + 1e-9) {
        throw InsufficientStockException(before);
      }
      await insertMovement(
        productId: productId,
        type: reason.movementType,
        operationCode: reason.operationCode,
        delta: -quantity,
        qtyBefore: before,
        qtyAfter: before - quantity,
        note: note,
        createdAt: date,
      );
      await _audit.log(
        action: 'stock_exit',
        section: 'inventory',
        recordId: productId,
        actorName: SessionService.current?.name,
        afterValue: '-$quantity (موجودی: ${before - quantity})',
        description: note ?? reason.label,
      );
    });
  }

  // ── اصلاح موجودی بر اساس شمارش واقعی؛ ثبت دلیل اجباری است ──
  Future<bool> adjustStock({
    required String productId,
    required double countedQty,
    required String reason,
    required DateTime date,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError('دلیل اصلاح موجودی اجباری است.');
    }
    if (countedQty < 0) {
      throw ArgumentError('موجودی واقعی نمی‌تواند منفی باشد.');
    }
    return _db.transaction(() async {
      final before = await currentStock(productId);
      final delta = countedQty - before;
      if (delta.abs() <= 1e-9) {
        return false; // موجودی تغییری نکرد
      }
      await insertMovement(
        productId: productId,
        type: MovementType.adjustment,
        operationCode: 'adjustment',
        delta: delta,
        qtyBefore: before,
        qtyAfter: countedQty,
        note: reason.trim(),
        createdAt: date,
      );
      await _audit.log(
        action: 'stock_adjust',
        section: 'inventory',
        recordId: productId,
        actorName: SessionService.current?.name,
        beforeValue: 'موجودی قبلی: $before',
        afterValue: 'موجودی جدید: $countedQty',
        description: reason.trim(),
      );
      return true;
    });
  }

  // ── جریان‌های نمایشی ──
  _movementRows() {
    return _db.select(_db.inventoryMovements).join([
      innerJoin(_db.products,
          _db.products.id.equalsExp(_db.inventoryMovements.productId)),
      leftOuterJoin(_db.units, _db.units.id.equalsExp(_db.products.unitId)),
    ]);
  }

  MovementView _mapMovement(TypedResult row) {
    final movement = row.readTable(_db.inventoryMovements);
    final product = row.readTable(_db.products);
    final unit = row.readTableOrNull(_db.units);
    return MovementView(
      movement: movement,
      productName: product.name,
      unitName: unit?.name ?? '',
    );
  }

  Stream<List<MovementView>> watchRecentMovements({int limit = 5}) {
    final query = _movementRows()
      ..orderBy([OrderingTerm.desc(_db.inventoryMovements.createdAt)])
      ..limit(limit);
    return query.watch().map((rows) => rows.map(_mapMovement).toList());
  }

  Stream<List<MovementView>> watchProductMovements(String productId) {
    final query = _movementRows()
      ..where(_db.products.id.equals(productId))
      ..orderBy([OrderingTerm.desc(_db.inventoryMovements.createdAt)]);
    return query.watch().map((rows) => rows.map(_mapMovement).toList());
  }

  // ── واحدهای اندازه‌گیری ──
  Stream<List<Unit>> watchUnits() => _db.select(_db.units).watch();

  Future<List<Unit>> getUnits() => _db.select(_db.units).get();
}
