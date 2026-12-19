import 'package:drift/drift.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../../core/utils/persian_utils.dart';
import '../database/app_database.dart';
import '../finance_models.dart';
import '../models.dart';
import 'accounting_repository.dart';
import 'inventory_repository.dart';
import 'transactions_repository.dart';

// ─────────────────────────────────────────────────────────────
// وضعیت فاکتور — برای فروش و خرید مشترک است
// ─────────────────────────────────────────────────────────────
enum SaleStatus { paid, partial, unpaid, cancelled }

extension SaleStatusX on SaleStatus {
  String get code => switch (this) {
        SaleStatus.paid => 'paid',
        SaleStatus.partial => 'partial',
        SaleStatus.unpaid => 'unpaid',
        SaleStatus.cancelled => 'cancelled',
      };

  /// برچسب طبق اصطلاح فاکتورها (بند ۶ پرامپت مرحله ۴)
  String get label => switch (this) {
        SaleStatus.paid => 'تسویه‌شده',
        SaleStatus.partial => 'تسویه جزئی',
        SaleStatus.unpaid => 'پرداخت‌نشده',
        SaleStatus.cancelled => 'لغوشده',
      };

  static SaleStatus fromCode(String code) => switch (code) {
        'paid' => SaleStatus.paid,
        'partial' => SaleStatus.partial,
        'unpaid' => SaleStatus.unpaid,
        'cancelled' => SaleStatus.cancelled,
        _ => SaleStatus.unpaid,
      };
}

// ─────────────────────────────────────────────────────────────
// ورودی‌ها و مدل‌های نمایشی
// ─────────────────────────────────────────────────────────────
class SaleItemInput {
  const SaleItemInput({
    required this.productId,
    required this.quantity,
    required this.unitPrice,
    this.lineDiscount = 0,
    this.lineTax = 0,
  });

  final String productId;
  final double quantity;
  final int unitPrice;
  final int lineDiscount;
  final int lineTax;

  int get lineTotal => (quantity * unitPrice).round() - lineDiscount + lineTax;
}

class SaleInvoiceInput {
  const SaleInvoiceInput({
    required this.items,
    required this.date,
    this.customerId,
    this.discount = 0,
    this.taxAmount = 0,
    this.paidAmount = 0,
    this.financialAccountId,
    this.paymentMethod,
    this.notes,
    this.allowOverCredit = false,
  });

  final List<SaleItemInput> items;
  final String? customerId;
  final int discount;
  final int taxAmount;
  final int paidAmount;
  final String? financialAccountId;
  final PaymentMethod? paymentMethod;
  final DateTime date;
  final String? notes;

  /// فروش نسیه بالاتر از سقف اعتبار فقط با تأیید کاربر
  final bool allowOverCredit;
}

class SaleInvoiceView {
  const SaleInvoiceView({required this.invoice, required this.customerName});

  final SalesInvoice invoice;
  final String customerName;

  SaleStatus get status => SaleStatusX.fromCode(invoice.status);
  int get remaining => invoice.status == SaleStatus.cancelled.code
      ? 0
      : invoice.total - invoice.paidAmount;

  /// فروش خالص (بدون مالیات) برای محاسبه سود
  int get netSales => invoice.total - invoice.taxAmount;
}

class SaleItemView {
  const SaleItemView({
    required this.item,
    required this.productName,
    required this.unitName,
  });

  final SalesInvoiceItem item;
  final String productName;
  final String unitName;
}

/// آمار فروش یک بازه (امروز/ماه) — فروش خالص بدون مالیات
class SalesTodayStats {
  const SalesTodayStats({
    this.invoiceCount = 0,
    this.totalSales = 0,
    this.totalCost = 0,
  });

  final int invoiceCount;
  final int totalSales;
  final int totalCost;

  /// سود ناخالص = فروش خالص − بهای تمام‌شده
  int get profit => totalSales - totalCost;
}

/// یک نقطه نمودار فروش
class SalesPoint {
  const SalesPoint({required this.label, required this.value, this.detail});

  final String label;
  final int value;
  final String? detail;
}

/// سری‌های نمودار: هفت روز و شش ماه گذشته
class SalesSeries {
  const SalesSeries({required this.weekly, required this.monthly});

  final List<SalesPoint> weekly;
  final List<SalesPoint> monthly;
}

// ─────────────────────────────────────────────────────────────
// ورودی برگشت از فروش
// ─────────────────────────────────────────────────────────────
class SaleReturnItemInput {
  const SaleReturnItemInput({
    required this.saleItemId,
    required this.productId,
    required this.quantity,
    this.defective = false,
  });

  final String saleItemId;
  final String productId;
  final double quantity;
  final bool defective;
}

class SaleReturnInput {
  const SaleReturnInput({
    required this.saleInvoiceId,
    required this.items,
    required this.date,
    this.reason,
    this.refundAmount = 0,
    this.financialAccountId,
    this.notes,
  });

  final String saleInvoiceId;
  final List<SaleReturnItemInput> items;
  final DateTime date;
  final String? reason;
  final int refundAmount;
  final String? financialAccountId;
  final String? notes;
}

class SaleReturnView {
  const SaleReturnView({required this.returnRow, required this.items});

  final SaleReturn returnRow;
  final List<SaleReturnItem> items;

  int get returnedValue => items.fold(
      0, (sum, item) => sum + (item.quantity * item.unitReturnPrice).round());
}

// ─────────────────────────────────────────────────────────────
// مخزن فروش — هر فاکتور هم‌زمان گردش انبار و سند دوطرفه می‌سازد
// بهای تمام‌شده: میانگین موزون متحرک (مرحله ۴)
// ─────────────────────────────────────────────────────────────
class SalesRepository {
  SalesRepository(
      this._db, this._accounting, this._inventory, this._transactions);

  final AppDatabase _db;
  final AccountingRepository _accounting;
  final InventoryRepository _inventory;
  final TransactionsRepository _transactions;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── ثبت فاکتور فروش (اتمیک: فاکتور + ردیف‌ها + گردش انبار + سند) ──
  Future<String> createInvoice(SaleInvoiceInput input) async {
    if (input.items.isEmpty) {
      throw FinanceValidationException('حداقل یک کالا به فاکتور اضافه کنید.');
    }
    for (final item in input.items) {
      if (item.quantity <= 0) {
        throw FinanceValidationException('تعداد کالا باید بیشتر از صفر باشد.');
      }
      if (item.unitPrice < 0 || item.lineDiscount < 0 || item.lineTax < 0) {
        throw FinanceValidationException(
            'قیمت، تخفیف و مالیات نمی‌توانند منفی باشند.');
      }
    }
    final subtotal = input.items.fold<int>(
        0, (sum, item) => sum + (item.quantity * item.unitPrice).round());
    if (input.discount < 0 || input.discount > subtotal) {
      throw FinanceValidationException(
          'تخفیف نمی‌تواند منفی یا بیشتر از مبلغ کالاها باشد.');
    }
    if (input.taxAmount < 0) {
      throw FinanceValidationException('مالیات نمی‌تواند منفی باشد.');
    }
    final total = subtotal - input.discount + input.taxAmount;
    final paid = input.paidAmount;
    if (paid < 0 || paid > total) {
      throw FinanceValidationException(
          'مبلغ پرداخت‌شده نمی‌تواند منفی یا بیشتر از مبلغ فاکتور باشد.');
    }
    final unpaid = total - paid;
    final customerId =
        (input.customerId == null || input.customerId!.trim().isEmpty)
            ? null
            : input.customerId;
    if (unpaid > 0 && customerId == null) {
      throw FinanceValidationException(
          'برای فروش نسیه ابتدا مشتری را انتخاب کنید.');
    }
    if (paid > 0 && input.financialAccountId == null) {
      throw FinanceValidationException('حساب دریافت‌کننده وجه را انتخاب کنید.');
    }

    return _db.transaction(() async {
      final ids = input.items.map((e) => e.productId).toSet().toList();
      final products =
          await (_db.select(_db.products)..where((p) => p.id.isIn(ids))).get();
      final byId = {for (final product in products) product.id: product};

      // کنترل موجودی پلکانی + حداقل قیمت فروش مجاز
      final plan = <(SaleItemInput, double)>[];
      final runningStock = <String, double>{};
      for (final item in input.items) {
        final product = byId[item.productId];
        if (product == null) {
          throw FinanceValidationException('کالای انتخاب‌شده یافت نشد.');
        }
        if (!product.isActive) {
          throw FinanceValidationException(
              'کالای «${product.name}» غیرفعال است.');
        }
        if (product.minSalePrice > 0 && item.unitPrice < product.minSalePrice) {
          throw FinanceValidationException(
            'قیمت فروش «${product.name}» کمتر از حداقل مجاز (${formatMoney(product.minSalePrice)}) است.',
          );
        }
        var before = runningStock[item.productId];
        if (before == null) {
          before = await _inventory.currentStock(item.productId);
        }
        if (item.quantity > before + 1e-9) {
          throw FinanceValidationException(
            'موجودی «${product.name}» کافی نیست؛ موجودی فعلی: ${formatQty(before)}',
          );
        }
        runningStock[item.productId] = before - item.quantity;
        plan.add((item, before));
      }

      // سقف اعتبار مشتری (بند ۱۰)
      if (unpaid > 0 && customerId != null) {
        final customer = await (_db.select(_db.persons)
              ..where((p) => p.id.equals(customerId)))
            .getSingleOrNull();
        if (customer == null) {
          throw FinanceValidationException('مشتری یافت نشد.');
        }
        if (customer.creditLimit != null && customer.creditLimit! > 0) {
          final currentDebt = await _personDebit(customerId);
          final wouldBe = currentDebt + unpaid;
          if (wouldBe > customer.creditLimit! && !input.allowOverCredit) {
            throw FinanceValidationException(
              'سقف اعتبار «${customer.name}» عبور می‌کند؛ سقف: ${formatMoney(customer.creditLimit!)} — بدهی پس از فروش: ${formatMoney(wouldBe)}',
            );
          }
        }
      }

      // میانگین موزون متحرک هر کالا — خروج با میانگین، میانگین را تغییر نمی‌دهد
      // بنابراین یک محاسبه برای همه ردیف‌های همان کالا کافی است.
      final avgCost = <String, double>{};
      for (final productId in ids) {
        avgCost[productId] = await _inventory.weightedAverageCost(productId);
      }
      final cost = input.items.fold<int>(
        0,
        (sum, item) => sum + (item.quantity * avgCost[item.productId]!).round(),
      );

      // شماره فاکتور یکتا و پیوسته
      final maxExp = _db.salesInvoices.invoiceNumber.max();
      final numberRow = await (_db.selectOnly(_db.salesInvoices)
            ..addColumns([maxExp]))
          .getSingle();
      final number = (numberRow.read(maxExp) ?? 0) + 1;

      final id = _uuid.v4();
      final now = DateTime.now();
      final status = paid >= total
          ? SaleStatus.paid.code
          : (paid > 0 ? SaleStatus.partial.code : SaleStatus.unpaid.code);
      final overCreditNote = (input.allowOverCredit && unpaid > 0)
          ? 'فروش بالای سقف اعتبار با تأیید کاربر'
          : null;

      await _db.into(_db.salesInvoices).insert(SalesInvoicesCompanion(
            id: Value(id),
            invoiceNumber: Value(number),
            customerId:
                customerId == null ? const Value.absent() : Value(customerId),
            invoiceDate: Value(input.date),
            subtotal: Value(subtotal),
            discount: Value(input.discount),
            taxAmount: Value(input.taxAmount),
            total: Value(total),
            costAmount: Value(cost),
            paidAmount: Value(paid),
            status: Value(status),
            paymentMethod: input.paymentMethod == null
                ? const Value.absent()
                : Value(input.paymentMethod!.code),
            financialAccountId: input.financialAccountId == null
                ? const Value.absent()
                : Value(input.financialAccountId!),
            notes: _mergeNotes(input.notes, overCreditNote) == null
                ? const Value.absent()
                : Value(_mergeNotes(input.notes, overCreditNote)!),
            createdAt: Value(now),
            updatedAt: Value(now),
          ));

      for (final item in input.items) {
        await _db.into(_db.salesInvoiceItems).insert(SalesInvoiceItemsCompanion(
              id: Value(_uuid.v4()),
              invoiceId: Value(id),
              productId: Value(item.productId),
              quantity: Value(item.quantity),
              unitPrice: Value(item.unitPrice),
              lineDiscount: Value(item.lineDiscount),
              lineTax: Value(item.lineTax),
              lineTotal: Value(item.lineTotal),
              lineCost:
                  Value((item.quantity * avgCost[item.productId]!).round()),
            ));
      }

      // گردش خروج انبار برای هر ردیف — موجودی فقط با گردش تغییر می‌کند.
      for (final (item, before) in plan) {
        await _inventory.insertMovement(
          productId: item.productId,
          type: MovementType.exit,
          operationCode: 'sale',
          delta: -item.quantity,
          qtyBefore: before,
          qtyAfter: before - item.quantity,
          unitPrice: item.unitPrice,
          note: 'فروش فاکتور شماره ${toFa(number.toString())}',
          referenceId: id,
          createdAt: input.date,
        );
      }

      // سند دوطرفه فروش: دریافت وجه / طلب مشتری در برابر درآمد + بهای تمام‌شده
      final lines = <LineSpec>[];
      if (paid > 0) {
        final gl = await _financialGl(input.financialAccountId!);
        lines.add(LineSpec(
          accountId: gl.id,
          debit: paid,
          description: 'دریافت وجه بابت فاکتور فروش',
        ));
      }
      if (unpaid > 0) {
        final receivable =
            await _accounting.accountByCode(DefaultAccounts.receivable);
        lines.add(LineSpec(
          accountId: receivable.id,
          debit: unpaid,
          personId: customerId,
          description: 'طلب بابت فاکتور فروش',
        ));
      }
      final revenue =
          await _accounting.accountByCode(DefaultAccounts.salesRevenue);
      lines.add(LineSpec(
        accountId: revenue.id,
        credit: total,
        description: 'درآمد فروش فاکتور شماره ${toFa(number.toString())}',
      ));
      if (cost > 0) {
        final cogs = await _accounting.accountByCode(DefaultAccounts.cogs);
        final inventoryAccount =
            await _accounting.accountByCode(DefaultAccounts.inventoryGoods);
        lines.add(LineSpec(
          accountId: cogs.id,
          debit: cost,
          description: 'بهای تمام‌شده کالای فروش‌رفته (میانگین موزون)',
        ));
        lines.add(LineSpec(
          accountId: inventoryAccount.id,
          credit: cost,
          description: 'کاهش موجودی کالا',
        ));
      }
      await _accounting.postEntry(
        date: input.date,
        description: 'فروش فاکتور شماره ${toFa(number.toString())}',
        operationRef: 'sales-invoice:$id',
        lines: lines,
      );
      return id;
    });
  }

  // ── ابطال فاکتور: سند اصلاحی + برگشت موجودی؛ سوابق حفظ می‌شود ──
  Future<void> cancelInvoice(String invoiceId, {String? reason}) {
    return _db.transaction(() async {
      final invoice = await (_db.select(_db.salesInvoices)
            ..where((s) => s.id.equals(invoiceId)))
          .getSingleOrNull();
      if (invoice == null) {
        throw FinanceValidationException('فاکتور یافت نشد.');
      }
      if (invoice.status == SaleStatus.cancelled.code) {
        throw FinanceValidationException('این فاکتور قبلاً باطل شده است.');
      }
      final items = await (_db.select(_db.salesInvoiceItems)
            ..where((i) => i.invoiceId.equals(invoiceId)))
          .get();

      final lines = <LineSpec>[];
      if (invoice.paidAmount > 0 && invoice.financialAccountId != null) {
        final gl = await _financialGl(invoice.financialAccountId!);
        lines.add(LineSpec(
          accountId: gl.id,
          credit: invoice.paidAmount,
          description: 'برگشت وجه ابطال فاکتور',
        ));
      }
      final unpaid = invoice.total - invoice.paidAmount;
      if (unpaid > 0) {
        final receivable =
            await _accounting.accountByCode(DefaultAccounts.receivable);
        lines.add(LineSpec(
          accountId: receivable.id,
          credit: unpaid,
          personId: invoice.customerId,
          description: 'ابطال طلب فاکتور',
        ));
      }
      final revenue =
          await _accounting.accountByCode(DefaultAccounts.salesRevenue);
      lines.add(LineSpec(
        accountId: revenue.id,
        debit: invoice.total,
        description: 'ابطال درآمد فاکتور',
      ));
      if (invoice.costAmount > 0) {
        final cogs = await _accounting.accountByCode(DefaultAccounts.cogs);
        final inventoryAccount =
            await _accounting.accountByCode(DefaultAccounts.inventoryGoods);
        lines.add(LineSpec(
          accountId: cogs.id,
          credit: invoice.costAmount,
          description: 'برگشت بهای تمام‌شده',
        ));
        lines.add(LineSpec(
          accountId: inventoryAccount.id,
          debit: invoice.costAmount,
          description: 'برگشت موجودی کالا',
        ));
      }
      await _accounting.postEntry(
        date: DateTime.now(),
        description:
            'ابطال فاکتور شماره ${toFa(invoice.invoiceNumber.toString())}${reason == null || reason.trim().isEmpty ? '' : ' — $reason'}',
        operationRef: 'sales-invoice-cancel:$invoiceId',
        lines: lines,
      );

      for (final item in items) {
        final before = await _inventory.currentStock(item.productId);
        await _inventory.insertMovement(
          productId: item.productId,
          type: MovementType.returned,
          operationCode: 'saleCancel',
          delta: item.quantity,
          qtyBefore: before,
          qtyAfter: before + item.quantity,
          note:
              'برگشت موجودی بابت ابطال فاکتور شماره ${toFa(invoice.invoiceNumber.toString())}',
          referenceId: invoiceId,
          createdAt: DateTime.now(),
        );
      }

      await (_db.update(_db.salesInvoices)
            ..where((s) => s.id.equals(invoiceId)))
          .write(SalesInvoicesCompanion(
        status: Value(SaleStatus.cancelled.code),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  // ── ثبت دریافت بابت فاکتور (صندوق و مانده مشتری خودش به‌روز می‌شود) ──
  Future<void> registerInvoicePayment({
    required String invoiceId,
    required String financialAccountId,
    required int amount,
    required PaymentMethod method,
    DateTime? date,
    String? trackingNumber,
  }) {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ دریافتی باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final invoice = await (_db.select(_db.salesInvoices)
            ..where((s) => s.id.equals(invoiceId)))
          .getSingleOrNull();
      if (invoice == null) {
        throw FinanceValidationException('فاکتور یافت نشد.');
      }
      if (invoice.status == SaleStatus.cancelled.code) {
        throw FinanceValidationException('فاکتور باطل‌شده قابل تسویه نیست.');
      }
      final remaining = invoice.total - invoice.paidAmount;
      if (amount > remaining) {
        throw FinanceValidationException(
          'مبلغ بیشتر از مانده فاکتور است؛ مانده: ${formatMoney(remaining)}',
        );
      }
      if (invoice.customerId == null) {
        throw FinanceValidationException('این فاکتور مشتری ثبت‌شده ندارد.');
      }
      await _transactions.registerReceipt(
        personId: invoice.customerId!,
        financialAccountId: financialAccountId,
        amount: amount,
        date: date ?? DateTime.now(),
        method: method,
        trackingNumber: trackingNumber,
        description:
            'دریافت بابت فاکتور شماره ${toFa(invoice.invoiceNumber.toString())}',
      );
      final newPaid = invoice.paidAmount + amount;
      await (_db.update(_db.salesInvoices)
            ..where((s) => s.id.equals(invoiceId)))
          .write(SalesInvoicesCompanion(
        paidAmount: Value(newPaid),
        status: Value(newPaid >= invoice.total
            ? SaleStatus.paid.code
            : SaleStatus.partial.code),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  // ── برگشت از فروش (بند ۷) — سند معکوس + ورود مجدد کالا ──
  Future<String> createSaleReturn(SaleReturnInput input) {
    return _db.transaction(() async {
      final invoice = await (_db.select(_db.salesInvoices)
            ..where((s) => s.id.equals(input.saleInvoiceId)))
          .getSingleOrNull();
      if (invoice == null) {
        throw FinanceValidationException('فاکتور فروش یافت نشد.');
      }
      if (invoice.status == SaleStatus.cancelled.code) {
        throw FinanceValidationException('فاکتور باطل‌شده قابل برگشت نیست.');
      }
      if (input.items.isEmpty) {
        throw FinanceValidationException(
            'حداقل یک کالا برای برگشت انتخاب کنید.');
      }
      final invoiceItems = await (_db.select(_db.salesInvoiceItems)
            ..where((i) => i.invoiceId.equals(input.saleInvoiceId)))
          .get();
      final itemsById = {for (final item in invoiceItems) item.id: item};

      // تعداد برگشتی ≤ تعداد فروش منهای برگشت‌های قبلی
      final alreadyReturned = <String, double>{};
      for (final invoiceItem in invoiceItems) {
        final returnedQtyExp = _db.saleReturnItems.quantity.sum();
        final query = _db.selectOnly(_db.saleReturnItems)
          ..addColumns([returnedQtyExp])
          ..where(_db.saleReturnItems.saleItemId.equals(invoiceItem.id));
        final row = await query.getSingle();
        alreadyReturned[invoiceItem.id] = row.read(returnedQtyExp) ?? 0;
      }
      for (final item in input.items) {
        final sold = itemsById[item.saleItemId];
        if (sold == null) {
          throw FinanceValidationException(
              'ردیف کالا به این فاکتور تعلق ندارد.');
        }
        if (item.quantity <= 0) {
          throw FinanceValidationException(
              'تعداد برگشتی باید بیشتر از صفر باشد.');
        }
        final remainingQty =
            sold.quantity - (alreadyReturned[item.saleItemId] ?? 0);
        if (item.quantity > remainingQty + 1e-9) {
          throw FinanceValidationException(
            'تعداد برگشتی بیش از حد مجاز است؛ حداکثر مجاز: ${formatQty(remainingQty)}',
          );
        }
      }

      // ارزش قابل استرداد و کنترل وجه مستردشده
      final returnableValue = input.items.fold<int>(
        0,
        (sum, item) =>
            sum +
            ((itemsById[item.saleItemId]!.unitPrice) * item.quantity).round(),
      );
      if (input.refundAmount < 0 || input.refundAmount > returnableValue) {
        throw FinanceValidationException(
            'مبلغ مستردشده نمی‌تواند منفی یا بیشتر از ارزش برگشت باشد.');
      }
      if (invoice.customerId == null && input.refundAmount != returnableValue) {
        throw FinanceValidationException(
            'برای فاکتور بدون مشتری، کل مبلغ برگشت باید نقداً مسترد شود.');
      }
      if (input.refundAmount > 0 && input.financialAccountId == null) {
        throw FinanceValidationException(
            'حساب پرداخت‌کننده وجه مستردشده را انتخاب کنید.');
      }

      // میانگین بهای لحظه برگشت (بازگشت ارزش به انبار با همان میانگین)
      final productIds = input.items.map((e) => e.productId).toSet().toList();
      final avgCost = <String, double>{};
      for (final productId in productIds) {
        avgCost[productId] = await _inventory.weightedAverageCost(productId);
      }

      final returnId = _uuid.v4();
      final now = DateTime.now();
      final maxExp = _db.saleReturns.returnNumber.max();
      final numberRow = await (_db.selectOnly(_db.saleReturns)
            ..addColumns([maxExp]))
          .getSingle();
      final number = (numberRow.read(maxExp) ?? 0) + 1;

      var goodsValue = 0;
      var scrapValue = 0;
      for (final item in input.items) {
        final cost = (item.quantity * avgCost[item.productId]!).round();
        if (item.defective) {
          scrapValue += cost;
        } else {
          goodsValue += cost;
        }
        await _db.into(_db.saleReturnItems).insert(SaleReturnItemsCompanion(
              id: Value(_uuid.v4()),
              returnId: Value(returnId),
              saleItemId: Value(item.saleItemId),
              productId: Value(item.productId),
              quantity: Value(item.quantity),
              defective: Value(item.defective),
              unitReturnPrice: Value(itemsById[item.saleItemId]!.unitPrice),
              costAtReturn: Value(cost),
            ));
      }
      await _db.into(_db.saleReturns).insert(SaleReturnsCompanion(
            id: Value(returnId),
            returnNumber: Value(number),
            saleInvoiceId: Value(input.saleInvoiceId),
            personId: invoice.customerId == null
                ? const Value.absent()
                : Value(invoice.customerId!),
            returnDate: Value(input.date),
            reason: input.reason == null || input.reason!.trim().isEmpty
                ? const Value.absent()
                : Value(input.reason!.trim()),
            refundAmount: Value(input.refundAmount),
            financialAccountId: input.financialAccountId == null
                ? const Value.absent()
                : Value(input.financialAccountId!),
            notes: _mergeNotes(input.notes, null) == null
                ? const Value.absent()
                : Value(_mergeNotes(input.notes, null)!),
            createdAt: Value(now),
          ));

      // گردش انبار: کالای سالم برمی‌گردد؛ معیوب برمی‌گردد و بلافاصله ضایعات می‌شود
      final currentStocks = <String, double>{};
      for (final item in input.items) {
        var before = currentStocks[item.productId];
        if (before == null) {
          before = await _inventory.currentStock(item.productId);
        }
        currentStocks[item.productId] = before + item.quantity;
        await _inventory.insertMovement(
          productId: item.productId,
          type: MovementType.returned,
          operationCode: 'saleReturn',
          delta: item.quantity,
          qtyBefore: before,
          qtyAfter: before + item.quantity,
          unitPrice: avgCost[item.productId]!.round(),
          note:
              'برگشت از فروش — فاکتور شماره ${toFa(invoice.invoiceNumber.toString())}',
          referenceId: returnId,
          createdAt: input.date,
        );
        if (item.defective) {
          await _inventory.insertMovement(
            productId: item.productId,
            type: MovementType.waste,
            operationCode: 'saleReturnScrap',
            delta: -item.quantity,
            qtyBefore: before + item.quantity,
            qtyAfter: before,
            unitPrice: avgCost[item.productId]!.round(),
            note: 'کالای معیوب برگشتی → ضایعات',
            referenceId: returnId,
            createdAt: input.date,
          );
        }
      }

      // سند حسابداری برگشت از فروش
      final returnedValue = returnableValue;
      final lines = <LineSpec>[];
      final revenue =
          await _accounting.accountByCode(DefaultAccounts.salesRevenue);
      lines.add(LineSpec(
        accountId: revenue.id,
        debit: returnedValue,
        description: 'برگشت از فروش — برگردان شماره ${toFa(number.toString())}',
      ));
      if (input.refundAmount > 0) {
        final gl = await _financialGl(input.financialAccountId!);
        lines.add(LineSpec(
          accountId: gl.id,
          credit: input.refundAmount,
          description: 'استرداد وجه به مشتری',
        ));
      }
      final onCredit = returnedValue - input.refundAmount;
      if (onCredit > 0 && invoice.customerId != null) {
        final receivable =
            await _accounting.accountByCode(DefaultAccounts.receivable);
        lines.add(LineSpec(
          accountId: receivable.id,
          credit: onCredit,
          personId: invoice.customerId,
          description: 'کاهش طلب/بدهی مشتری بابت برگشت',
        ));
      }
      final inventoryAccount =
          await _accounting.accountByCode(DefaultAccounts.inventoryGoods);
      if (goodsValue > 0) {
        lines.add(LineSpec(
          accountId: inventoryAccount.id,
          debit: goodsValue,
          description: 'ورود مجدد کالای برگشتی به انبار',
        ));
        final cogs = await _accounting.accountByCode(DefaultAccounts.cogs);
        lines.add(LineSpec(
          accountId: cogs.id,
          credit: goodsValue,
          description: 'برگشت بهای تمام‌شده فروش',
        ));
      }
      if (scrapValue > 0) {
        final scrap =
            await _accounting.accountByCode(DefaultAccounts.scrapExpense);
        lines.add(LineSpec(
          accountId: scrap.id,
          debit: scrapValue,
          description: 'بهای کالای معیوب برگشتی (ضایعات)',
        ));
        lines.add(LineSpec(
          accountId: inventoryAccount.id,
          credit: scrapValue,
          description: 'خروج کالای معیوب از موجودی',
        ));
      }
      await _accounting.postEntry(
        date: input.date,
        description:
            'برگشت از فروش فاکتور شماره ${toFa(invoice.invoiceNumber.toString())}',
        operationRef: 'sale-return:$returnId',
        lines: lines,
      );
      return returnId;
    });
  }

  Stream<List<SaleReturnView>> watchInvoiceReturns(String invoiceId) {
    return (_db.select(_db.saleReturns)
          ..where((r) => r.saleInvoiceId.equals(invoiceId))
          ..orderBy([(r) => OrderingTerm.desc(r.returnDate)]))
        .watch()
        .asyncMap((returns) async {
      final result = <SaleReturnView>[];
      for (final returnRow in returns) {
        final items = await (_db.select(_db.saleReturnItems)
              ..where((i) => i.returnId.equals(returnRow.id)))
            .get();
        result.add(SaleReturnView(returnRow: returnRow, items: items));
      }
      return result;
    });
  }

  // ── جریان‌های نمایشی ──
  Stream<List<SaleInvoiceView>> watchInvoices() {
    final query = _db.select(_db.salesInvoices).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.salesInvoices.customerId)),
    ])
      ..orderBy([
        OrderingTerm.desc(_db.salesInvoices.invoiceDate),
        OrderingTerm.desc(_db.salesInvoices.invoiceNumber),
      ]);
    return query.watch().map((rows) => rows
        .map((row) => SaleInvoiceView(
              invoice: row.readTable(_db.salesInvoices),
              customerName:
                  row.readTableOrNull(_db.persons)?.name ?? 'مشتری متفرقه',
            ))
        .toList());
  }

  Stream<SaleInvoiceView?> watchInvoice(String id) {
    final query = _db.select(_db.salesInvoices).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.salesInvoices.customerId)),
    ])
      ..where(_db.salesInvoices.id.equals(id));
    return query.watch().map((rows) => rows.isEmpty
        ? null
        : SaleInvoiceView(
            invoice: rows.first.readTable(_db.salesInvoices),
            customerName:
                rows.first.readTableOrNull(_db.persons)?.name ?? 'مشتری متفرقه',
          ));
  }

  Stream<List<SaleItemView>> watchItems(String invoiceId) {
    final query = _db.select(_db.salesInvoiceItems).join([
      innerJoin(_db.products,
          _db.products.id.equalsExp(_db.salesInvoiceItems.productId)),
      leftOuterJoin(_db.units, _db.units.id.equalsExp(_db.products.unitId)),
    ])
      ..where(_db.salesInvoiceItems.invoiceId.equals(invoiceId));
    return query.watch().map((rows) => rows
        .map((row) => SaleItemView(
              item: row.readTable(_db.salesInvoiceItems),
              productName: row.readTable(_db.products).name,
              unitName: row.readTableOrNull(_db.units)?.name ?? '',
            ))
        .toList());
  }

  /// تعداد فاکتورهای تسویه‌نشده فروش
  Stream<int> watchUnsettledSalesCount() {
    final countExp = _db.salesInvoices.id.count();
    final query = _db.selectOnly(_db.salesInvoices)
      ..addColumns([countExp])
      ..where(_db.salesInvoices.status.isIn(const ['unpaid', 'partial']));
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// آمار فروش یک بازه (بدون فاکتورهای لغوشده) — فروش خالص بدون مالیات
  Stream<SalesTodayStats> watchRangeStats(DateTime start, DateTime end) {
    return (_db.select(_db.salesInvoices)
          ..where((s) =>
              s.invoiceDate.isBiggerOrEqualValue(start) &
              s.invoiceDate.isSmallerThanValue(end) &
              s.status.isNotIn([SaleStatus.cancelled.code])))
        .watch()
        .map((rows) {
      int sales = 0, cost = 0;
      for (final invoice in rows) {
        sales += invoice.total - invoice.taxAmount;
        cost += invoice.costAmount;
      }
      return SalesTodayStats(
        invoiceCount: rows.length,
        totalSales: sales,
        totalCost: cost,
      );
    });
  }

  /// آمار فروش امروز
  Stream<SalesTodayStats> watchTodayStats() {
    final now = DateTime.now();
    return watchRangeStats(
      DateTime(now.year, now.month, now.day),
      DateTime(now.year, now.month, now.day).add(const Duration(days: 1)),
    );
  }

  /// آمار ماه میلادی جاری (برای کارت داشبورد)
  Stream<SalesTodayStats> watchCurrentMonthStats() {
    final now = DateTime.now();
    return watchRangeStats(
        DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 1));
  }

  /// سری نمودار: هفت روز گذشته (روزانه) و شش ماه شمسی گذشته (ماهانه)
  Stream<SalesSeries> watchSeries() {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 200));
    return (_db.select(_db.salesInvoices)
          ..where((s) =>
              s.invoiceDate.isBiggerOrEqualValue(from) &
              s.status.isNotIn([SaleStatus.cancelled.code])))
        .watch()
        .map((rows) {
      final today = DateTime(now.year, now.month, now.day);
      final weekly = <String, int>{};
      final weeklyOrder = <String>[];
      final weeklyLabel = <String, String>{};
      final weeklyDetail = <String, String>{};
      const shortNames = ['دو', 'سه', 'چه', 'پن', 'جم', 'شن', 'یک'];
      const fullNames = [
        'دوشنبه',
        'سه‌شنبه',
        'چهارشنبه',
        'پنجشنبه',
        'جمعه',
        'شنبه',
        'یکشنبه',
      ];
      for (var i = 6; i >= 0; i--) {
        final day = today.subtract(Duration(days: i));
        final key = _dayKey(day);
        weeklyOrder.add(key);
        weekly[key] = 0;
        final index = day.weekday - 1; // دوشنبه=۱ ... یکشنبه=۷
        weeklyLabel[key] = shortNames[index];
        weeklyDetail[key] = fullNames[index];
      }
      final monthlyTotals = <String, int>{};
      final todayJalali = Jalali.fromDateTime(now);
      final monthOrder = <String>[];
      final monthLabel = <String, String>{};
      const monthNames = [
        'فروردین',
        'اردیبهشت',
        'خرداد',
        'تیر',
        'مرداد',
        'شهریور',
        'مهر',
        'آبان',
        'آذر',
        'دی',
        'بهمن',
        'اسفند',
      ];
      var year = todayJalali.year;
      var month = todayJalali.month;
      for (var i = 0; i < 6; i++) {
        final key = '$year-$month';
        monthOrder.insert(0, key);
        monthlyTotals[key] = 0;
        monthLabel[key] = monthNames[month - 1];
        month -= 1;
        if (month == 0) {
          month = 12;
          year -= 1;
        }
      }
      for (final invoice in rows) {
        final dayKey = _dayKey(invoice.invoiceDate);
        if (weekly.containsKey(dayKey)) {
          weekly[dayKey] = weekly[dayKey]! + invoice.total;
        }
        final jalali = Jalali.fromDateTime(invoice.invoiceDate);
        final monthKey = '${jalali.year}-${jalali.month}';
        if (monthlyTotals.containsKey(monthKey)) {
          monthlyTotals[monthKey] = monthlyTotals[monthKey]! + invoice.total;
        }
      }
      return SalesSeries(
        weekly: [
          for (final key in weeklyOrder)
            SalesPoint(
              label: weeklyLabel[key]!,
              value: weekly[key] ?? 0,
              detail: weeklyDetail[key],
            ),
        ],
        monthly: [
          for (final key in monthOrder)
            SalesPoint(label: monthLabel[key]!, value: monthlyTotals[key] ?? 0),
        ],
      );
    });
  }

  // ── ابزار مشترک ──
  Future<int> _personDebit(String personId) async {
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.selectOnly(_db.journalLines)
      ..addColumns([debitSum, creditSum])
      ..where(_db.journalLines.personId.equals(personId));
    final row = await query.getSingle();
    return (row.read(debitSum) ?? 0) - (row.read(creditSum) ?? 0);
  }

  String? _mergeNotes(String? notes, String? suffix) {
    final base = (notes == null || notes.trim().isEmpty) ? null : notes.trim();
    final extra =
        (suffix == null || suffix.trim().isEmpty) ? null : suffix.trim();
    if (base == null) return extra;
    if (extra == null) return base;
    return '$base — $extra';
  }

  String _dayKey(DateTime day) => '${day.year}-${day.month}-${day.day}';

  Future<Account> _financialGl(String financialAccountId) async {
    final account = await (_db.select(_db.financialAccounts)
          ..where((f) => f.id.equals(financialAccountId)))
        .getSingleOrNull();
    if (account == null) {
      throw FinanceValidationException('حساب مالی یافت نشد.');
    }
    final gl = await (_db.select(_db.accounts)
          ..where((a) => a.id.equals(account.glAccountId)))
        .getSingleOrNull();
    if (gl == null) {
      throw FinanceValidationException('حساب معین مرتبط یافت نشد.');
    }
    return gl;
  }
}
