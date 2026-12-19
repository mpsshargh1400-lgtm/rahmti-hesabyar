import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rahmati_hesabyar/data/database/app_database.dart';
import 'package:rahmati_hesabyar/data/models.dart';
import 'package:rahmati_hesabyar/data/repositories/inventory_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/product_repository.dart';

void main() {
  late AppDatabase db;
  late InventoryRepository inventory;
  late ProductRepository products;
  late String unitId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    inventory = InventoryRepository(db);
    products = ProductRepository(db, inventory);
    final units = await db.select(db.units).get();
    unitId = units.first.id;
  });

  tearDown(() async {
    await db.close();
  });

  ProductInput input(String name, {double initial = 0}) {
    return ProductInput(
      name: name,
      unitId: unitId,
      purchasePrice: 1000,
      salePrice: 1500,
      initialStock: initial,
    );
  }

  test('واحدهای اندازه‌گیری نمونه در اولین اجرا ثبت می‌شوند', () async {
    final units = await inventory.getUnits();
    final names = units.map((u) => u.name).toList();
    expect(names, containsAll(['عدد', 'بسته', 'کارتن', 'کیلوگرم', 'لیتر']));
  });

  test('ورود کالا موجودی را افزایش می‌دهد و گردش ثبت می‌شود', () async {
    await products.createProduct(input('قلم', initial: 2));
    final id = (await products.getProductsWithStock()).single.product.id;
    await inventory.registerEntry(
      productId: id,
      quantity: 5,
      operation: EntryOperation.manual,
      unitPrice: 900,
      date: DateTime.now(),
    );
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 7.0);
    final movements = await db.select(db.inventoryMovements).get();
    expect(movements.length, 2);
    expect(movements.last.unitPrice, 900);
  });

  test('خروج کالا موجودی را کاهش می‌دهد و علت ثبت می‌شود', () async {
    await products.createProduct(input('دفتر', initial: 10));
    final id = (await products.getProductsWithStock()).single.product.id;
    await inventory.registerExit(
      productId: id,
      quantity: 3,
      reason: ExitReason.internalUse,
      date: DateTime.now(),
    );
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 7.0);
    final movements = await db.select(db.inventoryMovements).get();
    final exit = movements.firstWhere((m) => m.movementType == 'out');
    expect(exit.operationType, 'internalUse');
    expect(exit.quantity, -3.0);
  });

  test('ضایعات به‌عنوان نوع ضایعات ثبت می‌شود', () async {
    await products.createProduct(input('شابلون', initial: 8));
    final id = (await products.getProductsWithStock()).single.product.id;
    await inventory.registerExit(
      productId: id,
      quantity: 2,
      reason: ExitReason.waste,
      date: DateTime.now(),
    );
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 6.0);
    final movements = await db.select(db.inventoryMovements).get();
    expect(movements.last.movementType, 'waste');
  });

  test('برگشت کالا موجودی را افزایش می‌دهد', () async {
    await products.createProduct(input('سلفون', initial: 2));
    final id = (await products.getProductsWithStock()).single.product.id;
    await inventory.registerEntry(
      productId: id,
      quantity: 3,
      operation: EntryOperation.returned,
      date: DateTime.now(),
    );
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 5.0);
    final movements = await db.select(db.inventoryMovements).get();
    expect(movements.last.movementType, 'return');
  });

  test('اگر عملیات در میانه کار شکست بخورد، کل تراکنش Rollback می‌شود', () async {
    await products.createProduct(input('پوشه', initial: 0));
    final id = (await products.getProductsWithStock()).single.product.id;
    try {
      await db.transaction(() async {
        await inventory.registerEntry(
          productId: id,
          quantity: 7,
          operation: EntryOperation.manual,
          date: DateTime.now(),
        );
        // شبیه‌سازی خطا پس از ثبت گردش
        throw StateError('شبیه‌سازی خطا');
      });
      fail('باید خطا رخ می‌داد');
    } on StateError {
      // انتظار می‌رود
    }
    final movements = await db.select(db.inventoryMovements).get();
    expect(movements, isEmpty);
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 0.0);
  });

  test('اطلاعات پس از بستن و بازکردن پایگاه داده باقی می‌ماند', () async {
    final path =
        '${Directory.systemTemp.path}/rahmati_persist_${DateTime.now().millisecondsSinceEpoch}.sqlite';
    final db1 = AppDatabase.forTesting(NativeDatabase(File(path)));
    final inv1 = InventoryRepository(db1);
    final prod1 = ProductRepository(db1, inv1);
    final unitId1 = (await inv1.getUnits()).first.id;
    await prod1.createProduct(ProductInput(
      name: 'کالای ماندگار',
      code: 'PERSIST-1',
      unitId: unitId1,
      initialStock: 7,
    ));
    await db1.close();

    final db2 = AppDatabase.forTesting(NativeDatabase(File(path)));
    final inv2 = InventoryRepository(db2);
    final prod2 = ProductRepository(db2, inv2);
    final list = await prod2.getProductsWithStock();
    expect(list.length, 1);
    expect(list.single.product.name, 'کالای ماندگار');
    expect(list.single.stock, 7.0);
    await db2.close();

    try {
      File(path).deleteSync();
    } catch (_) {
      // حذف فایل تست حیاتی نیست
    }
  });
}
