import 'package:drift/drift.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../../core/utils/persian_utils.dart';
import '../database/app_database.dart';
import '../finance_models.dart';
import '../models.dart';
import 'accounting_repository.dart';
import 'inventory_repository.dart';
import 'sales_repository.dart';
import 'transactions_repository.dart';

// ─────────────────────────────────────────────────────────────
// ورودی‌ها و مدل‌های نمایشی خرید
// ─────────────────────────────────────────────────────────────
class PurchaseItemInput {
  const PurchaseItemInput({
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

  /// مبلغ ردیف: تعداد × قیمت − تخفیف + مالیات
  int get lineTotal => (quantity * unitPrice).round() - lineDiscount + lineTax;
}

class PurchaseInvoiceInput {
  const PurchaseInvoiceInput({
    required this.items,
    required this.date,
    this.supplierId,
    this.supplierInvoiceNumber,
    this.invoiceDiscount = 0,
    this.shippingCost = 0,
    this.paidAmount = 0,
    this.financialAccountId,
    this.paymentMethod,
    this.notes,
    this.allowNegativeBalance = false,
  });

  final List<PurchaseItemInput> items;
  final String? supplierId;
  final String? supplierInvoiceNumber;
  final int invoiceDiscount;
  final int shippingCost;
  final int paidAmount;
  final String? financialAccountId;
  final PaymentMethod? paymentMethod;
  final DateTime date;
  final String? notes;
  final bool allowNegativeBalance;
}

class PurchaseView {
  const PurchaseView({required this.purchase, required this.supplierName});

  final Purchase purchase;
  final String supplierName;

  SaleStatus get status => SaleStatusX.fromCode(purchase.status);
  int get remaining => purchase.status == SaleStatus.cancelled.code
      ? 0
      : purchase.total - purchase.paidAmount;
}

class PurchaseItemView {
  const PurchaseItemView({
    required this.item,
    required this.productName,
    required this.unitName,
  });

  final PurchaseItem item;
  final String productName;
  final String unitName;
}

class PurchasePoint {
  const PurchasePoint({required this.label, required this.value});

  final String label;
  final int value;
}

// ─────────────────────────────────────────────────────────────
// مخزن خرید — هر فاکتور هم‌زمان گردش ورود انبار و سند دوطرفه می‌سازد.
//
// تخصیص بهای تمام‌شده (شفاف و قابل گزارش): سهم هر ردیف از
// (مالیات ردیف‌ها + هزینه حمل − تخفیف کل) به نسبت «مبلغ خالص ردیف»
// تخصیص می‌یابد، در ستون allocatedCost ذخیره می‌شود و با گردش ورود
// (unitPrice = بهای واحد تخصیص‌یافته) ثبت می‌شود؛ بنابراین میانگین
// موزون متحرک از همان لحظه به‌روز است و از روی گردش‌ها قابل بازسازی.
// ─────────────────────────────────────────────────────────────
class PurchasesRepository {
  PurchasesRepository(
      this._db, this._accounting, this._inventory, this._transactions);

  final AppDatabase _db;
  final AccountingRepository _accounting;
  final InventoryRepository _inventory;
  final TransactionsRepository _transactions;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── ثبت فاکتور خرید (اتمیک) ──
  Future<String> createPurchase(PurchaseInvoiceInput input) async {
    if (input.items.isEmpty) {
      throw FinanceValidationException(
          'حداقل یک کالا به فاکتور خرید اضافه کنید.');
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
    if (input.invoiceDiscount < 0 || input.shippingCost < 0) {
      throw FinanceValidationException(
          'تخفیف و هزینه حمل نمی‌توانند منفی باشند.');
    }
    final subtotal = input.items.fold<int>(
        0, (sum, item) => sum + (item.quantity * item.unitPrice).round());
    final lineDiscounts =
        input.items.fold<int>(0, (sum, item) => sum + item.lineDiscount);
    if (input.invoiceDiscount > subtotal - lineDiscounts) {
      throw FinanceValidationException('تخفیف کل بیشتر از مبلغ کالاها است.');
    }
    final total = subtotal -
        lineDiscounts -
        input.invoiceDiscount +
        input.items.fold<int>(0, (sum, item) => sum + item.lineTax) +
        input.shippingCost;
    final paid = input.paidAmount;
    if (paid < 0 || paid > total) {
      throw FinanceValidationException(
          'مبلغ پرداخت‌شده نمی‌تواند منفی یا بیشتر از مبلغ فاکتور باشد.');
    }
    final unpaid = total - paid;
    final supplierId =
        (input.supplierId == null || input.supplierId!.trim().isEmpty)
            ? null
            : input.supplierId;
    if (unpaid > 0 && supplierId == null) {
      throw FinanceValidationException(
          'برای خرید نسیه ابتدا تأمین‌کننده را انتخاب کنید.');
    }
    if (paid > 0 && input.financialAccountId == null) {
      throw FinanceValidationException('حساب پرداخت‌کننده وجه را انتخاب کنید.');
    }

    return _db.transaction(() async {
      // جلوگیری از ثبت دوباره فاکتور تأمین‌کننده (همان شماره + همان تأمین‌کننده)
      final supplierInvoice = input.supplierInvoiceNumber?.trim();
      if (supplierInvoice != null && supplierInvoice.isNotEmpty) {
        final existing = await (_db.select(_db.purchases)
              ..where((p) =>
                  p.supplierInvoiceNumber.equals(supplierInvoice) &
                  (supplierId == null
                      ? p.supplierId.isNull()
                      : p.supplierId.equals(supplierId))))
            .get();
        if (existing.isNotEmpty) {
          throw FinanceValidationException(
              'این شماره فاکتور تأمین‌کننده قبلاً ثبت شده است.');
        }
      }

      final ids = input.items.map((e) => e.productId).toSet().toList();
      final products =
          await (_db.select(_db.products)..where((p) => p.id.isIn(ids))).get();
      final byId = {for (final product in products) product.id: product};
      for (final item in input.items) {
        final product = byId[item.productId];
        if (product == null) {
          throw FinanceValidationException('کالای انتخاب‌شده یافت نشد.');
        }
        if (!product.isActive) {
          throw FinanceValidationException(
              'کالای «${product.name}» غیرفعال است.');
        }
      }

      // تخصیص بهای تمام‌شده به نسبت مبلغ خالص هر ردیف
      final lineNets = [for (final item in input.items) item.lineTotal];
      final lineNetSum = lineNets.fold<int>(0, (a, b) => a + b);
      final totalCost = total; // همه هزینه‌های مستقیم سرمایه‌ای می‌شوند
      final allocated = <int>[];
      var allocatedSum = 0;
      for (var i = 0; i < lineNets.length; i++) {
        final share = lineNetSum > 0 ? lineNets[i] / lineNetSum : 0.0;
        final value = (totalCost * share).round();
        allocated.add(value);
        allocatedSum += value;
      }
      // اختلاف گرد کردن به آخرین ردیف منتقل می‌شود
      if (allocated.isNotEmpty && allocatedSum != totalCost) {
        allocated[allocated.length - 1] += totalCost - allocatedSum;
      }

      // شماره فاکتور خرید یکتا و پیوسته
      final maxExp = _db.purchases.invoiceNumber.max();
      final numberRow = await (_db.selectOnly(_db.purchases)
            ..addColumns([maxExp]))
          .getSingle();
      final number = (numberRow.read(maxExp) ?? 0) + 1;

      final id = _uuid.v4();
      final now = DateTime.now();
      final status = paid >= total
          ? SaleStatus.paid.code
          : (paid > 0 ? SaleStatus.partial.code : SaleStatus.unpaid.code);

      await _db.into(_db.purchases).insert(PurchasesCompanion(
            id: Value(id),
            invoiceNumber: Value(number),
            supplierId:
                supplierId == null ? const Value.absent() : Value(supplierId),
            supplierInvoiceNumber:
                supplierInvoice == null || supplierInvoice.isEmpty
                    ? const Value.absent()
                    : Value(supplierInvoice),
            purchaseDate: Value(input.date),
            subtotal: Value(subtotal),
            discount: Value(lineDiscounts + input.invoiceDiscount),
            taxAmount: Value(
                input.items.fold<int>(0, (sum, item) => sum + item.lineTax)),
            shippingCost: Value(input.shippingCost),
            total: Value(total),
            costAmount: Value(totalCost),
            paidAmount: Value(paid),
            status: Value(status),
            paymentMethod: input.paymentMethod == null
                ? const Value.absent()
                : Value(input.paymentMethod!.code),
            financialAccountId: input.financialAccountId == null
                ? const Value.absent()
                : Value(input.financialAccountId!),
            notes: input.notes == null || input.notes!.trim().isEmpty
                ? const Value.absent()
                : Value(input.notes!.trim()),
            createdAt: Value(now),
            updatedAt: Value(now),
          ));

      // ردیف‌ها + گردش ورود انبار با بهای تمام‌شده تخصیص‌یافته
      final currentStocks = <String, double>{};
      for (var i = 0; i < input.items.length; i++) {
        final item = input.items[i];
        await _db.into(_db.purchaseItems).insert(PurchaseItemsCompanion(
              id: Value(_uuid.v4()),
              purchaseId: Value(id),
              productId: Value(item.productId),
              quantity: Value(item.quantity),
              unitPrice: Value(item.unitPrice),
              lineDiscount: Value(item.lineDiscount),
              lineTax: Value(item.lineTax),
              lineTotal: Value(item.lineTotal),
              allocatedCost: Value(allocated[i]),
            ));
        var before = currentStocks[item.productId];
        if (before == null) {
          before = await _inventory.currentStock(item.productId);
        }
        final unitLanded =
            item.quantity > 0 ? (allocated[i] / item.quantity).round() : 0;
        await _inventory.insertMovement(
          productId: item.productId,
          type: MovementType.entry,
          operationCode: 'purchase',
          delta: item.quantity,
          qtyBefore: before,
          qtyAfter: before + item.quantity,
          unitPrice: unitLanded,
          note: 'خرید فاکتور شماره ${toFa(number.toString())}',
          referenceId: id,
          createdAt: input.date,
        );
        currentStocks[item.productId] = before + item.quantity;
      }

      // سند دوطرفه خرید: افزایش موجودی در برابر وجه/بدهی تأمین‌کننده
      final lines = <LineSpec>[];
      final inventoryAccount =
          await _accounting.accountByCode(DefaultAccounts.inventoryGoods);
      lines.add(LineSpec(
        accountId: inventoryAccount.id,
        debit: totalCost,
        description: 'افزایش موجودی کالا (بهای تمام‌شده با حمل و مالیات)',
      ));
      if (paid > 0) {
        final gl = await _financialGl(input.financialAccountId!);
        lines.add(LineSpec(
          accountId: gl.id,
          credit: paid,
          description: 'پرداخت وجه خرید',
        ));
      }
      if (unpaid > 0) {
        final payable =
            await _accounting.accountByCode(DefaultAccounts.payable);
        lines.add(LineSpec(
          accountId: payable.id,
          credit: unpaid,
          personId: supplierId,
          description: 'بدهی به تأمین‌کننده بابت خرید',
        ));
      }
      await _accounting.postEntry(
        date: input.date,
        description: 'خرید فاکتور شماره ${toFa(number.toString())}',
        operationRef: 'purchase:$id',
        lines: lines,
      );
      return id;
    });
  }

  // ── ابطال خرید: سند اصلاحی + خروج کالا (با کنترل موجودی قابل فروش) ──
  Future<void> cancelPurchase(String purchaseId, {String? reason}) {
    return _db.transaction(() async {
      final purchase = await (_db.select(_db.purchases)
            ..where((p) => p.id.equals(purchaseId)))
          .getSingleOrNull();
      if (purchase == null) {
        throw FinanceValidationException('فاکتور خرید یافت نشد.');
      }
      if (purchase.status == SaleStatus.cancelled.code) {
        throw FinanceValidationException('این فاکتور قبلاً باطل شده است.');
      }
      final items = await (_db.select(_db.purchaseItems)
            ..where((i) => i.purchaseId.equals(purchaseId)))
          .get();

      // کنترل موجودی: کالای فروخته‌شده با ابطال جبران نمی‌شود
      for (final item in items) {
        final stock = await _inventory.currentStock(item.productId);
        if (item.quantity > stock + 1e-9) {
          throw FinanceValidationException(
            'موجودی کافی نیست؛ بخشی از این کالا فروخته شده و ابطال کامل ممکن نیست. '
            'از «برگشت به تأمین‌کننده» استفاده کنید.',
          );
        }
      }

      final lines = <LineSpec>[];
      final inventoryAccount =
          await _accounting.accountByCode(DefaultAccounts.inventoryGoods);
      lines.add(LineSpec(
        accountId: inventoryAccount.id,
        credit: purchase.costAmount,
        description: 'ابطال افزایش موجودی کالا',
      ));
      if (purchase.paidAmount > 0 && purchase.financialAccountId != null) {
        final gl = await _financialGl(purchase.financialAccountId!);
        lines.add(LineSpec(
          accountId: gl.id,
          debit: purchase.paidAmount,
          description: 'برگشت وجه ابطال خرید',
        ));
      }
      final unpaid = purchase.total - purchase.paidAmount;
      if (unpaid > 0) {
        final payable =
            await _accounting.accountByCode(DefaultAccounts.payable);
        lines.add(LineSpec(
          accountId: payable.id,
          debit: unpaid,
          personId: purchase.supplierId,
          description: 'ابطال بدهی تأمین‌کننده',
        ));
      }
      await _accounting.postEntry(
        date: DateTime.now(),
        description:
            'ابطال خرید فاکتور شماره ${toFa(purchase.invoiceNumber.toString())}${reason == null || reason.trim().isEmpty ? '' : ' — $reason'}',
        operationRef: 'purchase-cancel:$purchaseId',
        lines: lines,
      );

      for (final item in items) {
        final before = await _inventory.currentStock(item.productId);
        await _inventory.insertMovement(
          productId: item.productId,
          type: MovementType.exit,
          operationCode: 'purchaseCancel',
          delta: -item.quantity,
          qtyBefore: before,
          qtyAfter: before - item.quantity,
          note:
              'خروج کالا بابت ابطال خرید فاکتور شماره ${toFa(purchase.invoiceNumber.toString())}',
          referenceId: purchaseId,
          createdAt: DateTime.now(),
        );
      }

      await (_db.update(_db.purchases)..where((p) => p.id.equals(purchaseId)))
          .write(PurchasesCompanion(
        status: Value(SaleStatus.cancelled.code),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  // ── ثبت پرداخت بابت فاکتور خرید ──
  Future<void> registerPurchasePayment({
    required String purchaseId,
    required String financialAccountId,
    required int amount,
    required PaymentMethod method,
    DateTime? date,
    String? trackingNumber,
    bool allowNegativeBalance = false,
  }) {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ پرداخت باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final purchase = await (_db.select(_db.purchases)
            ..where((p) => p.id.equals(purchaseId)))
          .getSingleOrNull();
      if (purchase == null) {
        throw FinanceValidationException('فاکتور خرید یافت نشد.');
      }
      if (purchase.status == SaleStatus.cancelled.code) {
        throw FinanceValidationException('فاکتور باطل‌شده قابل تسویه نیست.');
      }
      final remaining = purchase.total - purchase.paidAmount;
      if (amount > remaining) {
        throw FinanceValidationException(
          'مبلغ بیشتر از مانده فاکتور است؛ مانده: ${formatMoney(remaining)}',
        );
      }
      if (purchase.supplierId == null) {
        throw FinanceValidationException(
            'این فاکتور تأمین‌کننده ثبت‌شده ندارد.');
      }
      await _transactions.registerPayment(
        personId: purchase.supplierId!,
        financialAccountId: financialAccountId,
        amount: amount,
        date: date ?? DateTime.now(),
        method: method,
        allowNegativeBalance: allowNegativeBalance,
        trackingNumber: trackingNumber,
        description:
            'پرداخت بابت خرید فاکتور شماره ${toFa(purchase.invoiceNumber.toString())}',
      );
      final newPaid = purchase.paidAmount + amount;
      await (_db.update(_db.purchases)..where((p) => p.id.equals(purchaseId)))
          .write(PurchasesCompanion(
        paidAmount: Value(newPaid),
        status: Value(newPaid >= purchase.total
            ? SaleStatus.paid.code
            : SaleStatus.partial.code),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  // ── برگشت به تأمین‌کننده (بند ۸) ──
  Future<String> createPurchaseReturn({
    required String purchaseId,
    required List<(PurchaseItem item, double quantity)> items,
    required DateTime date,
    String? reason,
    int cashReceived = 0,
    String? financialAccountId,
    String? notes,
  }) {
    if (items.isEmpty) {
      throw FinanceValidationException('حداقل یک کالا برای برگشت انتخاب کنید.');
    }
    return _db.transaction(() async {
      final purchase = await (_db.select(_db.purchases)
            ..where((p) => p.id.equals(purchaseId)))
          .getSingleOrNull();
      if (purchase == null) {
        throw FinanceValidationException('فاکتور خرید یافت نشد.');
      }
      if (purchase.status == SaleStatus.cancelled.code) {
        throw FinanceValidationException('فاکتور باطل‌شده قابل برگشت نیست.');
      }

      // تعداد برگشتی ≤ خریداری‌شده منهای برگشت‌های قبلی
      final alreadyReturned = <String, double>{};
      for (final (item, _) in items) {
        final returnedQtyExp = _db.purchaseReturnItems.quantity.sum();
        final query = _db.selectOnly(_db.purchaseReturnItems)
          ..addColumns([returnedQtyExp])
          ..where(_db.purchaseReturnItems.purchaseItemId.equals(item.id));
        final row = await query.getSingle();
        alreadyReturned[item.id] = row.read(returnedQtyExp) ?? 0;
      }
      for (final (item, quantity) in items) {
        if (quantity <= 0) {
          throw FinanceValidationException(
              'تعداد برگشتی باید بیشتر از صفر باشد.');
        }
        if (item.purchaseId != purchaseId) {
          throw FinanceValidationException(
              'ردیف کالا به این فاکتور تعلق ندارد.');
        }
        final remainingQty = item.quantity - (alreadyReturned[item.id] ?? 0);
        if (quantity > remainingQty + 1e-9) {
          throw FinanceValidationException(
            'تعداد برگشتی بیش از حد مجاز است؛ حداکثر مجاز: ${formatQty(remainingQty)}',
          );
        }
      }

      // کنترل موجودی قابل فروش + میانگین بهای لحظه برگشت
      final avgCost = <String, double>{};
      for (final (item, _) in items) {
        avgCost[item.productId] =
            await _inventory.weightedAverageCost(item.productId);
      }
      final stockByProduct = <String, double>{};
      for (final (item, quantity) in items) {
        var stock = stockByProduct[item.productId];
        if (stock == null) {
          stock = await _inventory.currentStock(item.productId);
        }
        if (quantity > stock + 1e-9) {
          throw FinanceValidationException(
            'موجودی قابل فروش کافی نیست (بخشی فروخته شده)؛ حداکثر قابل برگشت: ${formatQty(stock)}',
          );
        }
        stockByProduct[item.productId] = stock - quantity;
      }

      final returnedValue = items.fold<int>(
        0,
        (sum, entry) => sum + ((entry.$1.unitPrice) * entry.$2).round(),
      );
      if (cashReceived < 0 || cashReceived > returnedValue) {
        throw FinanceValidationException(
            'وجه دریافتی نمی‌تواند منفی یا بیشتر از ارزش برگشت باشد.');
      }
      if (purchase.supplierId == null && cashReceived != returnedValue) {
        throw FinanceValidationException(
            'برای فاکتور بدون تأمین‌کننده، کل مبلغ برگشت باید نقداً دریافت شود.');
      }
      if (cashReceived > 0 && financialAccountId == null) {
        throw FinanceValidationException(
            'حساب دریافت‌کننده وجه را انتخاب کنید.');
      }

      final returnId = _uuid.v4();
      final now = DateTime.now();
      final maxExp = _db.purchaseReturns.returnNumber.max();
      final numberRow = await (_db.selectOnly(_db.purchaseReturns)
            ..addColumns([maxExp]))
          .getSingle();
      final number = (numberRow.read(maxExp) ?? 0) + 1;

      var goodsValue = 0;
      for (final (item, quantity) in items) {
        final cost = (quantity * avgCost[item.productId]!).round();
        goodsValue += cost;
        await _db
            .into(_db.purchaseReturnItems)
            .insert(PurchaseReturnItemsCompanion(
              id: Value(_uuid.v4()),
              returnId: Value(returnId),
              purchaseItemId: Value(item.id),
              productId: Value(item.productId),
              quantity: Value(quantity),
              unitReturnPrice: Value(item.unitPrice),
              costAtReturn: Value(cost),
            ));
        final before = await _inventory.currentStock(item.productId);
        await _inventory.insertMovement(
          productId: item.productId,
          type: MovementType.exit,
          operationCode: 'purchaseReturn',
          delta: -quantity,
          qtyBefore: before,
          qtyAfter: before - quantity,
          unitPrice: avgCost[item.productId]!.round(),
          note:
              'برگشت به تأمین‌کننده — خرید فاکتور شماره ${toFa(purchase.invoiceNumber.toString())}',
          referenceId: returnId,
          createdAt: date,
        );
      }
      await _db.into(_db.purchaseReturns).insert(PurchaseReturnsCompanion(
            id: Value(returnId),
            returnNumber: Value(number),
            purchaseId: Value(purchaseId),
            personId: purchase.supplierId == null
                ? const Value.absent()
                : Value(purchase.supplierId!),
            returnDate: Value(date),
            reason: reason == null || reason.trim().isEmpty
                ? const Value.absent()
                : Value(reason.trim()),
            cashReceived: Value(cashReceived),
            financialAccountId: financialAccountId == null
                ? const Value.absent()
                : Value(financialAccountId),
            notes: notes == null || notes.trim().isEmpty
                ? const Value.absent()
                : Value(notes.trim()),
            createdAt: Value(now),
          ));

      // سند حسابداری برگشت از خرید:
      //   بدهکار: کاهش بدهی تأمین‌کننده + وجه دریافتی
      //   بستانکار: کاهش موجودی (بهای میانگین) + اختلاف (سایر درآمد/هزینه)
      final debitSide =
          (purchase.supplierId != null ? returnedValue : 0) + cashReceived;
      final creditSide = goodsValue;
      final difference = debitSide - creditSide;
      final lines = <LineSpec>[];
      if (purchase.supplierId != null) {
        final payable =
            await _accounting.accountByCode(DefaultAccounts.payable);
        lines.add(LineSpec(
          accountId: payable.id,
          debit: returnedValue,
          personId: purchase.supplierId,
          description: 'کاهش بدهی بابت برگشت به تأمین‌کننده',
        ));
      }
      if (cashReceived > 0) {
        final gl = await _financialGl(financialAccountId!);
        lines.add(LineSpec(
          accountId: gl.id,
          debit: cashReceived,
          description: 'دریافت وجه برگشت از تأمین‌کننده',
        ));
      }
      final inventoryAccount =
          await _accounting.accountByCode(DefaultAccounts.inventoryGoods);
      lines.add(LineSpec(
        accountId: inventoryAccount.id,
        credit: goodsValue,
        description: 'خروج کالا بابت برگشت به تأمین‌کننده',
      ));
      if (difference > 0) {
        final scrap =
            await _accounting.accountByCode(DefaultAccounts.scrapExpense);
        lines.add(LineSpec(
          accountId: scrap.id,
          debit: difference,
          description: 'اختلاف بهای برگشت با میانگین موجودی',
        ));
      } else if (difference < 0) {
        final other = await _accounting.accountByCode('4199');
        lines.add(LineSpec(
          accountId: other.id,
          credit: -difference,
          description: 'اختلاف بهای برگشت با میانگین موجودی',
        ));
      }
      await _accounting.postEntry(
        date: date,
        description:
            'برگشت به تأمین‌کننده — خرید فاکتور شماره ${toFa(purchase.invoiceNumber.toString())}',
        operationRef: 'purchase-return:$returnId',
        lines: lines,
      );
      return returnId;
    });
  }

  // ── جریان‌های نمایشی ──
  Stream<List<PurchaseView>> watchPurchases() {
    final query = _db.select(_db.purchases).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.purchases.supplierId)),
    ])
      ..orderBy([
        OrderingTerm.desc(_db.purchases.purchaseDate),
        OrderingTerm.desc(_db.purchases.invoiceNumber),
      ]);
    return query.watch().map((rows) => rows
        .map((row) => PurchaseView(
              purchase: row.readTable(_db.purchases),
              supplierName:
                  row.readTableOrNull(_db.persons)?.name ?? 'خرید متفرقه',
            ))
        .toList());
  }

  Stream<PurchaseView?> watchPurchase(String id) {
    final query = _db.select(_db.purchases).join([
      leftOuterJoin(
          _db.persons, _db.persons.id.equalsExp(_db.purchases.supplierId)),
    ])
      ..where(_db.purchases.id.equals(id));
    return query.watch().map((rows) => rows.isEmpty
        ? null
        : PurchaseView(
            purchase: rows.first.readTable(_db.purchases),
            supplierName:
                rows.first.readTableOrNull(_db.persons)?.name ?? 'خرید متفرقه',
          ));
  }

  Stream<List<PurchaseItemView>> watchItems(String purchaseId) {
    final query = _db.select(_db.purchaseItems).join([
      innerJoin(
          _db.products, _db.products.id.equalsExp(_db.purchaseItems.productId)),
      leftOuterJoin(_db.units, _db.units.id.equalsExp(_db.products.unitId)),
    ])
      ..where(_db.purchaseItems.purchaseId.equals(purchaseId));
    return query.watch().map((rows) => rows
        .map((row) => PurchaseItemView(
              item: row.readTable(_db.purchaseItems),
              productName: row.readTable(_db.products).name,
              unitName: row.readTableOrNull(_db.units)?.name ?? '',
            ))
        .toList());
  }

  Stream<int> watchUnsettledPurchasesCount() {
    final countExp = _db.purchases.id.count();
    final query = _db.selectOnly(_db.purchases)
      ..addColumns([countExp])
      ..where(_db.purchases.status.isIn(const ['unpaid', 'partial']));
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// آمار خرید یک بازه (بدون لغوشده‌ها) — بر مبنای مبلغ کل
  Stream<SalesTodayStats> watchRangeStats(DateTime start, DateTime end) {
    return (_db.select(_db.purchases)
          ..where((p) =>
              p.purchaseDate.isBiggerOrEqualValue(start) &
              p.purchaseDate.isSmallerThanValue(end) &
              p.status.isNotIn(const ['cancelled'])))
        .watch()
        .map((rows) {
      int total = 0, cost = 0;
      for (final purchase in rows) {
        total += purchase.total;
        cost += purchase.costAmount;
      }
      return SalesTodayStats(
        invoiceCount: rows.length,
        totalSales: total,
        totalCost: cost,
      );
    });
  }

  /// آمار خرید ماه میلادی جاری
  Stream<SalesTodayStats> watchCurrentMonthStats() {
    final now = DateTime.now();
    return watchRangeStats(
        DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 1));
  }

  /// سری ماهانه خرید (شش ماه شمسی گذشته) برای نمودار داشبورد
  Stream<List<PurchasePoint>> watchMonthlySeries() {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 200));
    return (_db.select(_db.purchases)
          ..where((p) =>
              p.purchaseDate.isBiggerOrEqualValue(from) &
              p.status.isNotIn(const ['cancelled'])))
        .watch()
        .map((rows) {
      final todayJalali = Jalali.fromDateTime(now);
      final monthOrder = <String>[];
      final monthLabel = <String, String>{};
      final totals = <String, int>{};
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
        totals[key] = 0;
        monthLabel[key] = monthNames[month - 1];
        month -= 1;
        if (month == 0) {
          month = 12;
          year -= 1;
        }
      }
      for (final purchase in rows) {
        final jalali = Jalali.fromDateTime(purchase.purchaseDate);
        final key = '${jalali.year}-${jalali.month}';
        if (totals.containsKey(key)) {
          totals[key] = totals[key]! + purchase.total;
        }
      }
      return [
        for (final key in monthOrder)
          PurchasePoint(label: monthLabel[key]!, value: totals[key] ?? 0),
      ];
    });
  }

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
