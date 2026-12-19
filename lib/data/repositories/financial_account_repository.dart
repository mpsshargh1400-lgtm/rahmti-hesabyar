import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../database/app_database.dart';
import '../finance_models.dart';

import 'accounting_repository.dart';
/// مدیریت صندوق، حساب‌های بانکی و کارت‌ها
class FinancialAccountRepository {
  FinancialAccountRepository(this._db, this._accounting);

  final AppDatabase _db;
  final AccountingRepository _accounting;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── موجودی هر حساب از روی اسناد (سند افتتاحیه + تراکنش‌ها) ──
  Stream<List<FinancialAccountWithBalance>> watchWithBalances() {
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.select(_db.financialAccounts).join([
      innerJoin(_db.accounts,
          _db.accounts.id.equalsExp(_db.financialAccounts.glAccountId)),
      leftOuterJoin(
          _db.journalLines, _db.journalLines.accountId.equalsExp(_db.accounts.id)),
    ])
      ..groupBy([_db.financialAccounts.id]);
    return query.watch().map((rows) {
      final result = rows.map((row) {
        final account = row.readTable(_db.financialAccounts);
        final balance =
            ((row.read(debitSum) ?? 0) - (row.read(creditSum) ?? 0)).toInt();
        return FinancialAccountWithBalance(account: account, balance: balance);
      }).toList();
      result.sort((a, b) => a.account.name.compareTo(b.account.name));
      return result;
    });
  }

  /// افزودن حساب مالی + ساخت حساب معین اختصاصی + سند افتتاحیه (اتمیک)
  Future<void> add({
    required String name,
    required FinancialAccountType type,
    String? bankName,
    String? accountNumber,
    int openingBalance = 0,
    required DateTime openingDate,
  }) {
    return _db.transaction(() async {
      final glAccountId = await _createGlAccount(name);
      final id = _uuid.v4();
      await _db.into(_db.financialAccounts).insert(FinancialAccountsCompanion(
            id: Value(id),
            name: Value(name),
            accountType: Value(type.code),
            bankName:
                bankName == null ? const Value.absent() : Value(bankName),
            accountNumber: accountNumber == null
                ? const Value.absent()
                : Value(accountNumber),
            openingBalance: Value(openingBalance),
            openingDate: Value(openingDate),
            isActive: const Value(true),
            glAccountId: Value(glAccountId),
            createdAt: Value(DateTime.now()),
          ));
      if (openingBalance != 0) {
        // سند افتتاحیه متوازن: بدهکار صندوق/بانک — بستانکار سرمایه اولیه
        final capital = await _accounting.accountByCode(DefaultAccounts.capital);
        await _accounting.postEntry(
          date: openingDate,
          description: 'موجودی افتتاحیه $name',
          operationRef: 'opening:$id',
          lines: [
            LineSpec(accountId: glAccountId, debit: openingBalance),
            LineSpec(accountId: capital.id, credit: openingBalance),
          ],
        );
      }
    });
  }

  /// هر حساب مالی یک حساب معین اختصاصی (کد ۱۱۰۱xx) می‌گیرد.
  Future<String> _createGlAccount(String name) async {
    final existing = await (_db.select(_db.accounts)
          ..where((a) => a.code.like('${DefaultAccounts.financialAccountCodeBase}%')))
        .get();
    final serial = existing.length + 1;
    final code =
        '${DefaultAccounts.financialAccountCodeBase}${serial.toString().padLeft(2, '0')}';
    final id = _uuid.v4();
    await _db.into(_db.accounts).insert(AccountsCompanion(
          id: Value(id),
          code: Value(code),
          name: Value(name),
          accountType: const Value('asset'),
          nature: const Value('debit'),
          isSystem: const Value(true),
          createdAt: Value(DateTime.now()),
        ));
    return id;
  }

  Future<void> setActive(String id, bool active) async {
    await (_db.update(_db.financialAccounts)..where((f) => f.id.equals(id)))
        .write(FinancialAccountsCompanion(isActive: Value(active)));
  }

  Future<FinancialAccount> byId(String id) async {
    final account = await (_db.select(_db.financialAccounts)
          ..where((f) => f.id.equals(id)))
        .getSingleOrNull();
    if (account == null) {
      throw FinanceValidationException('حساب مالی یافت نشد.');
    }
    return account;
  }
}
