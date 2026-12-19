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

  ProductInput input({
    String name = 'کالا',
    String? code,
    String? barcode,
    double initial = 0,
    double minStock = 0,
    int purchase = 1000,
    int sale = 1500,
  }) {
    return ProductInput(
      name: name,
      code: code,
      barcode: barcode,
      unitId: unitId,
      purchasePrice: purchase,
      salePrice: sale,
      minStock: minStock,
      initialStock: initial,
    );
  }

  test('ایجاد کالا با موجودی اولیه، گردش ورود اولیه ثبت می‌کند', () async {
    await products.createProduct(input(name: 'کاغذ A4', code: 'P-1', initial: 5));
    final list = await products.getProductsWithStock();
    expect(list.length, 1);
    expect(list.single.stock, 5.0);
    final movements = await db.select(db.inventoryMovements).get();
    expect(movements.length, 1);
    expect(movements.single.movementType, 'in');
    expect(movements.single.operationType, 'initial');
    expect(movements.single.qtyBefore, 0.0);
    expect(movements.single.qtyAfter, 5.0);
  });

  test('کد کالای تکراری مجاز نیست', () async {
    await products.createProduct(input(name: 'الف', code: 'P-1'));
    await expectLater(
      products.createProduct(input(name: 'ب', code: 'P-1')),
      throwsA(isA<DuplicateFieldException>()),
    );
  });

  test('بارکد تکراری مجاز نیست', () async {
    await products.createProduct(input(name: 'الف', barcode: 'BAR-1'));
    await expectLater(
      products.createProduct(input(name: 'ب', barcode: 'BAR-1')),
      throwsA(isA<DuplicateFieldException>()),
    );
  });

  test('ویرایش کالا، سوابق گردش را تغییر نمی‌دهد', () async {
    await products.createProduct(input(name: 'الف', initial: 4));
    final before = (await products.getProductsWithStock()).single;
    await products.updateProduct(
      before.product.id,
      input(name: 'الف ویرایش‌شده', purchase: 2000, sale: 3000, minStock: 2),
    );
    final after = (await products.getProductsWithStock()).single;
    expect(after.product.salePrice, 3000);
    expect(after.product.purchasePrice, 2000);
    expect(after.product.minStock, 2.0);
    expect(after.stock, 4.0);
  });

  test('محاسبه موجودی از روی گردش‌ها', () async {
    await products.createProduct(input(name: 'قلم', initial: 2));
    final id = (await products.getProductsWithStock()).single.product.id;
    await inventory.registerEntry(
      productId: id,
      quantity: 10,
      operation: EntryOperation.manual,
      date: DateTime.now(),
    );
    await inventory.registerExit(
      productId: id,
      quantity: 4,
      reason: ExitReason.internalUse,
      date: DateTime.now(),
    );
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 8.0);
  });

  test('خروج بیش از موجودی رد می‌شود', () async {
    await products.createProduct(input(name: 'دفتر', initial: 5));
    final id = (await products.getProductsWithStock()).single.product.id;
    await expectLater(
      inventory.registerExit(
        productId: id,
        quantity: 6,
        reason: ExitReason.manualExit,
        date: DateTime.now(),
      ),
      throwsA(isA<InsufficientStockException>()),
    );
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 5.0);
  });

  test('اصلاح موجودی با ثبت دلیل و گردش انجام می‌شود', () async {
    await products.createProduct(input(name: 'سلفون', initial: 20));
    final id = (await products.getProductsWithStock()).single.product.id;
    final changed = await inventory.adjustStock(
      productId: id,
      countedQty: 18,
      reason: 'شمارش فیزیکی انبار',
      date: DateTime.now(),
    );
    expect(changed, isTrue);
    final product = (await products.getProductsWithStock()).single;
    expect(product.stock, 18.0);
    final movements = await db.select(db.inventoryMovements).get();
    final adjustment =
        movements.where((m) => m.movementType == 'adjustment').single;
    expect(adjustment.quantity, -2.0);
    expect(adjustment.note, 'شمارش فیزیکی انبار');
    expect(adjustment.qtyBefore, 20.0);
    expect(adjustment.qtyAfter, 18.0);
  });

  test('اصلاح موجودی بدون دلیل مجاز نیست', () async {
    await products.createProduct(input(name: 'قیچی', initial: 10));
    final id = (await products.getProductsWithStock()).single.product.id;
    await expectLater(
      inventory.adjustStock(
        productId: id,
        countedQty: 9,
        reason: '   ',
        date: DateTime.now(),
      ),
      throwsArgumentError,
    );
  });

  test('کالای دارای گردش حذف نمی‌شود؛ غیرفعال می‌شود و سوابق می‌ماند', () async {
    await products.createProduct(input(name: 'بسته‌بندی', initial: 3));
    final id = (await products.getProductsWithStock()).single.product.id;
    final result = await products.deleteOrDeactivate(id);
    expect(result, ProductRemovalResult.deactivated);
    final product = (await products.getProductsWithStock()).single;
    expect(product.isActive, isFalse);
    final movements = await db.select(db.inventoryMovements).get();
    expect(movements, isNotEmpty);
  });

  test('کالای بدون گردش کاملاً حذف می‌شود', () async {
    await products.createProduct(input(name: 'خالی', initial: 0));
    final id = (await products.getProductsWithStock()).single.product.id;
    final result = await products.deleteOrDeactivate(id);
    expect(result, ProductRemovalResult.deleted);
    final list = await products.getProductsWithStock();
    expect(list, isEmpty);
  });

  test('کالاهای کم‌موجودی از داده واقعی شناسایی می‌شوند', () async {
    await products.createProduct(input(name: 'کم‌موجود', initial: 3, minStock: 5));
    await products.createProduct(input(name: 'کافی', initial: 20, minStock: 5));
    final list = await products.getProductsWithStock();
    final low = list.where((p) => p.isLow).toList();
    expect(low.length, 1);
    expect(low.single.product.name, 'کم‌موجود');
  });
}
