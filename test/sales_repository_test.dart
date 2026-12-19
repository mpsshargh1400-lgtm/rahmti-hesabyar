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
import 'package:rahmati_hesabyar/data/repositories/sales_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/transactions_repository.dart';

/// تست‌های مرحله ۴: فاکتور فروش، اثر بر انبار و اسناد دوطرفه
void main() {
  late AppDatabase db;
  late InventoryRepository inventory;
  late ProductRepository products;
  late AccountingRepository accounting;
  late PersonRepository persons;
  late FinancialAccountRepository accounts;
  late TransactionsRepository transactions;
  late SalesRepository sales;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    inventory = InventoryRepository(db);
    products = ProductRepository(db, inventory);
    accounting = AccountingRepository(db);
    persons = PersonRepository(db);
    accounts = FinancialAccountRepository(db, accounting);
    transactions = TransactionsRepository(db, accounting);
    sales = SalesRepository(db, accounting, inventory, transactions);
  });

  tearDown(() => db.close());

  Future<Product> seedProduct({
    String name = 'پیراهن',
    double initial = 10,
    int purchase = 1000,
    int sale = 1500,
  }) async {
    await products.createProduct(ProductInput(
      name: name,
      unitId: 'unit_adad',
      purchasePrice: purchase,
      salePrice: sale,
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

  Future<String> seedCustomer() async {
    await persons.add(name: 'مشتری آزمایشی', type: PersonType.customer);
    final list = await db.select(db.persons).get();
    return list.first.id;
  }

  Future<int> glBalance(String financialAccountId) async {
    final account = await (db.select(db.financialAccounts)
          ..where((f) => f.id.equals(financialAccountId)))
        .getSingle();
    return accounting.accountBalance(account.glAccountId);
  }

  test('فروش پرداخت‌شده موجودی را کم و صندوق را زیاد می‌کند', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();

    final id = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 1500)],
      paidAmount: 3000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    expect(id, isNotEmpty);
    expect(await inventory.currentStock(product.id), 8);
    expect(await glBalance(accountId), 1000000 + 3000);
  });

  test('فروش بیش از موجودی رد می‌شود و هیچ ردی ثبت نمی‌شود', () async {
    final product = await seedProduct(initial: 5);
    final customerId = await seedCustomer();

    await expectLater(
      sales.createInvoice(SaleInvoiceInput(
        items: [SaleItemInput(productId: product.id, quantity: 6, unitPrice: 1500)],
        customerId: customerId,
        date: DateTime.now(),
      )),
      throwsA(isA<FinanceValidationException>()),
    );

    expect(await inventory.currentStock(product.id), 5);
    expect(await db.select(db.salesInvoices).get(), isEmpty);
    expect(await db.select(db.salesInvoiceItems).get(), isEmpty);
  });

  test('فروش نسیه بدون انتخاب مشتری ممنوع است', () async {
    final product = await seedProduct();

    await expectLater(
      sales.createInvoice(SaleInvoiceInput(
        items: [SaleItemInput(productId: product.id, quantity: 1, unitPrice: 1500)],
        paidAmount: 0,
        date: DateTime.now(),
      )),
      throwsA(isA<FinanceValidationException>()),
    );
  });

  test('فروش نسیه طلب مشتری را در اسناد ثبت می‌کند', () async {
    final product = await seedProduct();
    final customerId = await seedCustomer();

    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 3, unitPrice: 1500)],
      customerId: customerId,
      date: DateTime.now(),
    ));

    expect(await persons.balance(customerId), 4500);
  });

  test('پرداخت جزئی وضعیت partial و مانده درست می‌سازد', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();
    final customerId = await seedCustomer();

    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 4, unitPrice: 1500)],
      customerId: customerId,
      paidAmount: 2500,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    final invoice = await db.select(db.salesInvoices).getSingle();
    expect(invoice.status, SaleStatus.partial.code);
    expect(await persons.balance(customerId), 6000 - 2500);
  });

  test('ثبت دریافت بابت فاکتور مانده را صفر و وضعیت را paid می‌کند', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();
    final customerId = await seedCustomer();

    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 4, unitPrice: 1500)],
      customerId: customerId,
      paidAmount: 1000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));
    final invoice = await db.select(db.salesInvoices).getSingle();

    await sales.registerInvoicePayment(
      invoiceId: invoice.id,
      financialAccountId: accountId,
      amount: 5000,
      method: PaymentMethod.cash,
    );

    final updated = await db.select(db.salesInvoices).getSingle();
    expect(updated.status, SaleStatus.paid.code);
    expect(await persons.balance(customerId), 0);
  });

  test('ابطال فاکتور موجودی را برمی‌گرداند و اسناد متوازن می‌ماند', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();

    final id = await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 4, unitPrice: 1500)],
      paidAmount: 6000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    await sales.cancelInvoice(id);

    expect(await inventory.currentStock(product.id), 10);
    final invoice = await db.select(db.salesInvoices).getSingle();
    expect(invoice.status, SaleStatus.cancelled.code);
    expect(await glBalance(accountId), 1000000);

    // توازن کل دفتر: مجموع بدهکار = مجموع بستانکار
    final debitSum = db.journalLines.debit.sum();
    final creditSum = db.journalLines.credit.sum();
    final row = await (db.selectOnly(db.journalLines)
          ..addColumns([debitSum, creditSum]))
        .getSingle();
    expect(row.read(debitSum), row.read(creditSum));
  });

  test('شماره فاکتورها یکتا و پیوسته است', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();

    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 1, unitPrice: 1500)],
      paidAmount: 1500,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));
    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 1, unitPrice: 1500)],
      paidAmount: 1500,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    final invoices = await db.select(db.salesInvoices).get();
    final numbers = invoices.map((e) => e.invoiceNumber).toList()..sort();
    expect(numbers, [1, 2]);
  });

  test('سود امروز برابر فروش منهای بهای تمام‌شده است', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();

    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 1500)],
      paidAmount: 3000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    final stats = await sales.watchTodayStats().first;
    expect(stats.totalSales, 3000);
    expect(stats.totalCost, 2000);
    expect(stats.profit, 1000);
  });
}
