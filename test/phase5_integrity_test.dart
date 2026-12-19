import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rahmati_hesabyar/data/database/app_database.dart';
import 'package:rahmati_hesabyar/data/models.dart';
import 'package:rahmati_hesabyar/data/repositories/accounting_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/audit_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/inventory_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/product_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/reconciliation_repository.dart';
import 'package:rahmati_hesabyar/shared/auth/access_control.dart';
import 'package:rahmati_hesabyar/shared/services/backup_service.dart';

/// تست‌های مرحله ۵ — حسابرسی خودکار، قفل سوابق، مغایرت‌گیری و دسترسی
void main() {
  late AppDatabase db;
  late InventoryRepository inventory;
  late ProductRepository products;
  late AccountingRepository accounting;
  late AuditRepository audit;
  late ReconciliationRepository reconciliation;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    inventory = InventoryRepository(db);
    products = ProductRepository(db, inventory);
    accounting = AccountingRepository(db);
    audit = AuditRepository(db);
    reconciliation = ReconciliationRepository(db, accounting, inventory);
  });

  tearDown(() => db.close());

  test('ثبت کالا به‌طور خودکار در حسابرسی ثبت می‌شود', () async {
    await products.createProduct(ProductInput(
      name: 'کالای حسابرسی',
      unitId: 'unit_adad',
      purchasePrice: 1000,
      salePrice: 1500,
    ));

    expect(await audit.countForSection('product'), greaterThanOrEqualTo(1));
    final logs = await audit.watchRecent(limit: 5).first;
    expect(logs.first.action, 'ثبت کالا');
    expect(logs.first.section, 'product');
  });

  test('جدول حسابرسی فقط درج است؛ حذف و ویرایش در سطح پایگاه داده قفل است',
      () async {
    await products.createProduct(ProductInput(
      name: 'کالای قفل',
      unitId: 'unit_adad',
      purchasePrice: 1000,
      salePrice: 1500,
    ));

    await expectLater(
      db.customStatement('DELETE FROM audit_logs'),
      throwsA(anything),
    );
    await expectLater(
      db.customStatement("UPDATE audit_logs SET action = 'دستکاری'"),
      throwsA(anything),
    );
    // سابقه دست‌نخورده مانده است
    expect(await audit.countForSection('product'), greaterThanOrEqualTo(1));
  });

  test('پایگاه داده سالم و خالی هیچ مغایرتی ندارد', () async {
    final issues = await reconciliation.runAllChecks();
    expect(issues, isEmpty);
  });

  test('سند نامتوازن شناسایی و گزارش می‌شود', () async {
    final capital = await accounting.accountByCode('3100');
    final now = DateTime.now();
    await db.into(db.journalEntries).insert(JournalEntriesCompanion(
          id: const Value('entry-bad'),
          entryNumber: const Value(999),
          entryDate: Value(now),
          description: const Value('سند آزمایشی نامتوازن'),
          status: const Value('finalized'),
          createdAt: Value(now),
          updatedAt: Value(now),
        ));
    await db.into(db.journalLines).insert(JournalLinesCompanion(
          id: const Value('line-1'),
          entryId: const Value('entry-bad'),
          accountId: Value(capital.id),
          debit: const Value(100),
        ));
    await db.into(db.journalLines).insert(JournalLinesCompanion(
          id: const Value('line-2'),
          entryId: const Value('entry-bad'),
          accountId: Value(capital.id),
          credit: const Value(50),
        ));

    final issues = await reconciliation.runAllChecks();
    final unbalanced = issues
        .where((issue) => issue.severity == ReconciliationSeverity.error)
        .toList();
    expect(unbalanced, isNotEmpty);
    expect(unbalanced.map((e) => e.title), contains('سند نامتوازن'));
  });

  test('موجودی منفی شناسایی می‌شود', () async {
    await products.createProduct(ProductInput(
      name: 'کالای منفی',
      unitId: 'unit_adad',
      purchasePrice: 1000,
      salePrice: 1500,
    ));
    final list = await products.getProductsWithStock();
    final product = list.firstWhere((p) => p.product.name == 'کالای منفی').product;

    // گردش مستقیم با موجودی منفی (شبیه‌سازی نقص تاریخی)
    await db.into(db.inventoryMovements).insert(InventoryMovementsCompanion(
          id: Value(DateTime.now().microsecondsSinceEpoch.toString()),
          productId: Value(product.id),
          movementType: const Value('out'),
          quantity: const Value(-5.0),
          operationType: const Value('manualExit'),
          qtyAfter: const Value(-2.0),
          createdAt: Value(DateTime.now()),
        ));

    final issues = await reconciliation.runAllChecks();
    expect(issues.map((issue) => issue.title), contains('موجودی منفی ثبت‌شده'));
  });

  test('فاکتور فروش بدون سند حسابداری شناسایی می‌شود', () async {
    final now = DateTime.now();
    await db.into(db.salesInvoices).insert(SalesInvoicesCompanion(
          id: const Value('invoice-orphan'),
          invoiceNumber: const Value(1),
          invoiceDate: Value(now),
          subtotal: const Value(1000),
          total: const Value(1000),
          paidAmount: const Value(0),
          status: const Value('paid'),
          createdAt: Value(now),
          updatedAt: Value(now),
        ));

    final issues = await reconciliation.runAllChecks();
    expect(
      issues.map((issue) => issue.title),
      contains('فاکتور فروش بدون سند حسابداری'),
    );
  });

  test('بازیابی اطلاعات بدون مجوز نقش، در لایه منطق رد می‌شود', () async {
    addTearDown(() => AccessControl.currentRole = AppRole.admin);
    AccessControl.currentRole = AppRole.viewer;

    final service = BackupService(
      databasePath: () async => 'unused.sqlite',
      backupsDirectory: () async => Directory.systemTemp,
    );

    await expectLater(
      service.restoreFrom(
        File('unused.sqlite'),
        closeDatabase: () async {},
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
  });
}
