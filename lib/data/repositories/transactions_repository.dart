import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../../core/utils/persian_utils.dart';
import '../database/app_database.dart';
import '../finance_models.dart';
import 'accounting_repository.dart';

/// ثبت دریافت، پرداخت، انتقال، درآمد، هزینه، بدهی و طلب
/// هر عملیات یک سند حسابداری متوازن می‌سازد و اتمیک ثبت می‌شود.
class TransactionsRepository {
  TransactionsRepository(this._db, this._accounting);

  final AppDatabase _db;
  final AccountingRepository _accounting;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── جلوگیری از ثبت تکراری (شماره پیگیری یکسان در همان روز) ──
  Future<void> _guardDuplicate({
    required String type,
    required int amount,
    required DateTime date,
    String? personId,
    String? financialAccountId,
    String? trackingNumber,
  }) async {
    if (trackingNumber == null || trackingNumber.trim().isEmpty) return;
    final table = _db.financialTransactions;
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    Expression<bool> condition = table.transactionType.equals(type) &
        table.amount.equals(amount) &
        table.trackingNumber.equals(trackingNumber.trim()) &
        table.transactionDate.isBiggerOrEqualValue(dayStart) &
        table.transactionDate.isSmallerThanValue(dayEnd);
    if (personId != null) {
      condition = condition & table.personId.equals(personId);
    }
    if (financialAccountId != null) {
      condition = condition & table.financialAccountId.equals(financialAccountId);
    }
    final query = _db.select(_db.financialTransactions)..where((t) => condition);
    final existing = await query.get();
    if (existing.isNotEmpty) {
      throw FinanceValidationException(
          'این عملیات با همین شماره پیگیری قبلاً ثبت شده است.');
    }
  }

  // ── دریافت از شخص (تسویه یا علی‌الحساب) ──
  Future<void> registerReceipt({
    required String personId,
    required String financialAccountId,
    required int amount,
    required DateTime date,
    required PaymentMethod method,
    String? trackingNumber,
    String? description,
  }) async {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ دریافتی باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      await _guardDuplicate(
        type: 'receipt',
        amount: amount,
        date: date,
        personId: personId,
        financialAccountId: financialAccountId,
        trackingNumber: trackingNumber,
      );
      final gl = await _financialGlAccount(financialAccountId);
      final receivable = await _accounting.accountByCode(DefaultAccounts.receivable);
      final txId = _uuid.v4();
      final entryId = await _accounting.postEntry(
        date: date,
        description: description ?? 'دریافت وجه',
        operationRef: 'financial-tx:$txId',
        lines: [
          LineSpec(accountId: gl.id, debit: amount, description: 'دریافت به صندوق/بانک'),
          LineSpec(
              accountId: receivable.id,
              credit: amount,
              personId: personId,
              description: 'تسویه/علی‌الحساب شخص'),
        ],
      );
      await _insertTx(
        id: txId,
        type: 'receipt',
        amount: amount,
        date: date,
        personId: personId,
        financialAccountId: financialAccountId,
        method: method.code,
        trackingNumber: trackingNumber,
        description: description,
        entryId: entryId,
      );
    });
  }

  // ── پرداخت به شخص ──
  Future<void> registerPayment({
    required String personId,
    required String financialAccountId,
    required int amount,
    required DateTime date,
    required PaymentMethod method,
    required bool allowNegativeBalance,
    String? trackingNumber,
    String? description,
  }) async {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ پرداخت باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      await _guardDuplicate(
        type: 'payment',
        amount: amount,
        date: date,
        personId: personId,
        financialAccountId: financialAccountId,
        trackingNumber: trackingNumber,
      );
      final gl = await _financialGlAccount(financialAccountId);
      if (!allowNegativeBalance) {
        final balance = await _accounting.accountBalance(gl.id);
        if (amount > balance) {
          throw FinanceValidationException(
              'موجودی حساب کافی نیست؛ موجودی فعلی: ${formatMoney(balance)}');
        }
      }
      final payable = await _accounting.accountByCode(DefaultAccounts.payable);
      final txId = _uuid.v4();
      final entryId = await _accounting.postEntry(
        date: date,
        description: description ?? 'پرداخت وجه',
        operationRef: 'financial-tx:$txId',
        lines: [
          LineSpec(
              accountId: payable.id,
              debit: amount,
              personId: personId,
              description: 'پرداخت به شخص'),
          LineSpec(accountId: gl.id, credit: amount, description: 'پرداخت از صندوق/بانک'),
        ],
      );
      await _insertTx(
        id: txId,
        type: 'payment',
        amount: amount,
        date: date,
        personId: personId,
        financialAccountId: financialAccountId,
        method: method.code,
        trackingNumber: trackingNumber,
        description: description,
        entryId: entryId,
      );
    });
  }

  // ── انتقال وجه بین حساب‌های خودی (درآمد/هزینه حساب نمی‌شود) ──
  Future<void> registerTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int amount,
    required DateTime date,
    required bool allowNegativeBalance,
    String? description,
  }) async {
    if (fromAccountId == toAccountId) {
      throw FinanceValidationException('حساب مبدأ و مقصد نباید یکسان باشند.');
    }
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ انتقال باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final fromGl = await _financialGlAccount(fromAccountId);
      final toGl = await _financialGlAccount(toAccountId);
      if (!allowNegativeBalance) {
        final balance = await _accounting.accountBalance(fromGl.id);
        if (amount > balance) {
          throw FinanceValidationException(
              'موجودی حساب مبدأ کافی نیست؛ موجودی فعلی: ${formatMoney(balance)}');
        }
      }
      final txId = _uuid.v4();
      final entryId = await _accounting.postEntry(
        date: date,
        description: description ?? 'انتقال وجه بین حساب‌ها',
        operationRef: 'financial-tx:$txId',
        lines: [
          LineSpec(accountId: toGl.id, debit: amount, description: 'ورود به مقصد'),
          LineSpec(accountId: fromGl.id, credit: amount, description: 'خروج از مبدأ'),
        ],
      );
      await _insertTx(
        id: txId,
        type: 'transfer',
        amount: amount,
        date: date,
        financialAccountId: fromAccountId,
        targetFinancialAccountId: toAccountId,
        description: description,
        entryId: entryId,
      );
    });
  }

  // ── ثبت درآمد ──
  Future<void> registerIncome({
    required String title,
    required String categoryCode,
    required int amount,
    required DateTime date,
    required String financialAccountId,
    String? personId,
    String? description,
  }) async {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ درآمد باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final txId = _uuid.v4();
      final gl = await _financialGlAccount(financialAccountId);
      final incomeAccount = await _accounting.accountByCode(categoryCode);
      final entryId = await _accounting.postEntry(
        date: date,
        description: description ?? title,
        operationRef: 'financial-tx:$txId',
        lines: [
          LineSpec(accountId: gl.id, debit: amount, description: 'دریافت درآمد'),
          LineSpec(accountId: incomeAccount.id, credit: amount),
        ],
      );
      await _insertTx(
        id: txId,
        type: 'income',
        amount: amount,
        date: date,
        title: title,
        categoryCode: categoryCode,
        personId: personId,
        financialAccountId: financialAccountId,
        description: description,
        entryId: entryId,
      );
    });
  }

  // ── ثبت هزینه (حساب پرداخت‌کننده اجباری است) ──
  Future<void> registerExpense({
    required String title,
    required String categoryCode,
    required int amount,
    required DateTime date,
    required String financialAccountId,
    required bool allowNegativeBalance,
    String? personId,
    String? referenceNumber,
    String? description,
  }) async {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ هزینه باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final gl = await _financialGlAccount(financialAccountId);
      if (!allowNegativeBalance) {
        final balance = await _accounting.accountBalance(gl.id);
        if (amount > balance) {
          throw FinanceValidationException(
              'موجودی حساب کافی نیست؛ موجودی فعلی: ${formatMoney(balance)}');
        }
      }
      final expenseAccount = await _accounting.accountByCode(categoryCode);
      final txId = _uuid.v4();
      final entryId = await _accounting.postEntry(
        date: date,
        description: description ?? title,
        operationRef: 'financial-tx:$txId',
        lines: [
          LineSpec(accountId: expenseAccount.id, debit: amount),
          LineSpec(accountId: gl.id, credit: amount, description: 'پرداخت هزینه'),
        ],
      );
      await _insertTx(
        id: txId,
        type: 'expense',
        amount: amount,
        date: date,
        title: title,
        categoryCode: categoryCode,
        personId: personId,
        financialAccountId: financialAccountId,
        referenceNumber: referenceNumber,
        description: description,
        entryId: entryId,
      );
    });
  }

  // ── ثبت بدهی جدید (ما بدهکار می‌شویم) و ثبت طلب جدید (شخص به ما بدهکار می‌شود) ──
  Future<void> registerDebt({
    required String personId,
    required int amount,
    required DateTime date,
    DateTime? dueDate,
    String? description,
  }) async {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ بدهی باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final txId = _uuid.v4();
      final payable = await _accounting.accountByCode(DefaultAccounts.payable);
      final capital = await _accounting.accountByCode(DefaultAccounts.capital);
      final entryId = await _accounting.postEntry(
        date: date,
        description: description ?? 'ثبت بدهی',
        operationRef: 'financial-tx:$txId',
        lines: [
          LineSpec(accountId: capital.id, debit: amount),
          LineSpec(
              accountId: payable.id,
              credit: amount,
              personId: personId,
              description: 'بدهی به شخص'),
        ],
      );
      await _insertTx(
        id: txId,
        type: 'debt',
        amount: amount,
        date: date,
        personId: personId,
        dueDate: dueDate,
        description: description,
        entryId: entryId,
      );
    });
  }

  Future<void> registerClaim({
    required String personId,
    required int amount,
    required DateTime date,
    DateTime? dueDate,
    String? description,
  }) async {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ طلب باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final txId = _uuid.v4();
      final receivable = await _accounting.accountByCode(DefaultAccounts.receivable);
      final capital = await _accounting.accountByCode(DefaultAccounts.capital);
      final entryId = await _accounting.postEntry(
        date: date,
        description: description ?? 'ثبت طلب',
        operationRef: 'financial-tx:$txId',
        lines: [
          LineSpec(
              accountId: receivable.id,
              debit: amount,
              personId: personId,
              description: 'طلب از شخص'),
          LineSpec(accountId: capital.id, credit: amount),
        ],
      );
      await _insertTx(
        id: txId,
        type: 'claim',
        amount: amount,
        date: date,
        personId: personId,
        dueDate: dueDate,
        description: description,
        entryId: entryId,
      );
    });
  }

  // ── ابزار مشترک ──
  Future<Account> _financialGlAccount(String financialAccountId) async {
    final account = await (_db.select(_db.financialAccounts)
          ..where((f) => f.id.equals(financialAccountId)))
        .getSingleOrNull();
    if (account == null) {
      throw FinanceValidationException('حساب مالی یافت نشد.');
    }
    final gl = await (_db.select(_db.accounts)
          ..where((a) => a.id.equals(account.glAccountId)))
        .getSingleOrNull();
    if (gl == null) {
      throw FinanceValidationException('حساب معین مرتبط یافت نشد.');
    }
    return gl;
  }

  Future<void> _insertTx({
    required String id,
    required String type,
    required int amount,
    required DateTime date,
    String? title,
    String? categoryCode,
    String? personId,
    String? financialAccountId,
    String? targetFinancialAccountId,
    String? method,
    String? trackingNumber,
    String? referenceNumber,
    DateTime? dueDate,
    String? description,
    required String entryId,
  }) async {
    await _db.into(_db.financialTransactions).insert(FinancialTransactionsCompanion(
          id: Value(id),
          transactionType: Value(type),
          amount: Value(amount),
          transactionDate: Value(date),
          title: title == null ? const Value.absent() : Value(title),
          categoryCode:
              categoryCode == null ? const Value.absent() : Value(categoryCode),
          personId: personId == null ? const Value.absent() : Value(personId),
          financialAccountId: financialAccountId == null
              ? const Value.absent()
              : Value(financialAccountId),
          targetFinancialAccountId: targetFinancialAccountId == null
              ? const Value.absent()
              : Value(targetFinancialAccountId),
          method: method == null ? const Value.absent() : Value(method),
          trackingNumber: trackingNumber == null
              ? const Value.absent()
              : Value(trackingNumber),
          referenceNumber: referenceNumber == null
              ? const Value.absent()
              : Value(referenceNumber),
          dueDate: dueDate == null ? const Value.absent() : Value(dueDate),
          description:
              description == null ? const Value.absent() : Value(description),
          journalEntryId: Value(entryId),
          createdAt: Value(DateTime.now()),
        ));
  }

  // ── جریان‌های نمایشی و گزارشی ──
  Stream<List<FinancialTransaction>> watchPersonTransactions(String personId) {
    return (_db.select(_db.financialTransactions)
          ..where((t) => t.personId.equals(personId))
          ..orderBy([(t) => OrderingTerm.desc(t.transactionDate)]))
        .watch();
  }

  Stream<List<FinancialTransaction>> watchTransfers({int limit = 20}) {
    return (_db.select(_db.financialTransactions)
          ..where((t) => t.transactionType.equals('transfer'))
          ..orderBy([(t) => OrderingTerm.desc(t.transactionDate)])
          ..limit(limit))
        .watch();
  }

  /// تفکیک دریافت/پرداخت بر اساس روش (برای گزارش‌ها)
  Stream<List<(String, String, int)>> watchTypeMethodTotals() {
    final typeExp = _db.financialTransactions.transactionType;
    final methodExp = _db.financialTransactions.method;
    final sumExp = _db.financialTransactions.amount.sum();
    final query = _db.selectOnly(_db.financialTransactions)
      ..addColumns([typeExp, methodExp, sumExp])
      ..where(typeExp.isIn(const ['receipt', 'payment']))
      ..groupBy([typeExp, methodExp]);
    return query.watch().map((rows) => rows
        .map((row) => (
              row.read(typeExp) ?? '',
              row.read(methodExp) ?? '',
              row.read(sumExp) ?? 0,
            ))
        .toList());
  }

  Stream<List<FinancialTransaction>> watchTypeTransactions(
    List<String> types, {
    int limit = 50,
  }) {
    return (_db.select(_db.financialTransactions)
          ..where((t) => t.transactionType.isIn(types))
          ..orderBy([(t) => OrderingTerm.desc(t.transactionDate)])
          ..limit(limit))
        .watch();
  }
}
