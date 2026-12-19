import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

// ─────────────────────────────────────────────────────────────
// کدهای سرفصل سیستمی (برای اتصال عملیات به حساب‌ها)
// ─────────────────────────────────────────────────────────────
class DefaultAccounts {
  DefaultAccounts._();

  static const String receivable = '1200'; // حساب‌های دریافتنی (تجاری)
  static const String chequesInTransit = '1300'; // چک‌های در جریان وصول
  static const String payable = '2100'; // حساب‌های پرداختنی (تجاری)
  static const String chequesOutstanding = '2200'; // چک‌های پرداختی در جریان
  static const String capital = '3100'; // سرمایه اولیه
  static const String financialAccountCodeBase = '1101'; // کد پایه صندوق/بانک
  static const String inventoryGoods = '1400'; // موجودی کالا
  static const String salesRevenue = '4101'; // درآمد فروش
  static const String cogs = '5150'; // بهای تمام‌شده کالای فروش‌رفته
  static const String scrapExpense = '5151'; // ضایعات و کسری
}

// ─────────────────────────────────────────────────────────────
// مرحله ۱ و ۲: دسته‌بندی‌ها، واحدها، کالاها، گردش انبار
// ─────────────────────────────────────────────────────────────
@DataClassName('Category')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 100).unique()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Unit')
class Units extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 50).unique()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Product')
class Products extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get code => text().nullable().unique()();
  TextColumn get barcode => text().nullable().unique()();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  TextColumn get description => text().nullable()();
  TextColumn get unitId => text().references(Units, #id)();
  IntColumn get purchasePrice => integer().withDefault(const Constant(0))();
  IntColumn get salePrice => integer().withDefault(const Constant(0))();
  IntColumn get wholesalePrice => integer().withDefault(const Constant(0))();
  IntColumn get minSalePrice => integer().withDefault(const Constant(0))();
  RealColumn get minStock => real().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('InventoryMovement')
class InventoryMovements extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get movementType => text().withLength(min: 1, max: 20)();
  RealColumn get quantity => real()();
  TextColumn get operationType => text().withLength(min: 1, max: 30)();
  TextColumn get note => text().nullable()();
  IntColumn get unitPrice => integer().nullable()();
  RealColumn get qtyBefore => real().nullable()();
  RealColumn get qtyAfter => real().nullable()();
  TextColumn get referenceId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// تاریخچه تغییر قیمت کالا (مرحله ۴)
@DataClassName('PriceHistory')
class PriceHistories extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  IntColumn get purchasePrice => integer()();
  IntColumn get salePrice => integer()();
  IntColumn get wholesalePrice => integer()();
  IntColumn get minSalePrice => integer()();
  DateTimeColumn get changedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۳: حسابداری دوطرفه
// ─────────────────────────────────────────────────────────────
@DataClassName('Account')
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get code => text().unique()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get accountType =>
      text().withLength(min: 1, max: 20)(); // asset/liability/equity/income/expense
  TextColumn get parentId => text().nullable().references(Accounts, #id)();
  TextColumn get nature => text().withLength(min: 1, max: 10)(); // debit/credit
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('JournalEntry')
class JournalEntries extends Table {
  TextColumn get id => text()();
  IntColumn get entryNumber => integer().unique()();
  DateTimeColumn get entryDate => dateTime()();
  TextColumn get description => text()();
  TextColumn get status => text().withLength(min: 1, max: 20)(); // draft/finalized
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get operationRef => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('JournalLine')
class JournalLines extends Table {
  TextColumn get id => text()();
  TextColumn get entryId => text().references(JournalEntries, #id)();
  TextColumn get accountId => text().references(Accounts, #id)();
  IntColumn get debit => integer().withDefault(const Constant(0))();
  IntColumn get credit => integer().withDefault(const Constant(0))();
  TextColumn get lineDescription => text().nullable()();
  TextColumn get personId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۳: اشخاص، صندوق/بانک، تراکنش‌های مالی، چک‌ها
// ─────────────────────────────────────────────────────────────
@DataClassName('Person')
class Persons extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get personType => text().withLength(min: 1, max: 20)(); // customer/supplier/both/other
  TextColumn get phone => text().nullable()();
  TextColumn get mobile => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get economicCode => text().nullable()();
  TextColumn get nationalId => text().nullable()();
  TextColumn get description => text().nullable()();
  /// سقف اعتبار فروش نسیه (تومان) — خالی یعنی بدون سقف (مرحله ۴)
  IntColumn get creditLimit => integer().nullable()();
  /// تخفیف پیش‌فرض درصدی این مشتری (مرحله ۴)
  RealColumn get defaultDiscountPercent => real().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FinancialAccount')
class FinancialAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 150)();
  TextColumn get accountType => text().withLength(min: 1, max: 20)(); // cash/bank/card/other
  TextColumn get bankName => text().nullable()();
  TextColumn get accountNumber => text().nullable()();
  IntColumn get openingBalance => integer().withDefault(const Constant(0))();
  DateTimeColumn get openingDate => dateTime()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get glAccountId => text().references(Accounts, #id)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FinancialTransaction')
class FinancialTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get transactionType =>
      text()(); // receipt/payment/transfer/income/expense/debt/claim
  IntColumn get amount => integer()();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get title => text().nullable()();
  TextColumn get categoryCode => text().nullable()();
  TextColumn get personId => text().nullable().references(Persons, #id)();
  TextColumn get financialAccountId =>
      text().nullable().references(FinancialAccounts, #id)();
  TextColumn get targetFinancialAccountId =>
      text().nullable().references(FinancialAccounts, #id)();
  TextColumn get method => text().nullable()();
  TextColumn get trackingNumber => text().nullable()();
  TextColumn get referenceNumber => text().nullable()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get journalEntryId => text().references(JournalEntries, #id)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Check')
class Checks extends Table {
  TextColumn get id => text()();
  TextColumn get checkNumber => text()();
  IntColumn get amount => integer()();
  DateTimeColumn get issueDate => dateTime()();
  DateTimeColumn get dueDate => dateTime()();
  TextColumn get bankName => text()();
  TextColumn get issuerName => text().nullable()();
  TextColumn get receiverName => text().nullable()();
  TextColumn get checkKind => text()(); // received/paid
  TextColumn get status => text()(); // received/paid/pending/cleared/bounced/cancelled
  TextColumn get personId => text().nullable().references(Persons, #id)();
  TextColumn get financialAccountId =>
      text().nullable().references(FinancialAccounts, #id)();
  TextColumn get description => text().nullable()();
  TextColumn get journalEntryId => text().references(JournalEntries, #id)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CheckStatusLog')
class CheckStatusLogs extends Table {
  TextColumn get id => text()();
  TextColumn get checkId => text().references(Checks, #id)();
  TextColumn get fromStatus => text().nullable()();
  TextColumn get toStatus => text()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get changedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۴: فاکتور فروش و ردیف‌های آن
// ─────────────────────────────────────────────────────────────
@DataClassName('SalesInvoice')
class SalesInvoices extends Table {
  TextColumn get id => text()();
  IntColumn get invoiceNumber => integer().unique()();
  TextColumn get customerId => text().nullable().references(Persons, #id)();
  DateTimeColumn get invoiceDate => dateTime()();
  IntColumn get subtotal => integer()();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get taxAmount => integer().withDefault(const Constant(0))();
  IntColumn get total => integer()();
  IntColumn get costAmount => integer().withDefault(const Constant(0))();
  IntColumn get paidAmount => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withLength(min: 1, max: 20)(); // paid/partial/unpaid/cancelled
  TextColumn get paymentMethod => text().nullable()();
  TextColumn get financialAccountId =>
      text().nullable().references(FinancialAccounts, #id)();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SalesInvoiceItem')
class SalesInvoiceItems extends Table {
  TextColumn get id => text()();
  TextColumn get invoiceId => text().references(SalesInvoices, #id)();
  TextColumn get productId => text().references(Products, #id)();
  RealColumn get quantity => real()();
  IntColumn get unitPrice => integer()();
  IntColumn get lineDiscount => integer().withDefault(const Constant(0))();
  IntColumn get lineTax => integer().withDefault(const Constant(0))();
  IntColumn get lineTotal => integer()();
  /// بهای تمام‌شده این ردیف (تعداد × میانگین بهای لحظه فروش) — مرحله ۴
  IntColumn get lineCost => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۴: برگشت از فروش
// ─────────────────────────────────────────────────────────────
@DataClassName('SaleReturn')
class SaleReturns extends Table {
  TextColumn get id => text()();
  IntColumn get returnNumber => integer().unique()();
  TextColumn get saleInvoiceId => text().references(SalesInvoices, #id)();
  TextColumn get personId => text().nullable().references(Persons, #id)();
  DateTimeColumn get returnDate => dateTime()();
  TextColumn get reason => text().nullable()();
  /// وجه نقدی که همان لحظه به مشتری مسترد شد
  IntColumn get refundAmount => integer().withDefault(const Constant(0))();
  TextColumn get financialAccountId =>
      text().nullable().references(FinancialAccounts, #id)();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SaleReturnItem')
class SaleReturnItems extends Table {
  TextColumn get id => text()();
  TextColumn get returnId => text().references(SaleReturns, #id)();
  TextColumn get saleItemId => text().references(SalesInvoiceItems, #id)();
  TextColumn get productId => text().references(Products, #id)();
  RealColumn get quantity => real()();
  BoolColumn get defective => boolean().withDefault(const Constant(false))();
  IntColumn get unitReturnPrice => integer()();
  IntColumn get costAtReturn => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۴: فاکتور خرید و ردیف‌های آن
// ─────────────────────────────────────────────────────────────
@DataClassName('Purchase')
class Purchases extends Table {
  TextColumn get id => text()();
  IntColumn get invoiceNumber => integer().unique()();
  TextColumn get supplierId => text().nullable().references(Persons, #id)();
  /// شماره فاکتور تأمین‌کننده (برای جلوگیری از ثبت دوباره)
  TextColumn get supplierInvoiceNumber => text().nullable()();
  DateTimeColumn get purchaseDate => dateTime()();
  IntColumn get subtotal => integer()();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get taxAmount => integer().withDefault(const Constant(0))();
  IntColumn get shippingCost => integer().withDefault(const Constant(0))();
  IntColumn get total => integer()();
  /// کل بهای سرمایه‌گذاری‌شده در موجودی (خالص خرید + مالیات + حمل − تخفیف)
  IntColumn get costAmount => integer().withDefault(const Constant(0))();
  IntColumn get paidAmount => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withLength(min: 1, max: 20)(); // paid/partial/unpaid/cancelled
  TextColumn get paymentMethod => text().nullable()();
  TextColumn get financialAccountId =>
      text().nullable().references(FinancialAccounts, #id)();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PurchaseItem')
class PurchaseItems extends Table {
  TextColumn get id => text()();
  TextColumn get purchaseId => text().references(Purchases, #id)();
  TextColumn get productId => text().references(Products, #id)();
  RealColumn get quantity => real()();
  IntColumn get unitPrice => integer()();
  IntColumn get lineDiscount => integer().withDefault(const Constant(0))();
  IntColumn get lineTax => integer().withDefault(const Constant(0))();
  IntColumn get lineTotal => integer()();
  /// سهم این ردیف از حمل/مالیات/تخفیف کل — بهای تمام‌شده تخصیص‌یافته
  IntColumn get allocatedCost => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۴: برگشت به تأمین‌کننده
// ─────────────────────────────────────────────────────────────
@DataClassName('PurchaseReturn')
class PurchaseReturns extends Table {
  TextColumn get id => text()();
  IntColumn get returnNumber => integer().unique()();
  TextColumn get purchaseId => text().references(Purchases, #id)();
  TextColumn get personId => text().nullable().references(Persons, #id)();
  DateTimeColumn get returnDate => dateTime()();
  TextColumn get reason => text().nullable()();
  /// وجهی که همان لحظه از تأمین‌کننده دریافت شد
  IntColumn get cashReceived => integer().withDefault(const Constant(0))();
  TextColumn get financialAccountId =>
      text().nullable().references(FinancialAccounts, #id)();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PurchaseReturnItem')
class PurchaseReturnItems extends Table {
  TextColumn get id => text()();
  TextColumn get returnId => text().references(PurchaseReturns, #id)();
  TextColumn get purchaseItemId => text().references(PurchaseItems, #id)();
  TextColumn get productId => text().references(Products, #id)();
  RealColumn get quantity => real()();
  IntColumn get unitReturnPrice => integer()();
  IntColumn get costAtReturn => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۴: سفارش‌ها و پیش‌فاکتورها (بدون اثر انبار/حسابداری)
// ─────────────────────────────────────────────────────────────
@DataClassName('Order')
class Orders extends Table {
  TextColumn get id => text()();
  IntColumn get orderNumber => integer().unique()();
  TextColumn get direction => text()(); // sale/purchase
  TextColumn get kind => text()(); // order/proforma
  TextColumn get personId => text().nullable().references(Persons, #id)();
  DateTimeColumn get orderDate => dateTime()();
  /// new/awaiting/confirmed/preparing/ready/delivered/cancelled
  TextColumn get status => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get convertedInvoiceId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('OrderItem')
class OrderItems extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(Orders, #id)();
  TextColumn get productId => text().references(Products, #id)();
  RealColumn get quantity => real()();
  IntColumn get unitPrice => integer()();
  IntColumn get lineTotal => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// مرحله ۵: کاربران، نقش‌ها و حسابرسی
// ─────────────────────────────────────────────────────────────
@DataClassName('AppUser')
class AppUsers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get role => text()(); // admin/sales/warehouse/accountant/viewer
  /// هش رمز = sha256('salt:pin') — هیچ رمزی به‌صورت خام ذخیره نمی‌شود
  TextColumn get pinSalt => text()();
  TextColumn get pinHash => text()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get lastLoginAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// سوابق حسابرسی — فقط درج؛ از رابط برنامه حذف یا ویرایش نمی‌شود (بند ۷)
@DataClassName('AuditLog')
class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get actorName => text().nullable()();
  TextColumn get action => text()();
  TextColumn get section => text()();
  TextColumn get recordId => text().nullable()();
  TextColumn get beforeValue => text().nullable()();
  TextColumn get afterValue => text().nullable()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ─────────────────────────────────────────────────────────────
// پایگاه داده
// ─────────────────────────────────────────────────────────────
@DriftDatabase(tables: [
  Categories,
  Units,
  Products,
  InventoryMovements,
  PriceHistories,
  Accounts,
  JournalEntries,
  JournalLines,
  Persons,
  FinancialAccounts,
  FinancialTransactions,
  Checks,
  CheckStatusLogs,
  SalesInvoices,
  SalesInvoiceItems,
  SaleReturns,
  SaleReturnItems,
  Purchases,
  PurchaseItems,
  PurchaseReturns,
  PurchaseReturnItems,
  Orders,
  OrderItems,
  AppUsers,
  AuditLogs,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// برای تست‌ها: پایگاه داده درون حافظه یا فایل موقت
  AppDatabase.forTesting(QueryExecutor executor) : super(executor);

  /// مسیر فایل پایگاه داده واقعی (برای پشتیبان‌گیری)
  static Future<String> databaseFilePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}${Platform.pathSeparator}rahmati_hesabyar.sqlite';
  }

  @override
  int get schemaVersion => 5;

  /// رمز پیش‌فرض مدیر اصلی — باید پس از اولین ورود تغییر کند (مستند شده)
  static const String defaultAdminPin = '1234';

  /// واحدهای پیش‌فرض
  static const List<(String, String)> defaultUnits = [
    ('unit_adad', 'عدد'),
    ('unit_baste', 'بسته'),
    ('unit_karton', 'کارتن'),
    ('unit_kilogram', 'کیلوگرم'),
    ('unit_gram', 'گرم'),
    ('unit_liter', 'لیتر'),
    ('unit_meter', 'متر'),
    ('unit_joft', 'جفت'),
  ];

  /// سرفصل‌های حسابداری پیش‌فرض: (کد، نام، نوع، ماهیت، کد والد)
  static const List<(String, String, String, String, String?)> defaultChart = [
    ('1000', 'دارایی‌ها', 'asset', 'debit', null),
    ('1100', 'صندوق و بانک', 'asset', 'debit', '1000'),
    ('1200', 'حساب‌های دریافتنی (تجاری)', 'asset', 'debit', '1000'),
    ('1300', 'چک‌های در جریان وصول', 'asset', 'debit', '1000'),
    ('1400', 'موجودی کالا', 'asset', 'debit', '1000'),
    ('2000', 'بدهی‌ها', 'liability', 'credit', null),
    ('2100', 'حساب‌های پرداختنی (تجاری)', 'liability', 'credit', '2000'),
    ('2200', 'چک‌های پرداختی در جریان', 'liability', 'credit', '2000'),
    ('3000', 'سرمایه', 'equity', 'credit', null),
    ('3100', 'سرمایه اولیه', 'equity', 'credit', '3000'),
    ('4000', 'درآمدها', 'income', 'credit', null),
    ('4101', 'درآمد فروش', 'income', 'credit', '4000'),
    ('4102', 'درآمد خدمات', 'income', 'credit', '4000'),
    ('4103', 'درآمد متفرقه', 'income', 'credit', '4000'),
    ('4199', 'سایر درآمدها', 'income', 'credit', '4000'),
    ('5000', 'هزینه‌ها', 'expense', 'debit', null),
    ('5101', 'اجاره', 'expense', 'debit', '5000'),
    ('5102', 'حقوق و دستمزد', 'expense', 'debit', '5000'),
    ('5103', 'آب و برق و گاز', 'expense', 'debit', '5000'),
    ('5104', 'اینترنت و تلفن', 'expense', 'debit', '5000'),
    ('5105', 'حمل‌ونقل', 'expense', 'debit', '5000'),
    ('5106', 'تبلیغات', 'expense', 'debit', '5000'),
    ('5107', 'تعمیرات', 'expense', 'debit', '5000'),
    ('5108', 'خرید ملزومات', 'expense', 'debit', '5000'),
    ('5109', 'هزینه اداری', 'expense', 'debit', '5000'),
    ('5150', 'بهای تمام‌شده کالای فروش‌رفته', 'expense', 'debit', '5000'),
    ('5151', 'ضایعات و کسری', 'expense', 'debit', '5000'),
    ('5199', 'سایر هزینه‌ها', 'expense', 'debit', '5000'),
  ];

  /// ایندکس‌های عملکردی (بند ۸ — پرپرس‌وجوترین ستون‌ها)
  static const List<String> indexStatements = [
    'CREATE INDEX IF NOT EXISTS idx_movements_product ON inventory_movements (product_id, created_at)',
    'CREATE INDEX IF NOT EXISTS idx_movements_ref ON inventory_movements (reference_id)',
    'CREATE INDEX IF NOT EXISTS idx_lines_account ON journal_lines (account_id)',
    'CREATE INDEX IF NOT EXISTS idx_lines_person ON journal_lines (person_id)',
    'CREATE INDEX IF NOT EXISTS idx_lines_entry ON journal_lines (entry_id)',
    'CREATE INDEX IF NOT EXISTS idx_entries_date ON journal_entries (entry_date)',
    'CREATE INDEX IF NOT EXISTS idx_sales_date ON sales_invoices (invoice_date)',
    'CREATE INDEX IF NOT EXISTS idx_sales_customer ON sales_invoices (customer_id)',
    'CREATE INDEX IF NOT EXISTS idx_sales_status ON sales_invoices (status)',
    'CREATE INDEX IF NOT EXISTS idx_purchases_date ON purchases (purchase_date)',
    'CREATE INDEX IF NOT EXISTS idx_purchases_supplier ON purchases (supplier_id)',
    'CREATE INDEX IF NOT EXISTS idx_ft_date ON financial_transactions (transaction_date)',
    'CREATE INDEX IF NOT EXISTS idx_orders_status ON orders (status)',
    'CREATE INDEX IF NOT EXISTS idx_return_items_sale ON sale_return_items (sale_item_id)',
    'CREATE INDEX IF NOT EXISTS idx_preturn_items_purchase ON purchase_return_items (purchase_item_id)',
    'CREATE INDEX IF NOT EXISTS idx_audit_created ON audit_logs (created_at)',
  ];

  /// تریگرهای حسابرسی (بند ۷): هر عملیات مهم به‌طور خودکار در audit_logs ثبت می‌شود
  /// و جدول حسابرسی از سطح پایگاه داده در برابر ویرایش/حذف قفل است.
  static const List<String> auditTriggerStatements = [
    // ── قفل حسابرسی: فقط درج ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_no_update "
        "BEFORE UPDATE ON audit_logs "
        "BEGIN SELECT RAISE(ABORT, 'audit_logs is append-only'); END",
    "CREATE TRIGGER IF NOT EXISTS trg_audit_no_delete "
        "BEFORE DELETE ON audit_logs "
        "BEGIN SELECT RAISE(ABORT, 'audit_logs is append-only'); END",
    // ── کالا ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_product_insert "
        "AFTER INSERT ON products "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'ثبت کالا', 'product', NEW.id, NULL, NEW.name, NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    "CREATE TRIGGER IF NOT EXISTS trg_audit_product_update "
        "AFTER UPDATE ON products "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'ویرایش کالا', 'product', NEW.id, OLD.name, NEW.name, NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    "CREATE TRIGGER IF NOT EXISTS trg_audit_product_delete "
        "AFTER DELETE ON products "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'حذف کالا', 'product', OLD.id, OLD.name, NULL, NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── انبار ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_movement_insert "
        "AFTER INSERT ON inventory_movements "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'گردش انبار', 'inventory', NEW.product_id, NULL, CAST(NEW.quantity AS TEXT) || ' — ' || NEW.operation_type, NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── فروش ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_sale_insert "
        "AFTER INSERT ON sales_invoices "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'ثبت فروش', 'sale', NEW.id, NULL, CAST(NEW.total AS TEXT), NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    "CREATE TRIGGER IF NOT EXISTS trg_audit_sale_update "
        "AFTER UPDATE ON sales_invoices "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'تغییر وضعیت فاکتور فروش', 'sale', NEW.id, OLD.status, NEW.status, NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── خرید ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_purchase_insert "
        "AFTER INSERT ON purchases "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'ثبت خرید', 'purchase', NEW.id, NULL, CAST(NEW.total AS TEXT), NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    "CREATE TRIGGER IF NOT EXISTS trg_audit_purchase_update "
        "AFTER UPDATE ON purchases "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'تغییر وضعیت فاکتور خرید', 'purchase', NEW.id, OLD.status, NEW.status, NULL, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── برگشت‌ها ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_sale_return "
        "AFTER INSERT ON sale_returns "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'برگشت از فروش', 'sale_return', NEW.sale_invoice_id, NULL, CAST(NEW.return_number AS TEXT), NEW.reason, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    "CREATE TRIGGER IF NOT EXISTS trg_audit_purchase_return "
        "AFTER INSERT ON purchase_returns "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'برگشت به تأمین‌کننده', 'purchase_return', NEW.purchase_id, NULL, CAST(NEW.return_number AS TEXT), NEW.reason, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── حسابداری ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_entry_insert "
        "AFTER INSERT ON journal_entries "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'ثبت سند حسابداری', 'accounting', NEW.id, NULL, CAST(NEW.entry_number AS TEXT), NEW.description, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── مالی ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_finance_tx "
        "AFTER INSERT ON financial_transactions "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'عملیات مالی', 'finance', NEW.id, NULL, NEW.transaction_type || ' — ' || CAST(NEW.amount AS TEXT), NEW.title, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── چک ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_check_insert "
        "AFTER INSERT ON checks "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'ثبت چک', 'check', NEW.id, NULL, NEW.check_kind || ' — ' || CAST(NEW.amount AS TEXT), NEW.bank_name, CAST(strftime('%s','now') AS INTEGER)); "
        "END",
    // ── پشتیبان ──
    "CREATE TRIGGER IF NOT EXISTS trg_audit_restore_marker "
        "AFTER INSERT ON categories "
        "WHEN NEW.id = 'restore-marker' "
        "BEGIN "
        "INSERT INTO audit_logs (id, actor_name, action, section, record_id, before_value, after_value, description, created_at) "
        "VALUES (lower(hex(randomblob(16))), 'کاربر محلی', 'بازیابی اطلاعات', 'backup', NULL, NULL, NULL, 'بازیابی نسخه پشتیبان انجام شد', CAST(strftime('%s','now') AS INTEGER)); "
        "END",
  ];

  /// هش رمز — هیچ رمز خامی در پایگاه داده ذخیره نمی‌شود
  static String hashPin(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
          await _seedUnits();
          await _seedChart();
          await _ensureChartAccounts();
          await _ensureAdminUser();
        },
        onUpgrade: (m, from, to) async {
          // جدول‌های جدید مراحل ۳ و ۴ و ۵ بدون آسیب به داده‌های قبلی ساخته می‌شوند.
          await m.createAll();
          await _createIndexes();
          await _seedUnits();
          await _ensureChartAccounts();
          // ستون‌های جدید مرحله ۴ — اگر از قبل موجود باشند، بی‌صدا رد می‌شود.
          await _safeAddColumn(() => m.addColumn(persons, persons.creditLimit));
          await _safeAddColumn(
              () => m.addColumn(persons, persons.defaultDiscountPercent));
          await _safeAddColumn(
              () => m.addColumn(products, products.wholesalePrice));
          await _safeAddColumn(
              () => m.addColumn(products, products.minSalePrice));
          await _safeAddColumn(
              () => m.addColumn(salesInvoices, salesInvoices.taxAmount));
          await _safeAddColumn(() =>
              m.addColumn(salesInvoiceItems, salesInvoiceItems.lineDiscount));
          await _safeAddColumn(
              () => m.addColumn(salesInvoiceItems, salesInvoiceItems.lineTax));
          await _safeAddColumn(
              () => m.addColumn(salesInvoiceItems, salesInvoiceItems.lineCost));
          await _ensureAdminUser();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          // ایندکس‌ها و تریگرهای حسابرسی همیشه و به‌صورت idempotent تضمین می‌شوند.
          await _createIndexes();
          await _createAuditTriggers();
        },
      );

  Future<void> _createIndexes() async {
    for (final statement in indexStatements) {
      await customStatement(statement);
    }
  }

  Future<void> _createAuditTriggers() async {
    for (final statement in auditTriggerStatements) {
      await customStatement(statement);
    }
  }

  Future<void> _safeAddColumn(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // ستون از قبل وجود دارد؛ تغییری لازم نیست.
    }
  }

  /// مدیر اصلی پیش‌فرض — فقط اگر هیچ کاربری وجود نداشته باشد ساخته می‌شود.
  Future<void> _ensureAdminUser() async {
    final existing = await select(appUsers).get();
    if (existing.isNotEmpty) return;
    const uuid = Uuid();
    final salt = uuid.v4();
    await into(appUsers).insert(AppUsersCompanion(
      id: Value(uuid.v4()),
      name: const Value('مدیر اصلی'),
      role: const Value('admin'),
      pinSalt: Value(salt),
      pinHash: Value(hashPin(defaultAdminPin, salt)),
      isActive: const Value(true),
      createdAt: Value(DateTime.now()),
    ));
  }

  Future<void> _seedUnits() async {
    final existing = await select(units).get();
    if (existing.isNotEmpty) return;
    await batch((b) {
      b.insertAll(
        units,
        [
          for (final unit in defaultUnits)
            UnitsCompanion(id: Value(unit.$1), name: Value(unit.$2)),
        ],
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  Future<void> _seedChart() async {
    final existing = await select(accounts).get();
    if (existing.isNotEmpty) return;
    const uuid = Uuid();
    final idsByCode = <String, String>{};
    final rows = <AccountsCompanion>[];
    for (final item in defaultChart) {
      final id = uuid.v4();
      idsByCode[item.$1] = id;
      final parentCode = item.$5;
      rows.add(AccountsCompanion(
        id: Value(id),
        code: Value(item.$1),
        name: Value(item.$2),
        accountType: Value(item.$3),
        nature: Value(item.$4),
        isSystem: const Value(true),
        parentId: parentCode == null
            ? const Value.absent()
            : Value(idsByCode[parentCode]),
        createdAt: Value(DateTime.now()),
      ));
    }
    await batch((b) => b.insertAll(accounts, rows));
  }

  /// سرفصل‌های گم‌شده را برای پایگاه‌های قدیمی تکمیل می‌کند
  /// (سرفصل‌های مرحله ۴: بهای تمام‌شده و ضایعات).
  Future<void> _ensureChartAccounts() async {
    const uuid = Uuid();
    final existing = await select(accounts).get();
    final idsByCode = <String, String>{
      for (final account in existing) account.code: account.id,
    };
    for (final item in defaultChart) {
      if (idsByCode.containsKey(item.$1)) continue;
      final id = uuid.v4();
      idsByCode[item.$1] = id;
      final parentCode = item.$5;
      final parentId = parentCode == null ? null : idsByCode[parentCode];
      await into(accounts).insert(AccountsCompanion(
        id: Value(id),
        code: Value(item.$1),
        name: Value(item.$2),
        accountType: Value(item.$3),
        nature: Value(item.$4),
        isSystem: const Value(true),
        parentId:
            parentId == null ? const Value.absent() : Value(parentId),
        createdAt: Value(DateTime.now()),
      ));
    }
  }

  static LazyDatabase _openConnection() {
    return LazyDatabase(() async {
      return NativeDatabase(File(await databaseFilePath()));
    });
  }
}
