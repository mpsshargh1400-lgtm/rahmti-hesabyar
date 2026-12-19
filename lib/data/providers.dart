import 'package:drift/drift.dart' hide isNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/persian_utils.dart';
import '../shared/services/auth_service.dart';
import '../shared/services/backup_service.dart';
import 'database/app_database.dart';
import 'finance_models.dart';
import 'models.dart';
import 'repositories/accounting_repository.dart';
import 'repositories/audit_repository.dart';
import 'repositories/business_reports_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/checks_repository.dart';
import 'repositories/financial_account_repository.dart';
import 'repositories/inventory_repository.dart';
import 'repositories/orders_repository.dart';
import 'repositories/person_repository.dart';
import 'repositories/product_repository.dart';
import 'repositories/purchases_repository.dart';
import 'repositories/reconciliation_repository.dart';
import 'repositories/sales_repository.dart';
import 'repositories/transactions_repository.dart';

// ─────────────────────────────────────────────────────────────
// نمونه‌های پایگاه داده و مخزن‌ها (Repository) — نقطهٔ ورود یکتا
// ─────────────────────────────────────────────────────────────
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  return InventoryRepository(ref.watch(appDatabaseProvider));
});

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return ProductRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(inventoryRepositoryProvider),
  );
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.watch(appDatabaseProvider));
});

final accountingRepositoryProvider = Provider<AccountingRepository>((ref) {
  return AccountingRepository(ref.watch(appDatabaseProvider));
});

final personRepositoryProvider = Provider<PersonRepository>((ref) {
  return PersonRepository(ref.watch(appDatabaseProvider));
});

final financialAccountRepositoryProvider =
    Provider<FinancialAccountRepository>((ref) {
  return FinancialAccountRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(accountingRepositoryProvider),
  );
});

final transactionsRepositoryProvider = Provider<TransactionsRepository>((ref) {
  return TransactionsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(accountingRepositoryProvider),
  );
});

final checksRepositoryProvider = Provider<ChecksRepository>((ref) {
  return ChecksRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(accountingRepositoryProvider),
  );
});

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  return SalesRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(accountingRepositoryProvider),
    ref.watch(inventoryRepositoryProvider),
    ref.watch(transactionsRepositoryProvider),
  );
});

final purchasesRepositoryProvider = Provider<PurchasesRepository>((ref) {
  return PurchasesRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(accountingRepositoryProvider),
    ref.watch(inventoryRepositoryProvider),
    ref.watch(transactionsRepositoryProvider),
  );
});

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  return OrdersRepository(ref.watch(appDatabaseProvider));
});

final businessReportsProvider = Provider<BusinessReportsRepository>((ref) {
  return BusinessReportsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(inventoryRepositoryProvider),
  );
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService.standard();
});

// ─────────────────────────────────────────────────────────────
// مرحله ۵: نشست، کاربران، حسابرسی و کنترل مغایرت‌ها
// ─────────────────────────────────────────────────────────────
final sessionProvider = StateProvider<AppUser?>((ref) => null);

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(ref.watch(appDatabaseProvider));
});

final auditRepositoryProvider = Provider<AuditRepository>((ref) {
  return AuditRepository(ref.watch(appDatabaseProvider));
});

final usersProvider = StreamProvider<List<AppUser>>((ref) {
  return ref.watch(authServiceProvider).watchUsers();
});

final recentAuditProvider = StreamProvider<List<AuditLog>>((ref) {
  return ref.watch(auditRepositoryProvider).watchRecent(limit: 50);
});

final reconciliationRepositoryProvider = Provider<ReconciliationRepository>((ref) {
  return ReconciliationRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(accountingRepositoryProvider),
    ref.watch(inventoryRepositoryProvider),
  );
});

// ─────────────────────────────────────────────────────────────
// جریان‌های داده انبار (مرحله ۲)
// ─────────────────────────────────────────────────────────────
final categoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(categoryRepositoryProvider).watchCategories();
});

final unitsProvider = StreamProvider<List<Unit>>((ref) {
  return ref.watch(inventoryRepositoryProvider).watchUnits();
});

final productsWithStockProvider =
    StreamProvider<List<ProductWithStock>>((ref) {
  return ref.watch(productRepositoryProvider).watchProductsWithStock();
});

final lowStockProductsProvider = Provider<List<ProductWithStock>>((ref) {
  final products =
      ref.watch(productsWithStockProvider).valueOrNull ?? const <ProductWithStock>[];
  return products.where((p) => p.isLow).toList();
});

final inventoryStatsProvider = Provider<InventoryStats>((ref) {
  final products =
      ref.watch(productsWithStockProvider).valueOrNull ?? const <ProductWithStock>[];
  final active = products.where((p) => p.isActive).toList();
  final low = ref.watch(lowStockProductsProvider);
  final value =
      products.fold<double>(0, (sum, p) => sum + p.stock * p.product.purchasePrice);
  return InventoryStats(
    activeProductCount: active.length,
    lowStockCount: low.length,
    totalValue: value.round(),
  );
});

final recentMovementsProvider = StreamProvider<List<MovementView>>((ref) {
  return ref.watch(inventoryRepositoryProvider).watchRecentMovements(limit: 5);
});

final productWithStockFamily =
    StreamProvider.family<ProductWithStock?, String>((ref, id) {
  return ref.watch(productRepositoryProvider).watchProduct(id);
});

final productMovementsFamily =
    StreamProvider.family<List<MovementView>, String>((ref, id) {
  return ref.watch(inventoryRepositoryProvider).watchProductMovements(id);
});

/// موجودی رزروشده و قابل فروش هر کالا (سفارش‌های فعال)
final reservedStockFamily = FutureProvider.family<double, String>((ref, id) {
  return ref.watch(inventoryRepositoryProvider).reservedStock(id);
});

final sellableStockFamily = FutureProvider.family<double, String>((ref, id) {
  return ref.watch(inventoryRepositoryProvider).sellableStock(id);
});

// ─────────────────────────────────────────────────────────────
// جریان‌های داده مالی و حسابداری (مرحله ۳)
// ─────────────────────────────────────────────────────────────
final accountsProvider = StreamProvider<List<Account>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.accounts)
        ..where((a) => a.isActive.equals(true))
        ..orderBy([(a) => OrderingTerm.asc(a.code)]))
      .watch();
});

final personsProvider = StreamProvider<List<Person>>((ref) {
  return ref.watch(personRepositoryProvider).watchPersons();
});

final activePersonsProvider = Provider<List<Person>>((ref) {
  final all = ref.watch(personsProvider).valueOrNull ?? const <Person>[];
  return all.where((p) => p.isActive).toList();
});

final financialAccountsProvider = StreamProvider<List<FinancialAccount>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.financialAccounts)
        ..orderBy([(f) => OrderingTerm.desc(f.createdAt)]))
      .watch();
});

final financialAccountsWithBalancesProvider =
    StreamProvider<List<FinancialAccountWithBalance>>((ref) {
  return ref.watch(financialAccountRepositoryProvider).watchWithBalances();
});

final activeFinancialAccountsProvider =
    Provider<List<FinancialAccountWithBalance>>((ref) {
  final all = ref.watch(financialAccountsWithBalancesProvider).valueOrNull ??
      const <FinancialAccountWithBalance>[];
  return all.where((f) => f.account.isActive).toList();
});

final personBalancesProvider = StreamProvider<List<PersonBalance>>((ref) {
  return ref.watch(personRepositoryProvider).watchBalances();
});

// ── جمع‌های داشبورد (واقعی از اسناد) ──
final cashTotalProvider = Provider<int>((ref) {
  final accounts = ref.watch(activeFinancialAccountsProvider);
  return accounts.fold<int>(0, (sum, f) => sum + f.balance);
});

final receivablesTotalProvider = Provider<int>((ref) {
  final balances =
      ref.watch(personBalancesProvider).valueOrNull ?? const <PersonBalance>[];
  return balances
      .fold<int>(0, (sum, b) => b.balance > 0 ? sum + b.balance : sum);
});

final payablesTotalProvider = Provider<int>((ref) {
  final balances =
      ref.watch(personBalancesProvider).valueOrNull ?? const <PersonBalance>[];
  return balances
      .fold<int>(0, (sum, b) => b.balance < 0 ? sum - b.balance : sum);
});

/// سود امروز (درآمد امروز منهای هزینه امروز) از اسناد
final todayProfitProvider = StreamProvider<int>((ref) {
  return ref.watch(accountingRepositoryProvider).watchTodayProfit();
});

final dueChecksProvider = StreamProvider<List<Check>>((ref) {
  return ref.watch(checksRepositoryProvider).watchDueChecks(withinDays: 7);
});

final trialBalanceProvider = StreamProvider<List<TrialBalanceRow>>((ref) {
  return ref.watch(accountingRepositoryProvider).watchTrialBalance();
});

final typeMethodTotalsProvider =
    StreamProvider<List<(String, String, int)>>((ref) {
  return ref.watch(transactionsRepositoryProvider).watchTypeMethodTotals();
});

final incomeAccountsProvider = StreamProvider<List<Account>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.accounts)
        ..where((a) => a.accountType.equals('income') & a.isActive.equals(true))
        ..orderBy([(a) => OrderingTerm.asc(a.code)]))
      .watch();
});

final expenseAccountsProvider = StreamProvider<List<Account>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.accounts)
        ..where((a) => a.accountType.equals('expense') & a.isActive.equals(true))
        ..orderBy([(a) => OrderingTerm.asc(a.code)]))
      .watch();
});

final personLedgerFamily =
    StreamProvider.family<List<PersonLedgerRow>, String>((ref, id) {
  return ref.watch(personRepositoryProvider).watchLedger(id);
});

final personTransactionsFamily =
    StreamProvider.family<List<FinancialTransaction>, String>((ref, id) {
  return ref.watch(transactionsRepositoryProvider).watchPersonTransactions(id);
});

/// اجازه مانده منفی صندوق/بانک (تنظیم آگاهانه کاربر)
final negativeBalanceAllowedProvider =
    AsyncNotifierProvider<NegativeBalanceNotifier, bool>(NegativeBalanceNotifier.new);

class NegativeBalanceNotifier extends AsyncNotifier<bool> {
  static const _key = 'allow_negative_balance';

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  Future<void> setAllowed(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
    state = AsyncData(value);
    // حسابرسی تغییر تنظیمات (بند ۷)
    await AuditRepository(ref.read(appDatabaseProvider)).log(
      action: 'setting',
      section: 'system',
      actorName: SessionService.current?.name,
      afterValue: value ? 'اجازه مانده منفی: فعال' : 'اجازه مانده منفی: غیرفعال',
      description: 'تغییر تنظیم مانده منفی صندوق/بانک',
    );
  }
}

// ─────────────────────────────────────────────────────────────
// جریان‌های داده فروش (مرحله ۴)
// ─────────────────────────────────────────────────────────────
final invoicesProvider = StreamProvider<List<SaleInvoiceView>>((ref) {
  return ref.watch(salesRepositoryProvider).watchInvoices();
});

final recentInvoicesProvider = StreamProvider<List<SaleInvoiceView>>((ref) {
  return ref
      .watch(salesRepositoryProvider)
      .watchInvoices()
      .map((list) => list.take(6).toList());
});

final invoiceHeaderFamily =
    StreamProvider.family<SaleInvoiceView?, String>((ref, id) {
  return ref.watch(salesRepositoryProvider).watchInvoice(id);
});

final invoiceItemsFamily =
    StreamProvider.family<List<SaleItemView>, String>((ref, id) {
  return ref.watch(salesRepositoryProvider).watchItems(id);
});

final invoiceReturnsFamily =
    StreamProvider.family<List<SaleReturnView>, String>((ref, id) {
  return ref.watch(salesRepositoryProvider).watchInvoiceReturns(id);
});

final todaySalesStatsProvider = StreamProvider<SalesTodayStats>((ref) {
  return ref.watch(salesRepositoryProvider).watchTodayStats();
});

final monthSalesStatsProvider = StreamProvider<SalesTodayStats>((ref) {
  return ref.watch(salesRepositoryProvider).watchCurrentMonthStats();
});

final salesSeriesProvider = StreamProvider<SalesSeries>((ref) {
  return ref.watch(salesRepositoryProvider).watchSeries();
});

final recentMoneyFlowsProvider =
    StreamProvider<List<FinancialTransaction>>((ref) {
  return ref
      .watch(transactionsRepositoryProvider)
      .watchTypeTransactions(const ['receipt', 'payment'], limit: 8);
});

// ─────────────────────────────────────────────────────────────
// جریان‌های داده خرید (مرحله ۴)
// ─────────────────────────────────────────────────────────────
final purchasesProvider = StreamProvider<List<PurchaseView>>((ref) {
  return ref.watch(purchasesRepositoryProvider).watchPurchases();
});

final purchaseHeaderFamily =
    StreamProvider.family<PurchaseView?, String>((ref, id) {
  return ref.watch(purchasesRepositoryProvider).watchPurchase(id);
});

final purchaseItemsFamily =
    StreamProvider.family<List<PurchaseItemView>, String>((ref, id) {
  return ref.watch(purchasesRepositoryProvider).watchItems(id);
});

final monthPurchasesProvider = StreamProvider<SalesTodayStats>((ref) {
  return ref.watch(purchasesRepositoryProvider).watchCurrentMonthStats();
});

final purchasesSeriesProvider = StreamProvider<List<PurchasePoint>>((ref) {
  return ref.watch(purchasesRepositoryProvider).watchMonthlySeries();
});

// ─────────────────────────────────────────────────────────────
// جریان‌های سفارش‌ها و داشبورد مدیریتی (مرحله ۴)
// ─────────────────────────────────────────────────────────────
final ordersProvider = StreamProvider<List<OrderDetailView>>((ref) {
  return ref.watch(ordersRepositoryProvider).watchOrders();
});

final orderDetailFamily =
    StreamProvider.family<OrderDetailView?, String>((ref, id) {
  return ref.watch(ordersRepositoryProvider).watchOrder(id);
});

final openOrdersCountProvider = StreamProvider<int>((ref) {
  return ref.watch(ordersRepositoryProvider).watchOpenCount();
});

final unsettledSalesCountProvider = StreamProvider<int>((ref) {
  return ref.watch(salesRepositoryProvider).watchUnsettledSalesCount();
});

final unsettledPurchasesCountProvider = StreamProvider<int>((ref) {
  return ref.watch(purchasesRepositoryProvider).watchUnsettledPurchasesCount();
});

/// تعداد کل فاکتورهای تسویه‌نشده (فروش + خرید)
final unsettledCombinedProvider = Provider<int>((ref) {
  final sales = ref.watch(unsettledSalesCountProvider).valueOrNull ?? 0;
  final purchases = ref.watch(unsettledPurchasesCountProvider).valueOrNull ?? 0;
  return sales + purchases;
});

/// پرفروش‌ترین کالاهای ماه جاری (برای داشبورد)
final topProductsMonthProvider = FutureProvider<List<ProductSalesRow>>((ref) async {
  final now = DateTime.now();
  final from = DateTime(now.year, now.month, 1);
  final to = DateTime(now.year, now.month + 1, 1);
  return ref.watch(businessReportsProvider).productSales(from, to, limit: 5);
});

/// مدل نمایشی «آخرین فعالیت‌ها» — ترکیب فروش، انبار و جریان نقدی
class ActivityView {
  const ActivityView({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.createdAt,
    this.amount,
    this.isIncome = true,
    this.quantityNote,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final DateTime createdAt;
  final int? amount;
  final bool isIncome;
  final String? quantityNote;
}

final recentActivitiesProvider = Provider<List<ActivityView>>((ref) {
  final invoices =
      ref.watch(recentInvoicesProvider).valueOrNull ?? const <SaleInvoiceView>[];
  final movements =
      ref.watch(recentMovementsProvider).valueOrNull ?? const <MovementView>[];
  final money =
      ref.watch(recentMoneyFlowsProvider).valueOrNull ?? const <FinancialTransaction>[];

  final items = <ActivityView>[
    for (final invoice in invoices.take(4))
      ActivityView(
        title: 'فروش کالا',
        subtitle:
            'فاکتور ${toFa(invoice.invoice.invoiceNumber.toString())} — ${invoice.customerName}',
        icon: Icons.point_of_sale_rounded,
        createdAt: invoice.invoice.createdAt,
        amount: invoice.invoice.total,
        isIncome: true,
      ),
    for (final movement in movements.take(3))
      ActivityView(
        title: movement.type == MovementType.entry ||
                movement.type == MovementType.returned
            ? 'ورود کالا'
            : 'خروج کالا',
        subtitle:
            '${movement.productName}${movement.operationLabel == null ? '' : ' — ${movement.operationLabel}'}',
        icon: movement.type.icon,
        createdAt: movement.movement.createdAt,
        quantityNote:
            '${formatQty(movement.movement.quantity.abs())} ${movement.unitName}',
      ),
    for (final transaction in money.take(3))
      ActivityView(
        title:
            transaction.transactionType == 'receipt' ? 'دریافت وجه' : 'پرداخت وجه',
        subtitle: transaction.title ?? 'صندوق/بانک',
        icon: transaction.transactionType == 'receipt'
            ? Icons.call_received_rounded
            : Icons.call_made_rounded,
        createdAt: transaction.createdAt,
        amount: transaction.amount,
        isIncome: transaction.transactionType == 'receipt',
      ),
  ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return items.take(6).toList();
});

// ─────────────────────────────────────────────────────────────
// سازگاری با نام‌های نسخهٔ اولیه مرحله ۳
// ─────────────────────────────────────────────────────────────
typedef FinancialAccountView = FinancialAccountWithBalance;
typedef TransactionKind = FinanceTransactionType;
typedef PersonKind = PersonType;
typedef EntryLineSpec = LineSpec;

class PersonLedgerView {
  const PersonLedgerView({required this.person, required this.net});

  final Person person;
  final int net;
}

final financialAccountViewsProvider =
    StreamProvider<List<FinancialAccountWithBalance>>((ref) {
  return ref.watch(financialAccountRepositoryProvider).watchWithBalances();
});

final cashAndBankTotalProvider = Provider<int>((ref) {
  return ref.watch(cashTotalProvider);
});

final personLedgersProvider = StreamProvider<List<PersonLedgerView>>((ref) {
  return ref
      .watch(personRepositoryProvider)
      .watchBalances()
      .map((rows) => [
            for (final row in rows)
              PersonLedgerView(person: row.person, net: row.balance)
          ]);
});

final recentIncomeProvider = StreamProvider<List<FinancialTransaction>>((ref) {
  return ref
      .watch(transactionsRepositoryProvider)
      .watchTypeTransactions(const ['income'], limit: 30);
});

final recentExpenseProvider = StreamProvider<List<FinancialTransaction>>((ref) {
  return ref
      .watch(transactionsRepositoryProvider)
      .watchTypeTransactions(const ['expense'], limit: 30);
});

final overdueTransactionsProvider =
    StreamProvider<List<FinancialTransaction>>((ref) {
  return ref
      .watch(transactionsRepositoryProvider)
      .watchTypeTransactions(const ['debt', 'claim'], limit: 100);
});

final incomeCategoryAccountsProvider = Provider<List<Account>>((ref) {
  return ref.watch(incomeAccountsProvider).valueOrNull ?? const <Account>[];
});

final expenseCategoryAccountsProvider = Provider<List<Account>>((ref) {
  return ref.watch(expenseAccountsProvider).valueOrNull ?? const <Account>[];
});

final allowNegativeBalanceProvider = FutureProvider<bool>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool('allow_negative_balance') ?? false;
});

final settingsAllowNegativeProvider = allowNegativeBalanceProvider;

Future<void> setAllowNegativeBalance(Ref ref, bool value) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('allow_negative_balance', value);
  ref.invalidate(allowNegativeBalanceProvider);
}
