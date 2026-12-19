import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../database/app_database.dart';
import '../finance_models.dart';
import 'purchases_repository.dart';
import 'sales_repository.dart';

// ─────────────────────────────────────────────────────────────
// وضعیت سفارش (بند ۱۱) — سفارش و پیش‌فاکتور هر دو همین‌جا هستند:
// kind = order (سفارش) یا proforma (پیش‌فاکتور)
// ─────────────────────────────────────────────────────────────
enum OrderStatus { newOrder, awaiting, confirmed, preparing, ready, delivered, cancelled }

extension OrderStatusX on OrderStatus {
  String get code => switch (this) {
        OrderStatus.newOrder => 'new',
        OrderStatus.awaiting => 'awaiting',
        OrderStatus.confirmed => 'confirmed',
        OrderStatus.preparing => 'preparing',
        OrderStatus.ready => 'ready',
        OrderStatus.delivered => 'delivered',
        OrderStatus.cancelled => 'cancelled',
      };

  String get label => switch (this) {
        OrderStatus.newOrder => 'سفارش جدید',
        OrderStatus.awaiting => 'در انتظار تأیید',
        OrderStatus.confirmed => 'تأییدشده',
        OrderStatus.preparing => 'در حال آماده‌سازی',
        OrderStatus.ready => 'آماده تحویل',
        OrderStatus.delivered => 'تحویل‌شده',
        OrderStatus.cancelled => 'لغوشده',
      };

  /// وضعیت‌هایی که موجودی را رزرو می‌کنند
  static const List<String> reserving = ['confirmed', 'preparing', 'ready'];

  static OrderStatus fromCode(String code) => switch (code) {
        'new' => OrderStatus.newOrder,
        'awaiting' => OrderStatus.awaiting,
        'confirmed' => OrderStatus.confirmed,
        'preparing' => OrderStatus.preparing,
        'ready' => OrderStatus.ready,
        'delivered' => OrderStatus.delivered,
        'cancelled' => OrderStatus.cancelled,
        _ => OrderStatus.newOrder,
      };
}

class OrderItemInput {
  const OrderItemInput({
    required this.productId,
    required this.quantity,
    required this.unitPrice,
  });

  final String productId;
  final double quantity;
  final int unitPrice;

  int get lineTotal => (quantity * unitPrice).round();
}

class OrderInput {
  const OrderInput({
    required this.direction,
    required this.kind,
    required this.items,
    required this.date,
    this.personId,
    this.notes,
  });

  final String direction; // sale/purchase
  final String kind; // order/proforma
  final List<OrderItemInput> items;
  final String? personId;
  final DateTime date;
  final String? notes;
}

class OrderItemRow {
  const OrderItemRow({
    required this.item,
    required this.productName,
    required this.unitName,
  });

  final OrderItem item;
  final String productName;
  final String unitName;
}

class OrderDetailView {
  const OrderDetailView({
    required this.order,
    required this.personName,
    required this.items,
  });

  final Order order;
  final String personName;
  final List<OrderItemRow> items;

  int get total => items.fold(0, (sum, item) => sum + item.item.lineTotal);

  OrderStatus get status => OrderStatusX.fromCode(order.status);

  bool get isConverted => order.convertedInvoiceId != null;
}

// ─────────────────────────────────────────────────────────────
// مخزن سفارش‌ها — سفارش به‌تنهایی هیچ موجودی یا سندی تغییر نمی‌دهد.
// فقط سفارش‌های تأییدشده تا «آماده تحویل» موجودی رزرو می‌کنند
// (تفکیک موجودی واقعی و رزروشده در InventoryRepository.sellableStock).
// ─────────────────────────────────────────────────────────────
class OrdersRepository {
  OrdersRepository(this._db);

  final AppDatabase _db;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  Future<String> createOrder(OrderInput input) async {
    if (input.items.isEmpty) {
      throw FinanceValidationException('حداقل یک کالا به سفارش اضافه کنید.');
    }
    for (final item in input.items) {
      if (item.quantity <= 0) {
        throw FinanceValidationException('تعداد کالا باید بیشتر از صفر باشد.');
      }
      if (item.unitPrice < 0) {
        throw FinanceValidationException('قیمت نمی‌تواند منفی باشد.');
      }
    }
    return _db.transaction(() async {
      final maxExp = _db.orders.orderNumber.max();
      final numberRow =
          await (_db.selectOnly(_db.orders)..addColumns([maxExp])).getSingle();
      final number = (numberRow.read(maxExp) ?? 0) + 1;
      final id = _uuid.v4();
      final now = DateTime.now();
      await _db.into(_db.orders).insert(OrdersCompanion(
            id: Value(id),
            orderNumber: Value(number),
            direction: Value(input.direction),
            kind: Value(input.kind),
            personId: input.personId == null || input.personId!.trim().isEmpty
                ? const Value.absent()
                : Value(input.personId!),
            orderDate: Value(input.date),
            status: const Value('new'),
            notes: input.notes == null || input.notes!.trim().isEmpty
                ? const Value.absent()
                : Value(input.notes!.trim()),
            createdAt: Value(now),
            updatedAt: Value(now),
          ));
      for (final item in input.items) {
        await _db.into(_db.orderItems).insert(OrderItemsCompanion(
              id: Value(_uuid.v4()),
              orderId: Value(id),
              productId: Value(item.productId),
              quantity: Value(item.quantity),
              unitPrice: Value(item.unitPrice),
              lineTotal: Value(item.lineTotal),
            ));
      }
      return id;
    });
  }

  /// تغییر وضعیت — هیچ اثر انبار/حسابداری ندارد
  Future<void> updateStatus(String orderId, OrderStatus status) {
    return _db.transaction(() async {
      final order =
          await (_db.select(_db.orders)..where((o) => o.id.equals(orderId)))
              .getSingleOrNull();
      if (order == null) {
        throw FinanceValidationException('سفارش یافت نشد.');
      }
      if (order.status == OrderStatus.delivered.code ||
          order.status == OrderStatus.cancelled.code) {
        throw FinanceValidationException('سفارش نهایی‌شده قابل تغییر نیست.');
      }
      await (_db.update(_db.orders)..where((o) => o.id.equals(orderId))).write(
        OrdersCompanion(
          status: Value(status.code),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> cancelOrder(String orderId) =>
      updateStatus(orderId, OrderStatus.cancelled);

  /// اتصال سفارش/پیش‌فاکتور به فاکتور نهایی فروش
  Future<String> convertToSaleInvoice({
    required String orderId,
    required SalesRepository sales,
    required SaleInvoiceInput input,
  }) async {
    final invoiceId = await sales.createInvoice(input);
    await (_db.update(_db.orders)..where((o) => o.id.equals(orderId))).write(
      OrdersCompanion(
        status: Value(OrderStatus.delivered.code),
        convertedInvoiceId: Value(invoiceId),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return invoiceId;
  }

  /// اتصال سفارش/پیش‌فاکتور به فاکتور نهایی خرید
  Future<String> convertToPurchase({
    required String orderId,
    required PurchasesRepository purchases,
    required PurchaseInvoiceInput input,
  }) async {
    final purchaseId = await purchases.createPurchase(input);
    await (_db.update(_db.orders)..where((o) => o.id.equals(orderId))).write(
      OrdersCompanion(
        status: Value(OrderStatus.delivered.code),
        convertedInvoiceId: Value(purchaseId),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return purchaseId;
  }

  // ── جریان‌های نمایشی ──
  Stream<List<OrderDetailView>> watchOrders({String? direction, String? kind}) {
    final query = _db.select(_db.orders).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.orders.personId)),
    ])
      ..orderBy([
        OrderingTerm.desc(_db.orders.orderDate),
        OrderingTerm.desc(_db.orders.orderNumber),
      ]);
    if (direction != null) {
      query.where(_db.orders.direction.equals(direction));
    }
    if (kind != null) {
      query.where(_db.orders.kind.equals(kind));
    }
    return query.watch().asyncMap((rows) async {
      final result = <OrderDetailView>[];
      for (final row in rows) {
        final order = row.readTable(_db.orders);
        final items = await _itemsOf(order.id);
        result.add(OrderDetailView(
          order: order,
          personName: row.readTableOrNull(_db.persons)?.name ??
              (order.direction == 'sale' ? 'مشتری متفرقه' : 'تأمین‌کننده متفرقه'),
          items: items,
        ));
      }
      return result;
    });
  }

  Stream<OrderDetailView?> watchOrder(String id) {
    final query = _db.select(_db.orders).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.orders.personId)),
    ])
      ..where(_db.orders.id.equals(id));
    return query.watch().asyncMap((rows) async {
      if (rows.isEmpty) return null;
      final order = rows.first.readTable(_db.orders);
      return OrderDetailView(
        order: order,
        personName: rows.first.readTableOrNull(_db.persons)?.name ??
            (order.direction == 'sale' ? 'مشتری متفرقه' : 'تأمین‌کننده متفرقه'),
        items: await _itemsOf(order.id),
      );
    });
  }

  Future<List<OrderItemRow>> _itemsOf(String orderId) async {
    final query = _db.select(_db.orderItems).join([
      innerJoin(
          _db.products, _db.products.id.equalsExp(_db.orderItems.productId)),
      leftOuterJoin(_db.units, _db.units.id.equalsExp(_db.products.unitId)),
    ])
      ..where(_db.orderItems.orderId.equals(orderId));
    final rows = await query.get();
    return rows
        .map((row) => OrderItemRow(
              item: row.readTable(_db.orderItems),
              productName: row.readTable(_db.products).name,
              unitName: row.readTableOrNull(_db.units)?.name ?? '',
            ))
        .toList();
  }

  /// تعداد سفارش‌های باز (بدون تحویل/لغو/تبدیل)
  Stream<int> watchOpenCount() {
    final countExp = _db.orders.id.count();
    final query = _db.selectOnly(_db.orders)
      ..addColumns([countExp])
      ..where(_db.orders.status.isIn(
              const ['new', 'awaiting', 'confirmed', 'preparing', 'ready']) &
          _db.orders.convertedInvoiceId.isNull());
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }
}
