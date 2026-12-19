import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rahmati_hesabyar/data/database/app_database.dart';
import 'package:rahmati_hesabyar/data/finance_models.dart';
import 'package:rahmati_hesabyar/data/repositories/accounting_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/checks_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/financial_account_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/person_repository.dart';
import 'package:rahmati_hesabyar/data/repositories/transactions_repository.dart';

void main() {
  late AppDatabase db;
  late AccountingRepository accounting;
  late PersonRepository persons;
  late FinancialAccountRepository financialAccounts;
  late TransactionsRepository transactions;
  late ChecksRepository checks;
  late String cashGlId;
  late String bankGlId;
  late String cashFaId;
  late String bankFaId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    accounting = AccountingRepository(db);
    persons = PersonRepository(db);
    financialAccounts = FinancialAccountRepository(db, accounting);
    transactions = TransactionsRepository(db, accounting);
    checks = ChecksRepository(db, accounting);
    await financialAccounts.add(
      name: 'صندوق مغازه',
      type: FinancialAccountType.cash,
      openingBalance: 1000000,
      openingDate: DateTime.now(),
    );
    await financialAccounts.add(
      name: 'بانک ملی',
      type: FinancialAccountType.bank,
      openingBalance: 5000000,
      openingDate: DateTime.now(),
    );
    final accountsWithBalance =
        await financialAccounts.watchWithBalances().first;
    final cash = accountsWithBalance
        .firstWhere((f) => f.account.name == 'صندوق مغازه');
    final bank = accountsWithBalance
        .firstWhere((f) => f.account.name == 'بانک ملی');
    cashGlId = cash.account.glAccountId;
    bankGlId = bank.account.glAccountId;
    cashFaId = cash.account.id;
    bankFaId = bank.account.id;
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> createPerson(String name) async {
    await persons.add(name: name, type: PersonType.customer);
    final all = await db.select(db.persons).get();
    return all.firstWhere((p) => p.name == name).id;
  }

  test('سرفصل‌های پیش‌فرض ثبت شده‌اند', () async {
    final receivable = await accounting.accountByCode('1200');
    final payable = await accounting.accountByCode('2100');
    expect(receivable.name, contains('دریافتنی'));
    expect(payable.name, contains('پرداختنی'));
  });

  test('سند نامتوازن رد می‌شود', () async {
    await expectLater(
      accounting.postEntry(
        date: DateTime.now(),
        description: 'تست',
        lines: [
          LineSpec(accountId: cashGlId, debit: 100),
          LineSpec(accountId: bankGlId, credit: 90),
        ],
      ),
      throwsA(isA<UnbalancedEntryException>()),
    );
  });

  test('ثبت دریافت، موجودی صندوق را زیاد و مانده شخص را کم می‌کند', () async {
    final personId = await createPerson('رضایی');
    await transactions.registerReceipt(
      personId: personId,
      financialAccountId: cashFaId,
      amount: 500000,
      date: DateTime.now(),
      method: PaymentMethod.cash,
    );
    final cashBalance = await accounting.accountBalance(cashGlId);
    expect(cashBalance, 1500000);
    final personBalance = await persons.balance(personId);
    expect(personBalance, -500000);
  });

  test('پرداخت بیشتر از موجودی بدون اجازه رد می‌شود', () async {
    final personId = await createPerson('کریمی');
    await expectLater(
      transactions.registerPayment(
        personId: personId,
        financialAccountId: cashFaId,
        amount: 2000000,
        date: DateTime.now(),
        method: PaymentMethod.cash,
        allowNegativeBalance: false,
      ),
      throwsA(isA<FinanceValidationException>()),
    );
  });

  test('انتقال وجه، درآمد یا هزینه حساب نمی‌شود', () async {
    await transactions.registerTransfer(
      fromAccountId: cashFaId,
      toAccountId: bankFaId,
      amount: 400000,
      date: DateTime.now(),
      allowNegativeBalance: false,
    );
    final totals = await accounting.incomeExpenseTotals(
      from: DateTime(2000),
      to: DateTime.now().add(const Duration(days: 1)),
    );
    expect(totals.income, 0);
    expect(totals.expense, 0);
    final cashBalance = await accounting.accountBalance(cashGlId);
    expect(cashBalance, 600000);
    final bankBalance = await accounting.accountBalance(bankGlId);
    expect(bankBalance, 5400000);
  });

  test('هزینه و درآمد، سود امروز را درست می‌سازند', () async {
    await transactions.registerIncome(
      title: 'خدمات',
      categoryCode: '4102',
      amount: 800000,
      date: DateTime.now(),
      financialAccountId: cashFaId,
    );
    await transactions.registerExpense(
      title: 'اجاره',
      categoryCode: '5101',
      amount: 300000,
      date: DateTime.now(),
      financialAccountId: cashFaId,
      allowNegativeBalance: false,
    );
    final profit = await accounting.watchTodayProfit().first;
    expect(profit, 500000);
  });

  test('شماره اسناد یکتا است', () async {
    await accounting.postEntry(
      date: DateTime.now(),
      description: 'تست ۱',
      lines: [
        LineSpec(accountId: cashGlId, debit: 100),
        LineSpec(accountId: bankGlId, credit: 100),
      ],
    );
    await accounting.postEntry(
      date: DateTime.now(),
      description: 'تست ۲',
      lines: [
        LineSpec(accountId: cashGlId, debit: 50),
        LineSpec(accountId: bankGlId, credit: 50),
      ],
    );
    final entries = await db.select(db.journalEntries).get();
    final numbers = entries.map((e) => e.entryNumber).toList();
    expect(numbers.length, numbers.toSet().length);
  });

  test('ثبت چک دریافتی موجودی را تغییر نمی‌دهد؛ وصول تغییر می‌دهد', () async {
    final personId = await createPerson('مریمی');
    await checks.registerIncoming(
      personId: personId,
      amount: 300000,
      checkNumber: '123456',
      bankName: 'بانک ملت',
      issueDate: DateTime.now(),
      dueDate: DateTime.now().add(const Duration(days: 10)),
    );
    final beforeClear = await accounting.accountBalance(cashGlId);
    expect(beforeClear, 1000000);
    final checkRow = (await db.select(db.checks).get()).single;
    await checks.changeStatus(
      checkId: checkRow.id,
      to: CheckStatus.cleared,
      financialAccountId: cashFaId,
    );
    final afterClear = await accounting.accountBalance(cashGlId);
    expect(afterClear, 1300000);
  });

  test('تراز آزمایشی متوازن است', () async {
    final personId = await createPerson('احمدی');
    await transactions.registerReceipt(
      personId: personId,
      financialAccountId: cashFaId,
      amount: 200000,
      date: DateTime.now(),
      method: PaymentMethod.cash,
    );
    final trial = await accounting.watchTrialBalance().first;
    final totalDebit = trial.fold<int>(0, (s, r) => s + r.debitSum);
    final totalCredit = trial.fold<int>(0, (s, r) => s + r.creditSum);
    expect(totalDebit, totalCredit);
  });

  test('ثبت طلب، مانده شخص را افزایش می‌دهد', () async {
    final personId = await createPerson('صادقی');
    await transactions.registerClaim(
      personId: personId,
      amount: 700000,
      date: DateTime.now(),
    );
    final balance = await persons.balance(personId);
    expect(balance, 700000);
  });
}
