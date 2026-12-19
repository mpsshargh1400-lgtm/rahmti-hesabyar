import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'accounting_repository.dart';
import 'inventory_repository.dart';

// ─────────────────────────────────────────────────────────────
// کنترل مغایرت‌ها (بند ۴ مرحله ۵)
// هیچ اصلاح خودکاری انجام نمی‌شود؛ فقط شناسایی، تعیین محل،
// نمایش اختلاف و پیشنهاد راهکار.
// ─────────────────────────────────────────────────────────────
enum ReconciliationSeverity { error, warning, info }

extension ReconciliationSeverityX on ReconciliationSeverity {
  String get label => switch (this) {
        ReconciliationSeverity.error => 'خطا',
        ReconciliationSeverity.warning => 'هشدار',
        ReconciliationSeverity.info => 'اطلاع',
      };
}

class ReconciliationIssue {
  const ReconciliationIssue({
    required this.severity,
    required this.title,
    required this.detail,
    required this.suggestion,
  });

  final ReconciliationSeverity severity;
  final String title;
  final String detail;
  final String suggestion;
}

class ReconciliationRepository {
  ReconciliationRepository(this._db, this._accounting, this._inventory);

  final AppDatabase _db;
  final AccountingRepository _accounting;
  final InventoryRepository _inventory;

  /// اجرای همه کنترل‌ها — خروجی خالی یعنی مغایرتی یافت نشد
  Future<List<ReconciliationIssue>> runAllChecks() async {
    final issues = <ReconciliationIssue>[];
    issues.addAll(await _checkBalancedEntries());
    issues.addAll(await _checkInventoryVsGl());
    issues.addAll(await _checkPersonAccounts());
    issues.addAll(await _checkOperationRefs());
    issues.addAll(await _checkNegativeStock());
    issues.addAll(await _checkOverpaidInvoices());
    issues.addAll(await _checkLineCostConsistency());
    return issues;
  }

  // ۱) توازن تک‌تک اسناد
  Future<List<ReconciliationIssue>> _checkBalancedEntries() async {
    final entryIdExp = _db.journalLines.entryId;
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.selectOnly(_db.journalLines)
      ..addColumns([entryIdExp, debitSum, creditSum])
      ..groupBy([entryIdExp]);
    final rows = await query.get();
    final issues = <ReconciliationIssue>[];
    for (final row in rows) {
      final debit = row.read(debitSum) ?? 0;
      final credit = row.read(creditSum) ?? 0;
      if (debit != credit) {
        final entryId = row.read(entryIdExp) as String;
        final entry = await (_db.select(_db.journalEntries)
              ..where((e) => e.id.equals(entryId)))
            .getSingleOrNull();
        issues.add(ReconciliationIssue(
          severity: ReconciliationSeverity.error,
          title: 'سند نامتوازن',
          detail:
              'سند «${entry?.description ?? entryId}» — بدهکار $debit و بستانکار $credit',
          suggestion:
              'از طریق مبدأ عملیات (فروش/خرید/دریافت/پرداخت) سند اصلاحی ثبت شود؛ ویرایش مستقیم اسناد قطعی ممنوع است.',
        ));
      }
    }
    return issues;
  }

  // ۲) ارزش دفتری موجودی کالا (حساب ۱۴۰۰) در برابر ارزش انبار (میانگین موزون)
  Future<List<ReconciliationIssue>> _checkInventoryVsGl() async {
    final issues = <ReconciliationIssue>[];
    final products = await _db.select(_db.products).get();
    var stockTotal = 0;
    for (final product in products) {
      stockTotal += await _inventory.stockValue(product.id);
    }
    final glAccount =
        await _accounting.accountByCode(DefaultAccounts.inventoryGoods);
    final glValue = await _accounting.accountBalance(glAccount.id);
    if (stockTotal != glValue) {
      issues.add(ReconciliationIssue(
        severity: glValue == 0
            ? ReconciliationSeverity.info
            : ReconciliationSeverity.warning,
        title: 'اختلاف ارزش انبار با حساب موجودی کالا',
        detail:
            'ارزش انبار بر مبنای میانگین موزون: $stockTotal — مانده حساب ۱۴۰۰: $glValue — اختلاف: ${stockTotal - glValue}',
        suggestion:
            'اگر موجودی اولیه یا اصلاح موجودی دستی ثبت شده، اثر آن در اسناد نیست؛ با «ورود کالا با بهای مشخص» یا سند اصلاحی هم‌تراز کنید.',
      ));
    }
    return issues;
  }

  // ۳) مانده حساب دریافتنی/پرداختنی در برابر جمع مانده اشخاص
  Future<List<ReconciliationIssue>> _checkPersonAccounts() async {
    final issues = <ReconciliationIssue>[];

    Future<int> sumPersonLines(String accountId) async {
      final debitSum = _db.journalLines.debit.sum();
      final creditSum = _db.journalLines.credit.sum();
      final query = _db.selectOnly(_db.journalLines)
        ..addColumns([debitSum, creditSum])
        ..where(_db.journalLines.accountId.equals(accountId) &
            _db.journalLines.personId.isNotNull());
      final row = await query.getSingle();
      return (row.read(debitSum) ?? 0) - (row.read(creditSum) ?? 0);
    }

    final receivable =
        await _accounting.accountByCode(DefaultAccounts.receivable);
    final receivableFromPersons = await sumPersonLines(receivable.id);
    final receivableBalance = await _accounting.accountBalance(receivable.id);
    if (receivableFromPersons != receivableBalance) {
      issues.add(ReconciliationIssue(
        severity: ReconciliationSeverity.error,
        title: 'مغایرت حساب دریافتنی با مانده اشخاص',
        detail:
            'جمع خطوط اشخاص روی حساب ۱۲۰۰: $receivableFromPersons — مانده حساب: $receivableBalance',
        suggestion:
            'خطوط دارای «شخص» اما خارج از حساب ۱۲۰۰ بررسی شود؛ سند اصلاحی با تأیید کاربر ثبت شود.',
      ));
    }

    final payable = await _accounting.accountByCode(DefaultAccounts.payable);
    final payableFromPersons = await sumPersonLines(payable.id);
    final payableBalance = await _accounting.accountBalance(payable.id);
    if (payableFromPersons != payableBalance) {
      issues.add(ReconciliationIssue(
        severity: ReconciliationSeverity.error,
        title: 'مغایرت حساب پرداختنی با مانده اشخاص',
        detail:
            'جمع خطوط اشخاص روی حساب ۲۱۰۰: $payableFromPersons — مانده حساب: $payableBalance',
        suggestion:
            'خطوط بدهی اشخاص بررسی و در صورت نیاز سند اصلاحی با تأیید کاربر ثبت شود.',
      ));
    }
    return issues;
  }

  // ۴) اتصال هر عملیات تجاری به سند مرجع (شناسه یکتای مرجع)
  Future<List<ReconciliationIssue>> _checkOperationRefs() async {
    final issues = <ReconciliationIssue>[];
    final operationRef = _db.journalEntries.operationRef;
    final refRows = await (_db.selectOnly(_db.journalEntries)
          ..addColumns([operationRef]))
        .get();
    final refSet = <String>{
      for (final row in refRows)
        if (row.read(operationRef) != null) row.read(operationRef)!,
    };

    final sales = await (_db.select(_db.salesInvoices)
          ..where((s) => s.status.isNotIn(const ['cancelled'])))
        .get();
    for (final invoice in sales) {
      if (!refSet.contains('sales-invoice:${invoice.id}')) {
        issues.add(ReconciliationIssue(
          severity: ReconciliationSeverity.error,
          title: 'فاکتور فروش بدون سند حسابداری',
          detail: 'فاکتور شماره ${invoice.invoiceNumber} سند متصل ندارد.',
          suggestion:
              'فاکتور از جزئیات فاکتور ابطال و مجدد ثبت شود (با تأیید کاربر).',
        ));
      }
    }

    final purchases = await (_db.select(_db.purchases)
          ..where((p) => p.status.isNotIn(const ['cancelled'])))
        .get();
    for (final purchase in purchases) {
      if (!refSet.contains('purchase:${purchase.id}')) {
        issues.add(ReconciliationIssue(
          severity: ReconciliationSeverity.error,
          title: 'فاکتور خرید بدون سند حسابداری',
          detail: 'فاکتور شماره ${purchase.invoiceNumber} سند متصل ندارد.',
          suggestion: 'فاکتور ابطال و مجدد ثبت شود (با تأیید کاربر).',
        ));
      }
    }
    return issues;
  }

  // ۵) گردش‌های با موجودی منفی (نشانه نقص کنترل در گذشته)
  Future<List<ReconciliationIssue>> _checkNegativeStock() async {
    final issues = <ReconciliationIssue>[];
    final query = _db.select(_db.inventoryMovements).join([
      innerJoin(_db.products,
          _db.products.id.equalsExp(_db.inventoryMovements.productId)),
    ])
      ..where(_db.inventoryMovements.qtyAfter.isSmallerThanValue(0.0));
    final rows = await query.get();
    for (final row in rows) {
      final product = row.readTable(_db.products);
      issues.add(ReconciliationIssue(
        severity: ReconciliationSeverity.error,
        title: 'موجودی منفی ثبت‌شده',
        detail: 'کالای «${product.name}» در گردشی با موجودی منفی ثبت شده است.',
        suggestion: 'با «اصلاح موجودی» موجودی واقعی ثبت و دلیل آن مستند شود.',
      ));
    }
    return issues;
  }

  // ۶) فاکتورهای با پرداخت بیش از مبلغ
  Future<List<ReconciliationIssue>> _checkOverpaidInvoices() async {
    final issues = <ReconciliationIssue>[];
    final sales = await _db.select(_db.salesInvoices).get();
    for (final invoice in sales) {
      if (invoice.paidAmount > invoice.total) {
        issues.add(ReconciliationIssue(
          severity: ReconciliationSeverity.error,
          title: 'پرداخت بیش از مبلغ فاکتور فروش',
          detail:
              'فاکتور شماره ${invoice.invoiceNumber} — پرداخت ${invoice.paidAmount} از ${invoice.total}',
          suggestion:
              'مبلغ اضافی با سند اصلاحی برگشت داده شود (با تأیید کاربر).',
        ));
      }
    }
    final purchases = await _db.select(_db.purchases).get();
    for (final purchase in purchases) {
      if (purchase.paidAmount > purchase.total) {
        issues.add(ReconciliationIssue(
          severity: ReconciliationSeverity.error,
          title: 'پرداخت بیش از مبلغ فاکتور خرید',
          detail:
              'فاکتور شماره ${purchase.invoiceNumber} — پرداخت ${purchase.paidAmount} از ${purchase.total}',
          suggestion:
              'مبلغ اضافی با سند اصلاحی برگشت داده شود (با تأیید کاربر).',
        ));
      }
    }
    return issues;
  }

  // ۷) سازگاری بهای ردیف‌ها با بهای کل فاکتور فروش
  Future<List<ReconciliationIssue>> _checkLineCostConsistency() async {
    final issues = <ReconciliationIssue>[];
    final invoiceIdExp = _db.salesInvoiceItems.invoiceId;
    final costSum = _db.salesInvoiceItems.lineCost.sum();
    final query = _db.selectOnly(_db.salesInvoiceItems)
      ..addColumns([invoiceIdExp, costSum])
      ..groupBy([invoiceIdExp]);
    final rows = await query.get();
    final sums = <String, int>{
      for (final row in rows)
        row.read(invoiceIdExp) as String: row.read(costSum) ?? 0,
    };
    final invoices = await _db.select(_db.salesInvoices).get();
    for (final invoice in invoices) {
      final lineCost = sums[invoice.id] ?? 0;
      if (lineCost != invoice.costAmount) {
        issues.add(ReconciliationIssue(
          severity: ReconciliationSeverity.warning,
          title: 'ناسازگاری بهای تمام‌شده ردیف‌ها با فاکتور',
          detail:
              'فاکتور شماره ${invoice.invoiceNumber} — جمع ردیف‌ها: $lineCost — بهای فاکتور: ${invoice.costAmount}',
          suggestion: 'فاکتور و برگشت‌های آن بازبینی شود.',
        ));
      }
    }
    return issues;
  }
}
