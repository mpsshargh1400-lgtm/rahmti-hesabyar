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

/// تست‌های مرحله ۴ — خرید، تخصیص بهای تمام‌شده و برگشت به تأمین‌کننده
void main() {
  late AppDatabase db;
  late InventoryRepository inventory;
  late ProductRepository products;
  late AccountingRepository accounting;
  late PersonRepository persons;
  late FinancialAccountRepository accounts;
  late TransactionsRepository transactions;
  late PurchasesRepository purchases;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    inventory = InventoryRepository(db);
    products = ProductRepository(db, inventory);
    accounting = AccountingRepository(db);
    persons = PersonRepository(db);
    accounts = FinancialAccountRepository(db, accounting);
    transactions = TransactionsRepository(db, accounting);
    purchases = PurchasesRepository(db, accounting, inventory, transactions);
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

  Future<String> seedSupplier() async {
    await persons.add(name: 'تأمین‌کننده آزمایشی', type: PersonType.supplier);
    final list = await db.select(db.persons).get();
    return list.first.id;
  }

  Future<int> glBalance(String financialAccountId) async {
    final account = await (db.select(db.financialAccounts)
          ..where((f) => f.id.equals(financialAccountId)))
        .getSingle();
    return accounting.accountBalance(account.glAccountId);
  }

  test('خرید پرداخت‌شده موجودی را زیاد و صندوق را کم می‌کند', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();

    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 5, unitPrice: 1000)],
      paidAmount: 5000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    expect(await inventory.currentStock(product.id), 5);
    expect(await glBalance(accountId), 1000000 - 5000);
    expect(await inventory.weightedAverageCost(product.id), 1000);
  });

  test('هزینه حمل به بهای تمام‌شده تخصیص می‌یابد (شفاف)', () async {
    final productA = await seedProduct(name: 'کالا الف');
    final productB = await seedProduct(name: 'کالا ب');
    final accountId = await seedAccount();

    // دو ردیف با ارزش خالص برابر (۵۰۰۰ و ۵۰۰۰) + ۱۰۰۰ هزینه حمل
    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [
        PurchaseItemInput(productId: productA.id, quantity: 5, unitPrice: 1000),
        PurchaseItemInput(productId: productB.id, quantity: 5, unitPrice: 1000),
      ],
      shippingCost: 1000,
      paidAmount: 0,
      date: DateTime.now(),
    ));

    // سهم هر ردیف از حمل: ۵۰۰ → بهای هر واحد: (۵۰۰۰ + ۵۰۰) / ۵ = ۱۱۰۰
    final avgA = await inventory.weightedAverageCost(productA.id);
    final avgB = await inventory.weightedAverageCost(productB.id);
    expect(avgA, closeTo(1100, 2));
    expect(avgB, closeTo(1100, 2));
    expect(await glBalance(accountId), 1000000); // پرداختی نداشت
  });

  test('خرید نسیه بدون تأمین‌کننده ممنوع است', () async {
    final product = await seedProduct();
    await expectLater(
      purchases.createPurchase(PurchaseInvoiceInput(
        items: [PurchaseItemInput(productId: product.id, quantity: 1, unitPrice: 1000)],
        paidAmount: 0,
        date: DateTime.now(),
      )),
      throwsA(isA<FinanceValidationException>()),
    );
  });

  test('خرید نسیه بدهی تأمین‌کننده را ثبت می‌کند', () async {
    final product = await seedProduct();
    final supplierId = await seedSupplier();

    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 4, unitPrice: 1000)],
      supplierId: supplierId,
      date: DateTime.now(),
    ));

    expect(await persons.balance(supplierId), -4000); // بستانکار: ما بدهکاریم
    expect(await inventory.currentStock(product.id), 4);
  });

  test('ثبت دوباره فاکتور تأمین‌کننده با همان شماره ممنوع است', () async {
    final product = await seedProduct();
    final supplierId = await seedSupplier();
    final accountId = await seedAccount();

    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 1, unitPrice: 1000)],
      supplierId: supplierId,
      supplierInvoiceNumber: 'SUP-101',
      paidAmount: 1000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    await expectLater(
      purchases.createPurchase(PurchaseInvoiceInput(
        items: [PurchaseItemInput(productId: product.id, quantity: 1, unitPrice: 1000)],
        supplierId: supplierId,
        supplierInvoiceNumber: 'SUP-101',
        paidAmount: 1000,
        financialAccountId: accountId,
        date: DateTime.now(),
      )),
      throwsA(isA<FinanceValidationException>()),
    );
  });

  test('ثبت پرداخت جزئی خرید بدهی را کم می‌کند', () async {
    final product = await seedProduct();
    final supplierId = await seedSupplier();
    final accountId = await seedAccount();

    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 4, unitPrice: 1000)],
      supplierId: supplierId,
      paidAmount: 1000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));
    final purchase = await db.select(db.purchases).getSingle();
    expect(purchase.status, SaleStatus.partial.code);

    await purchases.registerPurchasePayment(
      purchaseId: purchase.id,
      financialAccountId: accountId,
      amount: 3000,
      method: PaymentMethod.cash,
    );
    final updated = await db.select(db.purchases).getSingle();
    expect(updated.status, SaleStatus.paid.code);
    expect(await persons.balance(supplierId), 0);
  });

  test('برگشت به تأمین‌کننده موجودی و بدهی را اصلاح می‌کند', () async {
    final product = await seedProduct();
    final supplierId = await seedSupplier();
    final accountId = await seedAccount();

    final purchaseId = await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 6, unitPrice: 1000)],
      supplierId: supplierId,
      date: DateTime.now(),
    ));
    final items = await db.select(db.purchaseItems).get();

    await purchases.createPurchaseReturn(
      purchaseId: purchaseId,
      items: [(items.first, 2.0)],
      date: DateTime.now(),
      cashReceived: 2000,
      financialAccountId: accountId,
      reason: 'کالا معیوب بود',
    );

    expect(await inventory.currentStock(product.id), 4);
    // بدهی ۶۰۰۰ منفی بود؛ ۲۰۰۰ کاهش بدهی + ۲۰۰۰ دریافت نقد
    expect(await persons.balance(supplierId), -4000);
    expect(await glBalance(accountId), 1000000 + 2000);

    // برگشت بیش از خریداری‌شده ممنوع
    await expectLater(
      purchases.createPurchaseReturn(
        purchaseId: purchaseId,
        items: [(items.first, 10.0)],
        date: DateTime.now(),
      ),
      throwsA(isA<FinanceValidationException>()),
    );
    expect(await inventory.currentStock(product.id), 4);
  });

  test('ابطال خرید با برگشت کامل موجودی و اسناد انجام می‌شود', () async {
    final product = await seedProduct();
    final supplierId = await seedSupplier();

    final purchaseId = await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 5, unitPrice: 1000)],
      supplierId: supplierId,
      date: DateTime.now(),
    ));

    await purchases.cancelPurchase(purchaseId);

    expect(await inventory.currentStock(product.id), 0);
    expect(await persons.balance(supplierId), 0);
    final purchase = await db.select(db.purchases).getSingle();
    expect(purchase.status, SaleStatus.cancelled.code);

    // توازن کل دفتر
    final debitSum = db.journalLines.debit.sum();
    final creditSum = db.journalLines.credit.sum();
    final row = await (db.selectOnly(db.journalLines)
          ..addColumns([debitSum, creditSum]))
        .getSingle();
    expect(row.read(debitSum), row.read(creditSum));
  });

  test('ابطال خریدِ فروخته‌شده ممنوع است (کنترل موجودی قابل فروش)', () async {
    final product = await seedProduct();
    final supplierId = await seedSupplier();
    final accountId = await seedAccount();
    final sales = SalesRepository(db, accounting, inventory, transactions);

    final purchaseId = await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 5, unitPrice: 1000)],
      supplierId: supplierId,
      date: DateTime.now(),
    ));

    // بخشی از کالا فروخته می‌شود
    await sales.createInvoice(SaleInvoiceInput(
      items: [SaleItemInput(productId: product.id, quantity: 2, unitPrice: 1500)],
      paidAmount: 3000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    await expectLater(
      purchases.cancelPurchase(purchaseId),
      throwsA(isA<FinanceValidationException>()),
    );
    expect(await inventory.currentStock(product.id), 3);
  });

  test('میانگین موزون با ورود دوم به‌روز می‌شود', () async {
    final product = await seedProduct(name: 'کالا میانگین');
    final accountId = await seedAccount();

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

    expect(await inventory.weightedAverageCost(product.id), 1500);
    // موجودی: ۲۰ عدد با ارزش ۳۰٬۰۰۰
    expect(await inventory.stockValue(product.id), 30000);
  });

  test('خرید جدید میانگین را به‌روز می‌کند ولی سوابق گردش قبلی دست‌نخورده می‌ماند', () async {
    final product = await seedProduct(initial: 10, purchase: 1000);
    final accountId = await seedAccount();

    expect(await inventory.weightedAverageCost(product.id), 1000);

    await purchases.createPurchase(PurchaseInvoiceInput(
      items: [PurchaseItemInput(productId: product.id, quantity: 10, unitPrice: 3000)],
      paidAmount: 30000,
      financialAccountId: accountId,
      date: DateTime.now(),
    ));

    // (10×1000 + 10×3000) / 20 = 2000
    expect(await inventory.weightedAverageCost(product.id), 2000);
    // سوابق گردش قبلی تغییر نکرده است
    final movements = await db.select(db.inventoryMovements).get();
    expect(movements.length, 2);
    expect(movements.first.unitPrice, 1000);
  });
}
