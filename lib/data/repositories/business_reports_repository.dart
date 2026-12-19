import 'package:drift/drift.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../database/app_database.dart';
import '../finance_models.dart';
import 'inventory_repository.dart';
import 'sales_repository.dart';

/// مدل‌های گزارش‌های تجاری (مرحله ۴ — بند ۱۲)
class PeriodPoint {
  const PeriodPoint({required this.label, required this.value, this.count = 0});

  final String label;
  final int value;
  final int count;
}

class ProductSalesRow {
  const ProductSalesRow({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.sales,
    required this.cost,
  });

  final String productId;
  final String productName;
  final double quantity;
  final int sales;
  final int cost;

  int get profit => sales - cost;
}

class PersonSalesRow {
  const PersonSalesRow({
    required this.personId,
    required this.personName,
    required this.invoiceCount,
    required this.total,
  });

  final String? personId;
  final String personName;
  final int invoiceCount;
  final int total;
}

class InventoryValueRow {
  const InventoryValueRow({
    required this.productName,
    required this.quantity,
    required this.unitName,
    required this.averageCost,
    required this.value,
  });

  final String productName;
  final double quantity;
  final String unitName;
  final int averageCost;
  final int value;
}

class ReturnRow {
  const ReturnRow({
    required this.number,
    required this.date,
    required this.personName,
    required this.value,
    required this.cashPart,
    required this.reason,
  });

  final int number;
  final DateTime date;
  final String personName;
  final int value;
  final int cashPart;
  final String? reason;
}

/// مخزن گزارش‌های تجاری — همه اعداد فقط از جداول واقعی
/// (فاکتورها، ردیف‌ها، برگشت‌ها و گردش انبار) استخراج می‌شوند.
class BusinessReportsRepository {
  BusinessReportsRepository(this._db, this._inventory);

  final AppDatabase _db;
  final InventoryRepository _inventory;

  // ── فروش روزانه/ماهانه/سالانه ──
  Future<List<PeriodPoint>> salesByDay(DateTime from, DateTime to) async {
    final invoices = await _salesInRange(from, to);
    final buckets = <String, int>{};
    final order = <String>[];
    final labels = <String, String>{};
    var day = DateTime(from.year, from.month, from.day);
    final last = DateTime(to.year, to.month, to.day);
    while (!day.isAfter(last)) {
      final key = '${day.year}-${day.month}-${day.day}';
      buckets[key] = 0;
      order.add(key);
      labels[key] = formatJalaliShort(day);
      day = day.add(const Duration(days: 1));
    }
    for (final invoice in invoices) {
      final key =
          '${invoice.invoiceDate.year}-${invoice.invoiceDate.month}-${invoice.invoiceDate.day}';
      if (buckets.containsKey(key)) {
        buckets[key] = buckets[key]! + invoice.total;
      }
    }
    return [for (final key in order) PeriodPoint(label: labels[key]!, value: buckets[key]!)];
  }

  Future<List<PeriodPoint>> salesByMonth(DateTime from, DateTime to) async {
    final invoices = await _salesInRange(from, to);
    return _groupMonthly(invoices.map((e) => (e.invoiceDate, e.total)).toList());
  }

  Future<List<PeriodPoint>> salesByYear(DateTime from, DateTime to) async {
    final invoices = await _salesInRange(from, to);
    final totals = <int, int>{};
    for (final invoice in invoices) {
      final j = Jalali.fromDateTime(invoice.invoiceDate);
      totals[j.year] = (totals[j.year] ?? 0) + invoice.total;
    }
    final years = totals.keys.toList()..sort();
    return [
      for (final year in years)
        PeriodPoint(label: 'سال ${toFa(year.toString())}', value: totals[year] ?? 0),
    ];
  }

  // ── خرید روزانه/ماهانه/سالانه ──
  Future<List<PeriodPoint>> purchasesByDay(DateTime from, DateTime to) async {
    final purchases = await _purchasesInRange(from, to);
    final buckets = <String, int>{};
    final order = <String>[];
    final labels = <String, String>{};
    var day = DateTime(from.year, from.month, from.day);
    final last = DateTime(to.year, to.month, to.day);
    while (!day.isAfter(last)) {
      final key = '${day.year}-${day.month}-${day.day}';
      buckets[key] = 0;
      order.add(key);
      labels[key] = formatJalaliShort(day);
      day = day.add(const Duration(days: 1));
    }
    for (final purchase in purchases) {
      final key =
          '${purchase.purchaseDate.year}-${purchase.purchaseDate.month}-${purchase.purchaseDate.day}';
      if (buckets.containsKey(key)) {
        buckets[key] = buckets[key]! + purchase.total;
      }
    }
    return [for (final key in order) PeriodPoint(label: labels[key]!, value: buckets[key]!)];
  }

  Future<List<PeriodPoint>> purchasesByMonth(DateTime from, DateTime to) async {
    final purchases = await _purchasesInRange(from, to);
    return _groupMonthly(purchases.map((e) => (e.purchaseDate, e.total)).toList());
  }

  // ── پرفروش‌ترین / کم‌فروش‌ترین / سود ناخالص هر کالا ──
  Future<List<ProductSalesRow>> productSales(
    DateTime from,
    DateTime to, {
    bool ascending = false,
    int limit = 10,
    String? productId,
  }) async {
    final rows = await _db.select(_db.salesInvoiceItems).join([
      innerJoin(_db.salesInvoices,
          _db.salesInvoices.id.equalsExp(_db.salesInvoiceItems.invoiceId)),
      innerJoin(
          _db.products, _db.products.id.equalsExp(_db.salesInvoiceItems.productId)),
    ])
      ..where(_db.salesInvoices.invoiceDate.isBiggerOrEqualValue(from) &
          _db.salesInvoices.invoiceDate.isSmallerThanValue(to) &
          _db.salesInvoices.status.isNotIn(const ['cancelled']))
      ..groupBy([_db.salesInvoiceItems.productId]);
    final qtySum = _db.salesInvoiceItems.quantity.sum();
    final salesSum = _db.salesInvoiceItems.lineTotal.sum();
    final costSum = _db.salesInvoiceItems.lineCost.sum();
    rows.addColumns([qtySum, salesSum, costSum]);
    final result = (await rows.get())
        .map((row) => ProductSalesRow(
              productId: row.readTable(_db.salesInvoiceItems).productId,
              productName: row.readTable(_db.products).name,
              quantity: row.read(qtySum) ?? 0,
              sales: row.read(salesSum) ?? 0,
              cost: row.read(costSum) ?? 0,
            ))
        .where((row) => productId == null || row.productId == productId)
        .toList();
    result.sort((a, b) =>
        ascending ? (a.sales.compareTo(b.sales)) : (b.sales.compareTo(a.sales)));
    return result.take(limit).toList();
  }

  /// سود ناخالص هر فاکتور در یک بازه
  Future<List<(SalesInvoice, int)>> invoiceProfits(DateTime from, DateTime to) async {
    final invoices = await _salesInRange(from, to);
    invoices.sort((a, b) => b.invoiceNumber.compareTo(a.invoiceNumber));
    return [
      for (final invoice in invoices)
        (invoice, (invoice.total - invoice.taxAmount) - invoice.costAmount),
    ];
  }

  // ── فروش هر مشتری / خرید از هر تأمین‌کننده ──
  Future<List<PersonSalesRow>> salesByCustomer(DateTime from, DateTime to) async {
    final query = _db.select(_db.salesInvoices).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.salesInvoices.customerId)),
    ])
      ..where(_db.salesInvoices.invoiceDate.isBiggerOrEqualValue(from) &
          _db.salesInvoices.invoiceDate.isSmallerThanValue(to) &
          _db.salesInvoices.status.isNotIn(const ['cancelled']))
      ..groupBy([_db.salesInvoices.customerId]);
    final countExp = _db.salesInvoices.id.count();
    final sumExp = _db.salesInvoices.total.sum();
    query.addColumns([countExp, sumExp]);
    final rows = await query.get();
    final result = rows
        .map((row) => PersonSalesRow(
              personId: row.readTable(_db.salesInvoices).customerId,
              personName:
                  row.readTableOrNull(_db.persons)?.name ?? 'مشتری متفرقه',
              invoiceCount: row.read(countExp) ?? 0,
              total: row.read(sumExp) ?? 0,
            ))
        .toList();
    result.sort((a, b) => b.total.compareTo(a.total));
    return result;
  }

  Future<List<PersonSalesRow>> purchasesBySupplier(DateTime from, DateTime to) async {
    final query = _db.select(_db.purchases).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.purchases.supplierId)),
    ])
      ..where(_db.purchases.purchaseDate.isBiggerOrEqualValue(from) &
          _db.purchases.purchaseDate.isSmallerThanValue(to) &
          _db.purchases.status.isNotIn(const ['cancelled']))
      ..groupBy([_db.purchases.supplierId]);
    final countExp = _db.purchases.id.count();
    final sumExp = _db.purchases.total.sum();
    query.addColumns([countExp, sumExp]);
    final rows = await query.get();
    final result = rows
        .map((row) => PersonSalesRow(
              personId: row.readTable(_db.purchases).supplierId,
              personName:
                  row.readTableOrNull(_db.persons)?.name ?? 'خرید متفرقه',
              invoiceCount: row.read(countExp) ?? 0,
              total: row.read(sumExp) ?? 0,
            ))
        .toList();
    result.sort((a, b) => b.total.compareTo(a.total));
    return result;
  }

  // ── کالاهای بدون گردش فروش در بازه ──
  Future<List<Product>> productsWithoutSales(DateTime from, DateTime to) async {
    final soldIds = await (_db.select(_db.salesInvoiceItems).join([
      innerJoin(_db.salesInvoices,
          _db.salesInvoices.id.equalsExp(_db.salesInvoiceItems.invoiceId)),
    ])
          ..where(_db.salesInvoices.invoiceDate.isBiggerOrEqualValue(from) &
              _db.salesInvoices.invoiceDate.isSmallerThanValue(to) &
              _db.salesInvoices.status.isNotIn(const ['cancelled'])))
        .get();
    final sold = {for (final row in soldIds) row.readTable(_db.salesInvoiceItems).productId};
    final products = await (_db.select(_db.products)
          ..where((p) => p.isActive.equals(true)))
        .get();
    return products.where((p) => !sold.contains(p.id)).toList();
  }

  // ── برگشت از فروش / برگشت از خرید ──
  Future<List<ReturnRow>> saleReturns(DateTime from, DateTime to) async {
    final query = _db.select(_db.saleReturns).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.saleReturns.personId)),
      innerJoin(_db.salesInvoices,
          _db.salesInvoices.id.equalsExp(_db.saleReturns.saleInvoiceId)),
    ])
      ..where(_db.saleReturns.returnDate.isBiggerOrEqualValue(from) &
          _db.saleReturns.returnDate.isSmallerThanValue(to))
      ..orderBy([OrderingTerm.desc(_db.saleReturns.returnDate)]);
    final rows = await query.get();
    final result = <ReturnRow>[];
    for (final row in rows) {
      final returnRow = row.readTable(_db.saleReturns);
      final items = await (_db.select(_db.saleReturnItems)
            ..where((i) => i.returnId.equals(returnRow.id)))
          .get();
      final value = items.fold<int>(
          0, (sum, item) => sum + (item.quantity * item.unitReturnPrice).round());
      result.add(ReturnRow(
        number: returnRow.returnNumber,
        date: returnRow.returnDate,
        personName: row.readTableOrNull(_db.persons)?.name ??
            'فاکتور ${toFa(row.readTable(_db.salesInvoices).invoiceNumber.toString())}',
        value: value,
        cashPart: returnRow.refundAmount,
        reason: returnRow.reason,
      ));
    }
    return result;
  }

  Future<List<ReturnRow>> purchaseReturns(DateTime from, DateTime to) async {
    final query = _db.select(_db.purchaseReturns).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.purchaseReturns.personId)),
      innerJoin(
          _db.purchases, _db.purchases.id.equalsExp(_db.purchaseReturns.purchaseId)),
    ])
      ..where(_db.purchaseReturns.returnDate.isBiggerOrEqualValue(from) &
          _db.purchaseReturns.returnDate.isSmallerThanValue(to))
      ..orderBy([OrderingTerm.desc(_db.purchaseReturns.returnDate)]);
    final rows = await query.get();
    final result = <ReturnRow>[];
    for (final row in rows) {
      final returnRow = row.readTable(_db.purchaseReturns);
      final items = await (_db.select(_db.purchaseReturnItems)
            ..where((i) => i.returnId.equals(returnRow.id)))
          .get();
      final value = items.fold<int>(
          0, (sum, item) => sum + (item.quantity * item.unitReturnPrice).round());
      result.add(ReturnRow(
        number: returnRow.returnNumber,
        date: returnRow.returnDate,
        personName: row.readTableOrNull(_db.persons)?.name ??
            'خرید ${toFa(row.readTable(_db.purchases).invoiceNumber.toString())}',
        value: value,
        cashPart: returnRow.cashReceived,
        reason: returnRow.reason,
      ));
    }
    return result;
  }

  // ── فروش اعتباری (فاکتورهای تسویه‌نشده) ──
  Future<List<SaleInvoiceView>> creditSales({DateTime? from, DateTime? to}) async {
    final query = _db.select(_db.salesInvoices).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.salesInvoices.customerId)),
    ])
      ..where(_db.salesInvoices.status.isIn(const ['unpaid', 'partial']))
      ..orderBy([OrderingTerm.desc(_db.salesInvoices.invoiceDate)]);
    if (from != null) {
      query.where(_db.salesInvoices.invoiceDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query.where(_db.salesInvoices.invoiceDate.isSmallerThanValue(to));
    }
    final rows = await query.get();
    return rows
        .map((row) => SaleInvoiceView(
              invoice: row.readTable(_db.salesInvoices),
              customerName:
                  row.readTableOrNull(_db.persons)?.name ?? 'مشتری متفرقه',
            ))
        .toList();
  }

  // ── مانده مطالبات (از اسناد) ──
  Future<List<PersonBalance>> receivables() async {
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.select(_db.persons).join([
      leftOuterJoin(
          _db.journalLines, _db.journalLines.personId.equalsExp(_db.persons.id)),
    ])
      ..groupBy([_db.persons.id]);
    final rows = await query.get();
    final result = rows.map((row) {
      final person = row.readTable(_db.persons);
      final balance =
          ((row.read(debitSum) ?? 0) - (row.read(creditSum) ?? 0)).toInt();
      return PersonBalance(person: person, balance: balance);
    }).toList();
    result.retainWhere((b) => b.balance > 0);
    result.sort((a, b) => b.balance.compareTo(a.balance));
    return result;
  }

  // ── ارزش موجودی انبار (میانگین موزون × موجودی) ──
  Future<List<InventoryValueRow>> inventoryValuation() async {
    final query = _db.select(_db.products).join([
      leftOuterJoin(_db.units, _db.units.id.equalsExp(_db.products.unitId)),
      leftOuterJoin(_db.inventoryMovements,
          _db.inventoryMovements.productId.equalsExp(_db.products.id)),
    ])
      ..where(_db.products.isActive.equals(true))
      ..groupBy([_db.products.id]);
    final qtyExp = _db.inventoryMovements.quantity.sum();
    query.addColumns([qtyExp]);
    final rows = await query.get();
    final result = <InventoryValueRow>[];
    for (final row in rows) {
      final product = row.readTable(_db.products);
      final qty = row.read(qtyExp) ?? 0.0;
      if (qty <= 0) continue;
      final avg = await _inventory.weightedAverageCost(product.id);
      result.add(InventoryValueRow(
        productName: product.name,
        quantity: qty,
        unitName: row.readTableOrNull(_db.units)?.name ?? '',
        averageCost: avg.round(),
        value: (qty * avg).round(),
      ));
    }
    result.sort((a, b) => b.value.compareTo(a.value));
    return result;
  }

  // ── ابزارهای داخلی ──
  Future<List<SalesInvoice>> _salesInRange(DateTime from, DateTime to) {
    return (_db.select(_db.salesInvoices)
          ..where((s) =>
              s.invoiceDate.isBiggerOrEqualValue(from) &
              s.invoiceDate.isSmallerThanValue(to) &
              s.status.isNotIn(const ['cancelled'])))
        .get();
  }

  Future<List<Purchase>> _purchasesInRange(DateTime from, DateTime to) {
    return (_db.select(_db.purchases)
          ..where((p) =>
              p.purchaseDate.isBiggerOrEqualValue(from) &
              p.purchaseDate.isSmallerThanValue(to) &
              p.status.isNotIn(const ['cancelled'])))
        .get();
  }

  List<PeriodPoint> _groupMonthly(List<(DateTime, int)> entries) {
    const monthNames = [
      'فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور',
      'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند',
    ];
    final totals = <String, int>{};
    final counts = <String, int>{};
    final order = <String>[];
    final labels = <String, String>{};
    for (final (date, value) in entries) {
      final j = Jalali.fromDateTime(date);
      final key = '${j.year}-${j.month}';
      totals[key] = (totals[key] ?? 0) + value;
      counts[key] = (counts[key] ?? 0) + 1;
      if (!order.contains(key)) {
        order.add(key);
        labels[key] = '${monthNames[j.month - 1]} ${toFa(j.year.toString())}';
      }
    }
    order.sort();
    return [
      for (final key in order)
        PeriodPoint(
          label: labels[key]!,
          value: totals[key] ?? 0,
          count: counts[key] ?? 0,
        ),
    ];
  }
}
