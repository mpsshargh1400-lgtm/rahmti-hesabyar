import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rahmati_hesabyar/data/database/app_database.dart';
import 'package:rahmati_hesabyar/data/finance_models.dart';
import 'package:rahmati_hesabyar/data/models.dart';
import 'package:rahmati_hesabyar/data/repositories/accounting_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/audit_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/financial_account_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/inventory_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/person_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/product_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/purchases_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/reconciliation_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/sales_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/transactions_repository.dart';
import 'package:rahmati_hesabyar/shared/services/backup_service.dart';

/// تست نهایی یکپارچه (بند ۱۶): سناریوی واقعی کسب‌وکار از ابتدا تا انتها
/// با مقادیر مشخص و قابل محاسبه — هر گام با اعداد ثبت و کنترل می‌شود.
void main() {
  late AppDatabase db;
  late InventoryRepository inventory;
  late ProductRepository products;
  late AccountingRepository accounting;
  late PersonRepository persons;
  late FinancialAccountRepository accounts;
  late TransactionsRepository transactions;
  late PurchasesRepository purchases;
  late SalesRepository sales;
  late AuditRepository audit;
  late ReconciliationRepository reconciliation;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    inventory = InventoryRepository(db);
    products = ProductRepository(db, inventory);
    accounting = AccountingRepository(db);
    persons = PersonRepository(db);
    accounts = FinancialAccountRepository(db, accounting);
    transactions = TransactionsRepository(db, accounting);
    purchases = PurchasesRepository(db, accounting, inventory, transactions);
    sales = SalesRepository(db, accounting, inventory, transactions);
    audit = AuditRepository(db);
    reconciliation = ReconciliationRepository(db, accounting, inventory);
  });

  tearDown(() => db.close());

  Future<int> glBalance(String financialAccountId) async {
    final account = await (db.select(db.financialAccounts)
          ..where((f) => f.id.equals(financialAccountId)))
        .getSingle();
    return accounting.accountBalance(account.glAccountId);
  }

  Future<int> accountBalanceByCode(String code) async {
    final account = await accounting.accountByCode(code);
    return accounting.accountBalance(account.id);
  }

  test('سناریوی کامل کسب‌وکار: خرید، فروش، برگشت، مالی، پشتیبان و صحت مجدد',
      () async {
    // ── گام ۱: ایجاد تأمین‌کننده ──
    await persons.add(name: 'پخش نگین', type: PersonType.supplier);
    var allPersons = await db.select(db.persons).get();
    final supplier = allPersons.firstWhere((p) => p.name == 'پخش نگین');

    // ── گام ۲: ایجاد مشتری ──
    await persons.add(name: 'مشتری نمونه', type: PersonType.customer);
    allPersons = await db.select(db.persons).get();
    final customer = allPersons.firstWhere((p) => p.name == 'مشتری نمونه');

    // ── گام ۳: ایجاد دو کالای آزمایشی ──
    await products.createProduct(ProductInput(
      name: 'خودکار',
      unitId: 'unit_adad',
      purchasePrice: 2000,
      salePrice: 3000,
    ));
    await products.createProduct(ProductInput(
      name: 'دفتر',
      unitId: 'unit_adad',
      purchasePrice: 5000,
      salePrice: 8000,
    ));
    final allProducts = await products.getProductsWithStock();
    final pen = allProducts.firstWhere((p) => p.product.name == 'خودکار').product;
    final notebook = allProducts.firstWhere((p) => p.product.name == 'دفتر').product;

    // حساب مالی: صندوق با موجودی افتتاحیه ۵۰۰٬۰۰۰
    await accounts.add(
      name: 'صندوق اصلی',
      type: FinancialAccountType.cash,
      openingBalance: 500000,
      openingDate: DateTime.now(),
    );
    final accountId = (await db.select(db.financialAccounts).get()).first.id;
    expect(await glBalance(accountId), 500000);

    // ── گام ۴: ثبت خرید نسیه (خودکار ۱۰×۲۰۰۰ + دفتر ۴×۵۰۰۰ = ۴۰٬۰۰۰) ──
    final purchaseId = await purchases.createPurchase(PurchaseInvoiceInput(
      items: [
        PurchaseItemInput(productId: pen.id, quantity: 10, unitPrice: 2000),
        PurchaseItemInput(productId: notebook.id, quantity: 4, unitPrice: 5000),
      ],
      supplierId: supplier.id,
      date: DateTime.now(),
    ));
    expect(purchaseId, isNotEmpty);
    expect(await inventory.currentStock(pen.id), 10);
    expect(await inventory.currentStock(notebook.id), 4);
    expect(await persons.balance(supplier.id), -40000);

    // ── گام ۵: پرداخت ۱۰٬۰۰۰ به تأمین‌کننده ──
    await transactions.registerPayment(
      personId: supplier.id,
      financialAccountId: accountId,
      amount: 10000,
      date: DateTime.now(),
      method: PaymentMethod.cash,
      allowNegativeBalance: false,
    );
    expect(await persons.balance(supplier.id), -30000);
    expect(await glBalance(accountId), 500000 - 10000);

    // ── گام ۶: کنترل موجودی انبار پس از خرید ──
    expect(await inventory.currentStock(pen.id), 10);
    expect(await inventory.weightedAverageCost(pen.id), 2000);
    expect(await inventory.weightedAverageCost(notebook.id), 5000);

    // ── گام ۷: فروش نقدی (خودکار ۳×۳۰۰۰ = ۹٬۰۰۰) ──
    final sale1 = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: pen.id, quantity: 3, unitPrice: 3000)],
      paidAmount: 9000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));
    expect(await inventory.currentStock(pen.id), 7);
    expect(await glBalance(accountId), 490000 + 9000);

    // ── گام ۸: فروش نسیه (دفتر ۲×۸۰۰۰ = ۱۶٬۰۰۰) ──
    final sale2 = await sales.createInvoice(SaleInvoiceInput(
      items: [
        SaleItemInput(productId: notebook.id, quantity: 2, unitPrice: 8000)
      ],
      customerId: customer.id,
      date: DateTime.now(),
    ));
    expect(await persons.balance(customer.id), 16000);
    expect(await inventory.currentStock(notebook.id), 2);

    // ── گام ۹: دریافت ۶٬۰۰۰ از مشتری ──
    await transactions.registerReceipt(
      personId: customer.id,
      financialAccountId: accountId,
      amount: 6000,
      date: DateTime.now(),
      method: PaymentMethod.cash,
    );
    expect(await persons.balance(customer.id), 10000);
    expect(await glBalance(accountId), 499000 + 6000);

    // ── گام ۱۰: ثبت هزینه عملیاتی (اجاره ۵۱۰۱ — ۵٬۰۰۰) ──
    await transactions.registerExpense(
      title: 'اجاره مغازه',
      categoryCode: '5101',
      amount: 5000,
      date: DateTime.now(),
      financialAccountId: accountId,
      allowNegativeBalance: false,
    );
    expect(await glBalance(accountId), 505000 - 5000);
    expect(await accountBalanceByCode('5101'), 5000);

    // ── گام ۱۱: برگشت از فروش نسیه (۱ عدد دفتر، بدون استرداد نقدی) ──
    final sale2Items = await (db.select(db.salesInvoiceItems)
          ..where((i) => i.invoiceId.equals(sale2)))
        .get();
    await sales.createSaleReturn(SaleReturnInput(
      saleInvoiceId: sale2,
      items: [
        SaleReturnItemInput(
          saleItemId: sale2Items.first.id,
          productId: notebook.id,
          quantity: 1,
        )
      ],
      date: DateTime.now(),
      reason: 'انصراف مشتری',
    ));

    // ── گام ۱۲: کنترل موجودی نهایی ──
    expect(await inventory.currentStock(pen.id), 7);
    expect(await inventory.currentStock(notebook.id), 3);

    // ── گام ۱۳: مانده مشتری (۱۶٬۰۰۰ − ۶٬۰۰۰ − ۸٬۰۰۰) ──
    expect(await persons.balance(customer.id), 2000);

    // ── گام ۱۴: مانده تأمین‌کننده (−۴۰٬۰۰۰ + ۱۰٬۰۰۰) ──
    expect(await persons.balance(supplier.id), -30000);

    // ── گام ۱۵: موجودی صندوق (۵۰۰ − ۱۰ + ۹ + ۶ − ۵ = ۵۰۰ هزار تومان) ──
    expect(await glBalance(accountId), 500000);

    // ── گام ۱۶: سود ناخالص (درآمد ۱۷٬۰۰۰ − بهای تمام‌شده ۱۱٬۰۰۰ = ۶٬۰۰۰) ──
    expect(await accountBalanceByCode(DefaultAccounts.salesRevenue), 25000 - 8000);
    expect(await accountBalanceByCode(DefaultAccounts.cogs), 16000 - 5000);
    final revenue = await accountBalanceByCode(DefaultAccounts.salesRevenue);
    final cogs = await accountBalanceByCode(DefaultAccounts.cogs);
    expect(revenue - cogs, 6000);

    // ── گام ۱۷: گزارش سود و زیان ──
    final now = DateTime.now();
    final totals = await accounting.incomeExpenseTotals(
      from: DateTime(now.year, now.month, now.day)
          .subtract(const Duration(days: 1)),
      to: DateTime(now.year, now.month, now.day + 1),
    );
    expect(totals.income, 17000);
    expect(totals.expense, 5000);
    expect(totals.net, 12000);

    // ── گام ۱۸: تراز آزمایشی — توازن کل دفتر ──
    final debitSum = db.journalLines.debit.sum();
    final creditSum = db.journalLines.credit.sum();
    final row = await (db.selectOnly(db.journalLines)
          ..addColumns([debitSum, creditSum]))
        .getSingle();
    expect(row.read(debitSum), row.read(creditSum));

    // حسابرسی: فروش و خرید ثبت شده‌اند
    expect(await audit.countForSection('sale'), greaterThanOrEqualTo(1));
    expect(await audit.countForSection('purchase'), greaterThanOrEqualTo(1));

    // ── گام ۱۹: تهیه نسخه پشتیبان (در محیط آزمایشی فایل‌محور) ──
    final tempDir = await Directory.systemTemp.createTemp('rahmati-integration');
    final dbPath =
        '${tempDir.path}${Platform.pathSeparator}integration.sqlite';
    final backupsDir =
        Directory('${tempDir.path}${Platform.pathSeparator}backups');
    backupsDir.createSync(recursive: true);

    final fileDb = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
    await fileDb.into(fileDb.categories).insert(CategoriesCompanion(
          id: const Value('marker'),
          name: const Value('نشانه پشتیبان'),
          createdAt: Value(DateTime.now()),
        ));
    await fileDb.close();

    final service = BackupService(
      databasePath: () async => dbPath,
      backupsDirectory: () async => backupsDir,
    );
    final backup = await service.createBackup();
    expect(backup.existsSync(), isTrue);
    expect((await service.checkHealth(backup)).isHealthy, isTrue);

    // ── گام ۲۰: بازیابی نسخه پشتیبان در محیط آزمایشی ──
    final db2 = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
    await db2.into(db2.categories).insert(CategoriesCompanion(
          id: const Value('extra'),
          name: const Value('بعد از پشتیبان'),
          createdAt: Value(DateTime.now()),
        ));
    await db2.close();

    final result = await service.restoreFrom(backup, closeDatabase: () async {});
    expect(result.success, isTrue);

    final db3 = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
    final categories = await db3.select(db3.categories).get();
    expect(categories.length, 1);
    expect(categories.first.id, 'marker');
    await db3.close();
    await tempDir.delete(recursive: true);

    // ── گام ۲۱: بررسی مجدد صحت تمام اطلاعات ──
    final issues = await reconciliation.runAllChecks();
    final errors = issues
        .where((issue) => issue.severity == ReconciliationSeverity.error)
        .toList();
    expect(errors, isEmpty,
        reason: 'مغایرت‌های یافت‌شده: ${issues.map((i) => i.title).join(' | ')}');
  });
}
