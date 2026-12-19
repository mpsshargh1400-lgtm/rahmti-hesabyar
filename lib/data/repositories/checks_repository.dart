import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../database/app_database.dart';
import '../finance_models.dart';
import 'accounting_repository.dart';

/// ثبت و پیگیری چک‌ها — ثبت چک به‌تنهایی موجودی نقدی را تغییر نمی‌دهد؛
/// فقط «وصول» وجه را وارد حساب مالی می‌کند.
class ChecksRepository {
  ChecksRepository(this._db, this._accounting);

  final AppDatabase _db;
  final AccountingRepository _accounting;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  // ── ثبت چک دریافتی ──
  Future<void> registerIncoming({
    required int amount,
    required String checkNumber,
    required String bankName,
    required DateTime issueDate,
    required DateTime dueDate,
    String? personId,
    String? issuerName,
    String? receiverName,
    String? description,
  }) {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ چک باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final txId = _uuid.v4();
      final chequesIn =
          await _accounting.accountByCode(DefaultAccounts.chequesInTransit);
      final receivable = await _accounting.accountByCode(DefaultAccounts.receivable);
      final entryId = await _accounting.postEntry(
        date: issueDate,
        description: 'دریافت چک شماره $checkNumber',
        operationRef: 'check:$txId',
        lines: [
          LineSpec(accountId: chequesIn.id, debit: amount, description: 'چک در جریان وصول'),
          LineSpec(
              accountId: receivable.id,
              credit: amount,
              personId: personId,
              description: 'تنظیم حساب شخص'),
        ],
      );
      final checkId = _uuid.v4();
      await _insertCheck(
        id: checkId,
        checkNumber: checkNumber,
        amount: amount,
        issueDate: issueDate,
        dueDate: dueDate,
        bankName: bankName,
        issuerName: issuerName,
        receiverName: receiverName,
        kind: 'received',
        status: 'received',
        personId: personId,
        description: description,
        entryId: entryId,
      );
      await _log(checkId, null, 'received', 'ثبت چک دریافتی');
    });
  }

  // ── ثبت چک پرداختی ──
  Future<void> registerOutgoing({
    required int amount,
    required String checkNumber,
    required String bankName,
    required DateTime issueDate,
    required DateTime dueDate,
    String? personId,
    String? issuerName,
    String? receiverName,
    String? description,
  }) {
    if (amount <= 0) {
      throw FinanceValidationException('مبلغ چک باید بیشتر از صفر باشد.');
    }
    return _db.transaction(() async {
      final txId = _uuid.v4();
      final outstanding =
          await _accounting.accountByCode(DefaultAccounts.chequesOutstanding);
      final payable = await _accounting.accountByCode(DefaultAccounts.payable);
      final entryId = await _accounting.postEntry(
        date: issueDate,
        description: 'صدور چک شماره $checkNumber',
        operationRef: 'check:$txId',
        lines: [
          LineSpec(
              accountId: payable.id,
              debit: amount,
              personId: personId,
              description: 'تنظیم حساب شخص'),
          LineSpec(accountId: outstanding.id, credit: amount, description: 'چک صادرشده'),
        ],
      );
      final checkId = _uuid.v4();
      await _insertCheck(
        id: checkId,
        checkNumber: checkNumber,
        amount: amount,
        issueDate: issueDate,
        dueDate: dueDate,
        bankName: bankName,
        issuerName: issuerName,
        receiverName: receiverName,
        kind: 'paid',
        status: 'paid',
        personId: personId,
        description: description,
        entryId: entryId,
      );
      await _log(checkId, null, 'paid', 'ثبت چک پرداختی');
    });
  }

  // ── تغییر وضعیت چک با اثر مالی صحیح ──
  Future<void> changeStatus({
    required String checkId,
    required CheckStatus to,
    String? financialAccountId,
    String? note,
  }) async {
    return _db.transaction(() async {
      final check = await (_db.select(_db.checks)..where((c) => c.id.equals(checkId)))
          .getSingleOrNull();
      if (check == null) {
        throw FinanceValidationException('چک یافت نشد.');
      }
      final current = CheckStatusX.fromCode(check.status);
      if (current.isFinal) {
        throw FinanceValidationException('این چک وضعیت نهایی دارد و قابل تغییر نیست.');
      }
      final kind = CheckKindX.fromCode(check.checkKind);
      final personId = check.personId;
      final amount = check.amount;
      String entryId;

      switch (to) {
        case CheckStatus.cleared:
          // وجه چک وارد/خارج می‌شود
          if (kind == CheckKind.received) {
            if (financialAccountId == null) {
              throw FinanceValidationException('حساب مقصد وصول را انتخاب کنید.');
            }
            final gl = await _financialGl(financialAccountId);
            final chequesIn =
                await _accounting.accountByCode(DefaultAccounts.chequesInTransit);
            entryId = await _accounting.postEntry(
              date: DateTime.now(),
              description: 'وصول چک شماره ${check.checkNumber}',
              operationRef: 'check-clear:${check.id}',
              lines: [
                LineSpec(accountId: gl.id, debit: amount, description: 'وصول چک'),
                LineSpec(accountId: chequesIn.id, credit: amount),
              ],
            );
          } else {
            if (financialAccountId == null) {
              throw FinanceValidationException('حساب بانکی پرداخت را انتخاب کنید.');
            }
            final gl = await _financialGl(financialAccountId);
            final outstanding =
                await _accounting.accountByCode(DefaultAccounts.chequesOutstanding);
            entryId = await _accounting.postEntry(
              date: DateTime.now(),
              description: 'پرداخت چک شماره ${check.checkNumber} از بانک',
              operationRef: 'check-clear:${check.id}',
              lines: [
                LineSpec(accountId: outstanding.id, debit: amount),
                LineSpec(accountId: gl.id, credit: amount, description: 'خروج وجه از بانک'),
              ],
            );
          }
          break;
        case CheckStatus.bounced:
          if (kind == CheckKind.received) {
            // طلب برمی‌گردد
            final receivable =
                await _accounting.accountByCode(DefaultAccounts.receivable);
            final chequesIn =
                await _accounting.accountByCode(DefaultAccounts.chequesInTransit);
            entryId = await _accounting.postEntry(
              date: DateTime.now(),
              description: 'برگشت چک شماره ${check.checkNumber}',
              operationRef: 'check-bounce:${check.id}',
              lines: [
                LineSpec(accountId: receivable.id, debit: amount, personId: personId),
                LineSpec(accountId: chequesIn.id, credit: amount),
              ],
            );
          } else {
            // بدهی دوباره برقرار می‌شود
            final outstanding =
                await _accounting.accountByCode(DefaultAccounts.chequesOutstanding);
            final payable = await _accounting.accountByCode(DefaultAccounts.payable);
            entryId = await _accounting.postEntry(
              date: DateTime.now(),
              description: 'برگشت چک پرداختی شماره ${check.checkNumber}',
              operationRef: 'check-bounce:${check.id}',
              lines: [
                LineSpec(accountId: outstanding.id, debit: amount),
                LineSpec(accountId: payable.id, credit: amount, personId: personId),
              ],
            );
          }
          break;
        case CheckStatus.cancelled:
          // ابطال = برگشت اثر ثبت اولیه
          if (kind == CheckKind.received) {
            final receivable =
                await _accounting.accountByCode(DefaultAccounts.receivable);
            final chequesIn =
                await _accounting.accountByCode(DefaultAccounts.chequesInTransit);
            entryId = await _accounting.postEntry(
              date: DateTime.now(),
              description: 'ابطال چک شماره ${check.checkNumber}',
              operationRef: 'check-cancel:${check.id}',
              lines: [
                LineSpec(accountId: receivable.id, debit: amount, personId: personId),
                LineSpec(accountId: chequesIn.id, credit: amount),
              ],
            );
          } else {
            final outstanding =
                await _accounting.accountByCode(DefaultAccounts.chequesOutstanding);
            final payable = await _accounting.accountByCode(DefaultAccounts.payable);
            entryId = await _accounting.postEntry(
              date: DateTime.now(),
              description: 'ابطال چک پرداختی شماره ${check.checkNumber}',
              operationRef: 'check-cancel:${check.id}',
              lines: [
                LineSpec(accountId: payable.id, debit: amount, personId: personId),
                LineSpec(accountId: outstanding.id, credit: amount),
              ],
            );
          }
          break;
        default:
          throw FinanceValidationException('انتقال به این وضعیت مجاز نیست.');
      }

      await (_db.update(_db.checks)..where((c) => c.id.equals(checkId))).write(
        ChecksCompanion(status: Value(to.code)),
      );
      await _log(checkId, current.code, to.code, note);
    });
  }

  // ── جریان‌ها ──
  Stream<List<Check>> watchChecks() {
    return (_db.select(_db.checks)
          ..orderBy([(c) => OrderingTerm.asc(c.dueDate)]))
        .watch();
  }

  /// چک‌های سررسیدشده یا نزدیک سررسید (هشدار)
  Stream<List<Check>> watchDueChecks({int withinDays = 7}) {
    final today = DateTime.now();
    final todayStart = DateTime(today.year, today.month, today.day);
    final limitDate = todayStart.add(Duration(days: withinDays));
    return (_db.select(_db.checks)
          ..where((c) =>
              c.dueDate.isSmallerOrEqualValue(limitDate) &
              c.status.isIn(const ['received', 'paid', 'pending']))
          ..orderBy([(c) => OrderingTerm.asc(c.dueDate)]))
        .watch();
  }

  Stream<List<CheckStatusLog>> watchStatusLog(String checkId) {
    return (_db.select(_db.checkStatusLogs)
          ..where((l) => l.checkId.equals(checkId))
          ..orderBy([(l) => OrderingTerm.desc(l.changedAt)]))
        .watch();
  }

  // ── ابزار ──
  Future<Account> _financialGl(String financialAccountId) async {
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

  Future<void> _insertCheck({
    required String id,
    required String checkNumber,
    required int amount,
    required DateTime issueDate,
    required DateTime dueDate,
    required String bankName,
    String? issuerName,
    String? receiverName,
    required String kind,
    required String status,
    String? personId,
    String? description,
    required String entryId,
  }) async {
    await _db.into(_db.checks).insert(ChecksCompanion(
          id: Value(id),
          checkNumber: Value(checkNumber),
          amount: Value(amount),
          issueDate: Value(issueDate),
          dueDate: Value(dueDate),
          bankName: Value(bankName),
          issuerName:
              issuerName == null ? const Value.absent() : Value(issuerName),
          receiverName: receiverName == null
              ? const Value.absent()
              : Value(receiverName),
          checkKind: Value(kind),
          status: Value(status),
          personId: personId == null ? const Value.absent() : Value(personId),
          description:
              description == null ? const Value.absent() : Value(description),
          journalEntryId: Value(entryId),
          createdAt: Value(DateTime.now()),
        ));
  }

  Future<void> _log(String checkId, String? from, String to, String? note) async {
    await _db.into(_db.checkStatusLogs).insert(CheckStatusLogsCompanion(
          id: Value(_uuid.v4()),
          checkId: Value(checkId),
          fromStatus: from == null ? const Value.absent() : Value(from),
          toStatus: Value(to),
          note: note == null ? const Value.absent() : Value(note),
          changedAt: Value(DateTime.now()),
        ));
  }
}
