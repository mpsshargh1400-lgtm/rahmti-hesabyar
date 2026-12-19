import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rahmati_hesabyar/data/database/app_database.dart';
import 'package:rahmati_hesabyar/data/finance_models.dart';
import 'package:rahmati_hesabyar/data/models.dart';
import 'package:rahmati_hesabyar/data/repositories/accounting_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/financial_account_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/inventory_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/person_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/product_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/purchases_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/sales_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/transactions_repository.dart';

/// تست‌های مرحله ۴ — فروش: میانگین موزون، مالیات، سقف اعتبار،
/// حداقل قیمت، برگشت از فروش (سالم و معیوب)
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
  });

  tearDown(() => db.close());

  Future<Product> seedProduct({String name = 'کالا یک', int purchase = 1000, double initial = 0}) async {
    await products.createProduct(ProductInput(
      name: name,
      unitId: 'unit_adad',
      purchasePrice: purchase,
      salePrice: purchase + 500,
      initialStock: initial,
    ));
    final list = await products.getProductsWithStock();
    return list.firstWhere((p) => p.product.name == name).product;
  }

  Future<String> seedAccount({int opening = 1000000}) async {
    await accounts.add(
      name: 'صندوق اصلی',
      type: FinancialAccountType.cash,
      openingBalance: opening,
      openingDate: DateTime.now(),
    );
    final list = await db.select(db.financialAccounts).get();
    return list.first.id;
  }

  Future<String> seedCustomer({int? creditLimit}) async {
    await persons.add(name: 'مشتری آزمایشی', type: PersonType.customer);
    final list = await db.select(db.persons).get();
    final person = list.first;
    if (creditLimit != null) {
      await (db.update(db.persons)..where((p) => p.id.equals(person.id)))
          .write(PersonsCompanion(creditLimit: Value(creditLimit)));
    }
    return person.id;
  }

  test('بهای تمام‌شده فروش از میانگین موزون محاسبه می‌شود', () async {
    final product = await seedProduct(name: 'کالا میانگین');
    final accountId = await seedAccount();

    // ۱۰ عدد به ۱۰۰۰ و ۱۰ عدد به ۲۰۰۰ → میانگین ۱۵۰۰
    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 10, unitPrice: 1000)],
      paidAmount: 10000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));
    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 10, unitPrice: 2000)],
      paidAmount: 20000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    final invoiceId = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 6, unitPrice: 2500)],
      paidAmount: 15000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    final invoice = await (db.select(db.salesInvoices)
          ..where((s) => s.id.equals(invoiceId)))
        .getSingle();
    // بهای تمام‌شده: ۶ × ۱۵۰۰ = ۹۰۰۰ (نه قیمت خرید فعلی ۲۰۰۰)
    expect(invoice.costAmount, 9000);
    expect(invoice.total, 15000);
    // میانگین پس از فروش تغییر نمی‌کند
    expect(await inventory.weightedAverageCost(product.id), 1500);
    // سود ناخالص فاکتور: ۱۵۰۰۰ − ۹۰۰۰ = ۶۰۰۰
    final item = await db.select(db.salesInvoiceItems).getSingle();
    expect(item.lineCost, 9000);
  });

  test('مالیات به مبلغ فاکتور اضافه و از سود ناخالص جدا می‌شود', () async {
    final product = await seedProduct(initial: 10, purchase: 1000);
    final accountId = await seedAccount();

    // فروش ۴ عدد × ۱۵۰۰ = ۶۰۰۰ + مالیات ۶۰۰ → کل ۶۶۰۰؛ بها: ۴۰۰۰
    final invoiceId = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 4, unitPrice: 1500)],
      taxAmount: 600,
      paidAmount: 6600,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    final invoice = await (db.select(db.salesInvoices)
          ..where((s) => s.id.equals(invoiceId)))
        .getSingle();
    expect(invoice.total, 6600);
    expect(invoice.costAmount, 4000);

    final stats = await sales.watchTodayStats().first;
    // فروش خالص (بدون مالیات): ۶۰۰۰ — سود: ۲۰۰۰
    expect(stats.totalSales, 6000);
    expect(stats.profit, 2000);
  });

  test('فروش ترکیبی نقد و نسیه وضعیت partial می‌سازد', () async {
    final product = await seedProduct(initial: 5, purchase: 1000);
    final accountId = await seedAccount();
    final customerId = await seedCustomer();

    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 1500)],
      customerId: customerId,
      paidAmount: 1000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    final invoice = await db.select(db.salesInvoices).getSingle();
    expect(invoice.status, SaleStatus.partial.code);
    expect(await persons.balance(customerId), 2000);
  });

  test('فروش بالای سقف اعتبار ممنوع است مگر با تأیید کاربر', () async {
    final product = await seedProduct(initial: 10, purchase: 1000);
    final customerId = await seedCustomer(creditLimit: 3000);

    // فروش نسیه ۴۰۰۰ با سقف ۳۰۰۰ → رد
    await expectLater(
      sales.createInvoice(SaleInvoiceInput(
        items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 2000)],
        customerId: customerId,
        paidAmount: 0,
        date: DateTime.now(),
      )),
      throwsA(isA<FinanceValidationException>()),
    );

    // با تأیید کاربر (allowOverCredit) ثبت می‌شود
    final invoiceId = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 2000)],
      customerId: customerId,
      paidAmount: 0,
      date: DateTime.now(),
      allowOverCredit: true,
      notes: 'مشتری خوش‌حساب',
    ));
    final invoice = await (db.select(db.salesInvoices)
          ..where((s) => s.id.equals(invoiceId)))
        .getSingle();
    expect(invoice.notes, contains('سقف اعتبار'));
    expect(await persons.balance(customerId), 4000);
  });

  test('فروش کمتر از حداقل قیمت فروش مجاز ممنوع است', () async {
    final product = await seedProduct(initial: 5, purchase: 1000);
    final accountId = await seedAccount();
    await (db.update(db.products)..where((p) => p.id.equals(product.id)))
        .write(const ProductsCompanion(minSalePrice: Value(1200)));

    await expectLater(
      sales.createInvoice(SaleInvoiceInput(
        items: [SaleItemInput(productId: product.id, quantity: 1, unitPrice: 1100)],
        paidAmount: 1100,
        financialAccountId: accountId,
        date: DateTime.now(),
      )),
      throwsA(isA<FinanceValidationException>()),
    );
  });

  test('برگشت از فروش موجودی را برمی‌گرداند و مانده مشتری را اصلاح می‌کند', () async {
    final product = await seedProduct(initial: 10, purchase: 1000);
    final customerId = await seedCustomer();

    // فروش نسیه ۳ عدد × ۱۵۰۰
    final invoiceId = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 3, unitPrice: 1500)],
      customerId: customerId,
      date: DateTime.now(),
    ));
    expect(await inventory.currentStock(product.id), 7);
    expect(await persons.balance(customerId), 4500);

    final invoiceItem = await db.select(db.salesInvoiceItems).getSingle();

    // برگشت ۱ عدد بدون استرداد نقدی (بدهی مشتری کم می‌شود)
    final returnId = await sales.createSaleReturn(SaleReturnInput(
      saleInvoiceId: invoiceId,
      items: [SaleReturnItemInput(
        saleItemId: invoiceItem.id,
        productId: product.id,
        quantity: 1,
      )],
      date: DateTime.now(),
      reason: 'انصراف مشتری',
    ));

    expect(returnId, isNotEmpty);
    expect(await inventory.currentStock(product.id), 8);
    expect(await persons.balance(customerId), 3000);

    // برگشت بیش از فروخته‌شده ممنوع
    await expectLater(
      sales.createSaleReturn(SaleReturnInput(
        saleInvoiceId: invoiceId,
        items: [SaleReturnItemInput(
          saleItemId: invoiceItem.id,
          productId: product.id,
          quantity: 5,
        )],
        date: DateTime.now(),
      )),
      throwsA(isA<FinanceValidationException>()),
    );

    // توازن کل دفتر
    final debitSum = db.journalLines.debit.sum();
    final creditSum = db.journalLines.credit.sum();
    final row = await (db.selectOnly(db.journalLines)
          ..addColumns([debitSum, creditSum]))
        .getSingle();
    expect(row.read(debitSum), row.read(creditSum));
  });

  test('برگشت نقدی به مشتریِ پرداخت‌کرده و انتقال معیوب به ضایعات', () async {
    final product = await seedProduct(initial: 10, purchase: 1000);
    final accountId = await seedAccount();

    // فروش نقدی ۲ عدد × ۱۵۰۰
    final invoiceId = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 1500)],
      paidAmount: 3000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));
    final invoiceItem = await db.select(db.salesInvoiceItems).getSingle();

    // برگشت ۱ عدد معیوب با استرداد کامل نقدی
    final returnId = await sales.createSaleReturn(SaleReturnInput(
      saleInvoiceId: invoiceId,
      items: [SaleReturnItemInput(
        saleItemId: invoiceItem.id,
        productId: product.id,
        quantity: 1,
        defective: true,
      )],
      date: DateTime.now(),
      refundAmount: 1500,
      financialAccountId: accountId,
      reason: 'کالا معیوب بود',
    ));

    expect(returnId, isNotEmpty);
    // کالای معیوب به ضایعات رفته: موجودی فروش‌پذیر همان ۸ می‌ماند
    expect(await inventory.currentStock(product.id), 8);
    // صندوق: ۱٬۰۰۰٬۰۰۰ + ۳٬۰۰۰ − ۱٬۵۰۰
    final account = await (db.select(db.financialAccounts)
          ..where((f) => f.id.equals(accountId)))
        .getSingle();
    expect(await accounting.accountBalance(account.glAccountId), 1001500);

    // هزینه ضایعات ثبت شده است
    final scrap = await accounting.accountByCode(DefaultAccounts.scrapExpense);
    expect(await accounting.accountBalance(scrap.id), 1000); // بهای میانگین

    // توازن کل دفتر
    final debitSum = db.journalLines.debit.sum();
    final creditSum = db.journalLines.credit.sum();
    final row = await (db.selectOnly(db.journalLines)
          ..addColumns([debitSum, creditSum]))
        .getSingle();
    expect(row.read(debitSum), row.read(creditSum));
  });

  test('استرداد نقدی برای فاکتور بدون مشتری باید کامل باشد', () async {
    final product = await seedProduct(initial: 5, purchase: 1000);
    final accountId = await seedAccount();

    final invoiceId = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 1500)],
      paidAmount: 3000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));
    final invoiceItem = await db.select(db.salesInvoiceItems).getSingle();

    // برگشت با استرداد جزئی برای فاکتور بدون مشتری → رد
    await expectLater(
      sales.createSaleReturn(SaleReturnInput(
        saleInvoiceId: invoiceId,
        items: [SaleReturnItemInput(
          saleItemId: invoiceItem.id,
          productId: product.id,
          quantity: 1,
        )],
        date: DateTime.now(),
        refundAmount: 500,
        financialAccountId: accountId,
      )),
      throwsA(isA<FinanceValidationException>()),
    );

    // با استرداد کامل ثبت می‌شود
    await sales.createSaleReturn(SaleReturnInput(
      saleInvoiceId: invoiceId,
      items: [SaleReturnItemInput(
        saleItemId: invoiceItem.id,
        productId: product.id,
        quantity: 1,
      )],
      date: DateTime.now(),
      refundAmount: 1500,
      financialAccountId: accountId,
    ));
    expect(await inventory.currentStock(product.id), 5);
  });
}
