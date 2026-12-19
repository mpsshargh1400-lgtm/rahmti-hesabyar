import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rahmati_hesabyar/data/database/app_database.dart';
import 'package:rahmati_hesabyar/data/finance_models.dart';
import 'package:rahmati_hesabyar/data/models.dart';
import 'package:rahmati_hesabyar/data/repositories/accounting_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/financial_account_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/inventory_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/orders_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/product_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/sales_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/transactions_repository.dart';
import 'package:rahmati_hesabyar/shared/services/backup_service.dart';

/// تست‌های مرحله ۴ — سفارش‌ها (بدون اثر تا تبدیل)، رزرو موجودی و
/// پشتیبان‌گیری/بازیابی
void main() {
  late AppDatabase db;
  late InventoryRepository inventory;
  late ProductRepository products;
  late AccountingRepository accounting;
  late FinancialAccountRepository accounts;
  late TransactionsRepository transactions;
  late SalesRepository sales;
  late OrdersRepository orders;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    inventory = InventoryRepository(db);
    products = ProductRepository(db, inventory);
    accounting = AccountingRepository(db);
    accounts = FinancialAccountRepository(db, accounting);
    transactions = TransactionsRepository(db, accounting);
    sales = SalesRepository(db, accounting, inventory, transactions);
    orders = OrdersRepository(db);
  });

  tearDown(() => db.close());

  Future<Product> seedProduct({String name = 'کالا یک', double initial = 10}) async {
    await products.createProduct(ProductInput(
      name: name,
      unitId: 'unit_adad',
      purchasePrice: 1000,
      salePrice: 1500,
      initialStock: initial,
    ));
    final list = await products.getProductsWithStock();
    return list.firstWhere((p) => p.product.name == name).product;
  }

  Future<String> seedAccount() async {
    await accounts.add(
      name: 'صندوق اصلی',
      type: FinancialAccountType.cash,
      openingBalance: 1000000,
      openingDate: DateTime.now(),
    );
    final list = await db.select(db.financialAccounts).get();
    return list.first.id;
  }

  test('سفارش ثبت‌شده اثری بر موجودی و حسابداری ندارد', () async {
    final product = await seedProduct();

    final orderId = await orders.createOrder(OrderInput(
      direction: 'sale',
      kind: 'order',
      items: [OrderItemInput(productId: product.id, quantity: 5, unitPrice: 1500)],
      date: DateTime.now(),
    ));

    expect(orderId, isNotEmpty);
    expect(await inventory.currentStock(product.id), 10);
    expect(await orders.watchOpenCount().first, 1);
    // هیچ سندی ثبت نشده است
    final entries = await db.select(db.journalEntries).get();
    expect(entries, isEmpty);
  });

  test('سفارش تأییدشده موجودی را رزرو می‌کند و لغو آزادش می‌کند', () async {
    final product = await seedProduct();

    final orderId = await orders.createOrder(OrderInput(
      direction: 'sale',
      kind: 'order',
      items: [OrderItemInput(productId: product.id, quantity: 4, unitPrice: 1500)],
      date: DateTime.now(),
    ));

    await orders.updateStatus(orderId, OrderStatus.confirmed);
    expect(await inventory.reservedStock(product.id), 4);
    expect(await inventory.sellableStock(product.id), 6);

    // فروش بیش از موجودیِ قابل فروش (رزروشده) از نظر تعداد مجاز نیست؟
    // طبق طراحی، کنترل فروش روی موجودی واقعی است؛ رزرو صرفاً نمایشی/هشدار است.
    expect(await inventory.currentStock(product.id), 10);

    await orders.cancelOrder(orderId);
    expect(await inventory.reservedStock(product.id), 0);
    expect(await inventory.sellableStock(product.id), 10);
  });

  test('تبدیل سفارش به فاکتور فروش، انبار و اسناد را واقعی می‌کند', () async {
    final product = await seedProduct();
    final accountId = await seedAccount();

    final orderId = await orders.createOrder(OrderInput(
      direction: 'sale',
      kind: 'proforma',
      items: [OrderItemInput(productId: product.id, quantity: 3, unitPrice: 1500)],
      date: DateTime.now(),
    ));
    await orders.updateStatus(orderId, OrderStatus.ready);

    final invoiceId = await orders.convertToSaleInvoice(
      orderId: orderId,
      sales: sales,
      input: SaleInvoiceInput(
        items: [
          SaleItemInput(productId: product.id, quantity: 3, unitPrice: 1500),
        ],
        paidAmount: 4500,
        financialAccountId: accountId,
        date: DateTime.now(),
        notes: 'صادرشده از پیش‌فاکتور',
      ),
    );

    expect(invoiceId, isNotEmpty);
    expect(await inventory.currentStock(product.id), 7);
    expect(await inventory.reservedStock(product.id), 0); // تبدیل‌شده دیگر رزرو نیست
    final order = await db.select(db.orders).getSingle();
    expect(order.status, OrderStatus.delivered.code);
    expect(order.convertedInvoiceId, invoiceId);

    final entries = await db.select(db.journalEntries).get();
    expect(entries.length, 1); // فقط سند فروش
  });

  group('پشتیبان‌گیری و بازیابی (بند ۱۶)', () {
    late Directory tempDir;
    late String dbPath;
    late Directory backupsDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('rahmati-test');
      dbPath = '${tempDir.path}${Platform.pathSeparator}test.sqlite';
      backupsDir = Directory('${tempDir.path}${Platform.pathSeparator}backups');
      backupsDir.createSync(recursive: true);
    });

    tearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    test('تهیه پشتیبان، بررسی سلامت و بازیابی موفق', () async {
      // داده اولیه در فایل
      final db1 = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
      await db1
          .into(db1.categories)
          .insert(CategoriesCompanion(
            id: const Value('cat-1'),
            name: const Value('عمومی'),
            createdAt: Value(DateTime.now()),
          ));
      await db1.close();

      final service = BackupService(
        databasePath: () async => dbPath,
        backupsDirectory: () async => backupsDir,
      );

      final backup = await service.createBackup();
      expect(backup.existsSync(), isTrue);
      final health = await service.checkHealth(backup);
      expect(health.isHealthy, isTrue);

      // داده جدید بعد از پشتیبان
      final db2 = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
      await db2
          .into(db2.categories)
          .insert(CategoriesCompanion(
            id: const Value('cat-2'),
            name: const Value('اضافه'),
            createdAt: Value(DateTime.now()),
          ));
      await db2.close();

      // بازیابی → داده «اضافه» نباید باشد
      final result = await service.restoreFrom(
        backup,
        closeDatabase: () async {},
      );
      expect(result.success, isTrue);

      final db3 = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
      final categories = await db3.select(db3.categories).get();
      expect(categories.length, 1);
      expect(categories.first.id, 'cat-1');
      await db3.close();

      // پشتیبان امنیتیِ قبل از بازیابی هم ساخته شده است
      final backups = await service.listBackups();
      expect(backups.length, greaterThanOrEqualTo(2));
    });

    test('فایل خراب سالم تشخیص داده می‌شود و بازیابی نمی‌شود', () async {
      final bad = File('${tempDir.path}${Platform.pathSeparator}bad.sqlite');
      await bad.writeAsString('این یک فایل پایگاه داده نیست.');

      final service = BackupService(
        databasePath: () async => dbPath,
        backupsDirectory: () async => backupsDir,
      );

      final health = await service.checkHealth(bad);
      expect(health.isHealthy, isFalse);

      final result = await service.restoreFrom(bad, closeDatabase: () async {});
      expect(result.success, isFalse);
    });
  });
}
