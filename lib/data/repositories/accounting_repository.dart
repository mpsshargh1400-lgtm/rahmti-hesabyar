import 'package:drift/drift.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../database/app_database.dart';
import '../finance_models.dart';
import '../../core/utils/jalali_utils.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/auth/access_control.dart';
import 'audit_repository.dart';

/// مشخصات یک ردیف سند برای ثبت
class LineSpec {
  const LineSpec({
    required this.accountId,
    this.debit = 0,
    this.credit = 0,
    this.personId,
    this.description,
  });

  final String accountId;
  final int debit;
  final int credit;
  final String? personId;
  final String? description;
}

/// موتور ثبت سند حسابداری — همه عملیات مالی از این مسیر عبور می‌کنند.
/// مرحله ۵: هر سند قطعی به‌طور خودکار در حسابرسی ثبت می‌شود و
/// در نشست فعال، نقش کاربر باید مجوز ثبت مالی داشته باشد.
class AccountingRepository {
  AccountingRepository(this._db);

  final AppDatabase _db;
  late final AuditRepository _audit = AuditRepository(_db);
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── یافتن حساب بر اساس کد سیستمی ──
  Future<Account> accountByCode(String code) async {
    final query = _db.select(_db.accounts)..where((a) => a.code.equals(code));
    final account = await query.getSingleOrNull();
    if (account == null) {
      throw FinanceValidationException('حساب با کد $code یافت نشد.');
    }
    return account;
  }

  /// ثبت سند متوازن.
  /// توجه: تراکنش توسط فراخواننده باز می‌شود تا سند و عملیات مرتبط اتمیک بمانند.
  Future<String> postEntry({
    required DateTime date,
    required String description,
    String? operationRef,
    required List<LineSpec> lines,
  }) async {
    // گیت منطقی: هر سند مالی فقط با مجوز ثبت مالی (یا فروش/خرید/دریافت/پرداخت)
    AccessControl.requireAny({
      Permission.recordReceipt,
      Permission.recordPayment,
      Permission.recordSale,
      Permission.recordPurchase,
    });

    final validLines = lines.where((l) => l.debit > 0 || l.credit > 0).toList();
    if (validLines.isEmpty) {
      throw FinanceValidationException('سند بدون ردیف معتبر ثبت نمی‌شود.');
    }
    final debitSum = validLines.fold<int>(0, (sum, l) => sum + l.debit);
    final creditSum = validLines.fold<int>(0, (sum, l) => sum + l.credit);
    if (debitSum != creditSum || debitSum <= 0) {
      throw UnbalancedEntryException(
          'مجموع بدهکار ($debitSum) و بستانکار ($creditSum) برابر نیست.');
    }
    for (final line in validLines) {
      if (line.debit > 0 && line.credit > 0) {
        throw UnbalancedEntryException('هر ردیف فقط بدهکار یا بستانکار است.');
      }
    }

    // شماره سند یکتا و پیوسته
    final maxExp = _db.journalEntries.entryNumber.max();
    final numberRow =
        await (_db.selectOnly(_db.journalEntries)..addColumns([maxExp])).getSingle();
    final entryNumber = (numberRow.read(maxExp) ?? 0) + 1;

    final entryId = _uuid.v4();
    final now = DateTime.now();
    await _db.into(_db.journalEntries).insert(JournalEntriesCompanion(
          id: Value(entryId),
          entryNumber: Value(entryNumber),
          entryDate: Value(date),
          description: Value(description),
          status: const Value('finalized'),
          createdAt: Value(now),
          updatedAt: Value(now),
          operationRef:
              operationRef == null ? const Value.absent() : Value(operationRef),
        ));

    for (final line in validLines) {
      await _db.into(_db.journalLines).insert(JournalLinesCompanion(
            id: Value(_uuid.v4()),
            entryId: Value(entryId),
            accountId: Value(line.accountId),
            debit: Value(line.debit),
            credit: Value(line.credit),
            lineDescription: line.description == null
                ? const Value.absent()
                : Value(line.description),
            personId:
                line.personId == null ? const Value.absent() : Value(line.personId),
          ));
    }

    // حسابرسی: در همان تراکنشِ عملیات ثبت می‌شود
    await _audit.log(
      action: 'post_entry',
      section: 'accounting',
      recordId: entryId,
      actorName: SessionService.current?.name,
      afterValue: 'سند شماره $entryNumber — بدهکار $debitSum / بستانکار $creditSum',
      description: description,
    );
    return entryId;
  }

  // ── موجودی یک حساب (بدهکار منهای بستانکار) ──
  Future<int> accountBalance(String accountId) async {
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.selectOnly(_db.journalLines)
      ..addColumns([debitSum, creditSum])
      ..where(_db.journalLines.accountId.equals(accountId));
    final row = await query.getSingle();
    return (row.read(debitSum) ?? 0) - (row.read(creditSum) ?? 0);
  }

  // ── تراز آزمایشی ──
  Stream<List<TrialBalanceRow>> watchTrialBalance() {
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.select(_db.accounts).join([
      leftOuterJoin(
          _db.journalLines, _db.journalLines.accountId.equalsExp(_db.accounts.id)),
    ])
      ..where(_db.accounts.isActive.equals(true))
      ..groupBy([_db.accounts.id]);
    return query.watch().map((rows) {
      final result = rows.map((row) {
        final account = row.readTable(_db.accounts);
        return TrialBalanceRow(
          account: account,
          debitSum: row.read(debitSum) ?? 0,
          creditSum: row.read(creditSum) ?? 0,
        );
      }).toList();
      result.sort((a, b) => a.account.code.compareTo(b.account.code));
      return result;
    });
  }

  // ── جمع درآمد و هزینه یک بازه (بر اساس اسناد) ──
  Future<IncomeExpenseTotals> incomeExpenseTotals({
    required DateTime from,
    required DateTime to,
  }) async {
    final query = _db.select(_db.journalLines).join([
      innerJoin(
          _db.journalEntries, _db.journalEntries.id.equalsExp(_db.journalLines.entryId)),
      innerJoin(
          _db.accounts, _db.accounts.id.equalsExp(_db.journalLines.accountId)),
    ])
      ..where(_db.accounts.accountType.isIn(const ['income', 'expense']) &
          _db.journalEntries.entryDate.isBiggerOrEqualValue(from) &
          _db.journalEntries.entryDate.isSmallerThanValue(to));
    final rows = await query.get();
    int income = 0, expense = 0;
    for (final row in rows) {
      final line = row.readTable(_db.journalLines);
      final account = row.readTable(_db.accounts);
      if (account.accountType == 'income') {
        income += line.credit - line.debit;
      } else {
        expense += line.debit - line.credit;
      }
    }
    return IncomeExpenseTotals(income: income, expense: expense);
  }

  // ── مقایسه ماهانه درآمد/هزینه (۶ ماه گذشته) ──
  Future<List<MonthlyIncomeExpense>> monthlyIncomeExpense(int months) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = today.subtract(Duration(days: 30 * months));
    final to = today.add(const Duration(days: 1));
    final query = _db.select(_db.journalLines).join([
      innerJoin(
          _db.journalEntries, _db.journalEntries.id.equalsExp(_db.journalLines.entryId)),
      innerJoin(
          _db.accounts, _db.accounts.id.equalsExp(_db.journalLines.accountId)),
    ])
      ..where(_db.accounts.accountType.isIn(const ['income', 'expense']) &
          _db.journalEntries.entryDate.isBiggerOrEqualValue(from) &
          _db.journalEntries.entryDate.isSmallerThanValue(to));
    final rows = await query.get();
    final keys = <String>[];
    final totals = <String, MonthlyIncomeExpense>{};
    for (final row in rows) {
      final line = row.readTable(_db.journalLines);
      final entry = row.readTable(_db.journalEntries);
      final account = row.readTable(_db.accounts);
      final key = _monthKey(entry.entryDate);
      final current = totals[key] ??
          MonthlyIncomeExpense(
              monthLabel: jalaliMonthLabel(entry.entryDate),
              income: 0,
              expense: 0);
      if (!keys.contains(key)) keys.add(key);
      if (account.accountType == 'income') {
        totals[key] = MonthlyIncomeExpense(
          monthLabel: current.monthLabel,
          income: current.income + line.credit - line.debit,
          expense: current.expense,
        );
      } else {
        totals[key] = MonthlyIncomeExpense(
          monthLabel: current.monthLabel,
          income: current.income,
          expense: current.expense + line.debit - line.credit,
        );
      }
    }
    keys.sort();
    return [for (final key in keys) totals[key]!];
  }

  String _monthKey(DateTime dt) {
    final j = Jalali.fromDateTime(dt);
    return '${j.year}-${j.month.toString().padLeft(2, '0')}';
  }

  // ── سود امروز (درآمد امروز منهای هزینه امروز) — زنده ──
  Stream<int> watchTodayProfit() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final typeExp = _db.accounts.accountType;
    final creditSum = _db.journalLines.credit.sum();
    final debitSum = _db.journalLines.debit.sum();
    final query = _db.select(_db.journalLines).join([
      innerJoin(
          _db.journalEntries, _db.journalEntries.id.equalsExp(_db.journalLines.entryId)),
      innerJoin(
          _db.accounts, _db.accounts.id.equalsExp(_db.journalLines.accountId)),
    ])
      ..where(_db.accounts.accountType.isIn(const ['income', 'expense']) &
          _db.journalEntries.entryDate.isBiggerOrEqualValue(start) &
          _db.journalEntries.entryDate.isSmallerThanValue(end))
      ..groupBy([typeExp])
      ..addColumns([typeExp, creditSum, debitSum]);
    return query.watch().map((rows) {
      int income = 0, expense = 0;
      for (final row in rows) {
        final type = row.read(typeExp);
        final credit = row.read(creditSum) ?? 0;
        final debit = row.read(debitSum) ?? 0;
        if (type == 'income') {
          income += credit - debit;
        } else {
          expense += debit - credit;
        }
      }
      return income - expense;
    });
  }
}
