import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart' as uuid_pkg;

import '../../core/utils/persian_utils.dart';
import '../../shared/auth/access_control.dart';
import '../database/app_database.dart';
import '../finance_models.dart';

/// مدیریت اشخاص (مشتری، تأمین‌کننده، هر دو، سایر)
/// مرحله ۴: سقف اعتبار فروش نسیه و تخفیف پیش‌فرض درصدی مشتری
/// مرحله ۵: تغییر اشخاص از گیت دسترسی عبور می‌کند (مشاهده‌گر ممنوع)
class PersonRepository {
  PersonRepository(this._db);

  final AppDatabase _db;
  static const uuid_pkg.Uuid _uuid = uuid_pkg.Uuid();

  void _denyViewer() {
    if (AccessControl.currentRole == AppRole.viewer) {
      throw const PermissionDeniedException(
          'کاربر مشاهده‌گر اجازه تغییر اطلاعات را ندارد.');
    }
  }

  Stream<List<Person>> watchPersons() {
    return (_db.select(_db.persons)..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .watch();
  }

  Future<Person> byId(String id) async {
    final person = await (_db.select(_db.persons)
          ..where((p) => p.id.equals(id)))
        .getSingleOrNull();
    if (person == null) {
      throw FinanceValidationException('شخص یافت نشد.');
    }
    return person;
  }

  // ── اعتبارسنجی شماره‌ها و شناسه‌ها ──
  String? _validate({
    required String? phone,
    required String? mobile,
    required String? nationalId,
    required String? economicCode,
  }) {
    String? digits(String? raw) =>
        raw == null || raw.trim().isEmpty ? null : enDigits(raw).trim();
    final mobileDigits = digits(mobile);
    if (mobileDigits != null &&
        !(mobileDigits.length == 11 && mobileDigits.startsWith('09'))) {
      return 'شماره همراه معتبر نیست؛ نمونه: ۰۹۱۲۳۴۵۶۷۸۹';
    }
    final phoneDigits = digits(phone);
    if (phoneDigits != null && phoneDigits.length < 8) {
      return 'شماره تماس معتبر نیست.';
    }
    final national = digits(nationalId);
    if (national != null && national.length != 10) {
      return 'شناسه ملی باید ۱۰ رقم باشد.';
    }
    final economic = digits(economicCode);
    if (economic != null && (economic.length < 10 || economic.length > 12)) {
      return 'کد اقتصادی باید بین ۱۰ تا ۱۲ رقم باشد.';
    }
    return null;
  }

  Future<void> add({
    required String name,
    required PersonType type,
    String? phone,
    String? mobile,
    String? address,
    String? economicCode,
    String? nationalId,
    String? description,
    int? creditLimit,
    double defaultDiscountPercent = 0,
  }) async {
    _denyViewer();
    if (name.trim().isEmpty) {
      throw FinanceValidationException('نام شخص را وارد کنید.');
    }
    final error = _validate(
      phone: phone,
      mobile: mobile,
      nationalId: nationalId,
      economicCode: economicCode,
    );
    if (error != null) throw FinanceValidationException(error);
    await _db.into(_db.persons).insert(PersonsCompanion(
          id: Value(_uuid.v4()),
          name: Value(name.trim()),
          personType: Value(type.code),
          phone: phone == null ? const Value.absent() : Value(phone.trim()),
          mobile: mobile == null ? const Value.absent() : Value(mobile.trim()),
          address:
              address == null ? const Value.absent() : Value(address.trim()),
          economicCode: economicCode == null
              ? const Value.absent()
              : Value(economicCode.trim()),
          nationalId: nationalId == null
              ? const Value.absent()
              : Value(nationalId.trim()),
          description: description == null
              ? const Value.absent()
              : Value(description.trim()),
          creditLimit:
              creditLimit == null ? const Value.absent() : Value(creditLimit),
          defaultDiscountPercent: Value(defaultDiscountPercent),
          isActive: const Value(true),
          createdAt: Value(DateTime.now()),
        ));
  }

  Future<void> update(
    String id, {
    required String name,
    required PersonType type,
    String? phone,
    String? mobile,
    String? address,
    String? economicCode,
    String? nationalId,
    String? description,
    int? creditLimit,
    double defaultDiscountPercent = 0,
  }) async {
    _denyViewer();
    if (name.trim().isEmpty) {
      throw FinanceValidationException('نام شخص را وارد کنید.');
    }
    final error = _validate(
      phone: phone,
      mobile: mobile,
      nationalId: nationalId,
      economicCode: economicCode,
    );
    if (error != null) throw FinanceValidationException(error);
    await (_db.update(_db.persons)..where((p) => p.id.equals(id))).write(
      PersonsCompanion(
        name: Value(name.trim()),
        personType: Value(type.code),
        phone: phone == null ? const Value.absent() : Value(phone.trim()),
        mobile: mobile == null ? const Value.absent() : Value(mobile.trim()),
        address: address == null ? const Value.absent() : Value(address.trim()),
        economicCode: economicCode == null
            ? const Value.absent()
            : Value(economicCode.trim()),
        nationalId: nationalId == null
            ? const Value.absent()
            : Value(nationalId.trim()),
        description: description == null
            ? const Value.absent()
            : Value(description.trim()),
        creditLimit:
            creditLimit == null ? const Value.absent() : Value(creditLimit),
        defaultDiscountPercent: Value(defaultDiscountPercent),
      ),
    );
  }

  Future<void> setActive(String id, bool active) async {
    _denyViewer();
    await (_db.update(_db.persons)..where((p) => p.id.equals(id)))
        .write(PersonsCompanion(isActive: Value(active)));
  }

  // ── مانده هر شخص از روی اسناد (خطوط متصل به شخص) ──
  // مثبت: بدهکار (به ما بدهی دارد) — منفی: بستانکار (ما بدهکاریم)
  Stream<List<PersonBalance>> watchBalances() {
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.select(_db.persons).join([
      leftOuterJoin(_db.journalLines,
          _db.journalLines.personId.equalsExp(_db.persons.id)),
    ])
      ..groupBy([_db.persons.id]);
    return query.watch().map((rows) {
      final result = rows.map((row) {
        final person = row.readTable(_db.persons);
        final balance =
            ((row.read(debitSum) ?? 0) - (row.read(creditSum) ?? 0)).toInt();
        return PersonBalance(person: person, balance: balance);
      }).toList();
      result.sort((a, b) => a.person.name.compareTo(b.person.name));
      return result;
    });
  }

  Future<int> balance(String personId) async {
    final debitSum = _db.journalLines.debit.sum();
    final creditSum = _db.journalLines.credit.sum();
    final query = _db.selectOnly(_db.journalLines)
      ..addColumns([debitSum, creditSum])
      ..where(_db.journalLines.personId.equals(personId));
    final row = await query.getSingle();
    return (row.read(debitSum) ?? 0) - (row.read(creditSum) ?? 0);
  }

  // ── گردش حساب شخص (خطوط سندهای متصل به شخص) ──
  Stream<List<PersonLedgerRow>> watchLedger(String personId) {
    final query = _db.select(_db.journalLines).join([
      innerJoin(_db.journalEntries,
          _db.journalEntries.id.equalsExp(_db.journalLines.entryId)),
      innerJoin(
          _db.accounts, _db.accounts.id.equalsExp(_db.journalLines.accountId)),
    ])
      ..where(_db.journalLines.personId.equals(personId))
      ..orderBy([OrderingTerm.desc(_db.journalEntries.entryDate)]);
    return query.watch().map((rows) => rows.map((row) {
          final line = row.readTable(_db.journalLines);
          final entry = row.readTable(_db.journalEntries);
          final account = row.readTable(_db.accounts);
          return PersonLedgerRow(
            entryDate: entry.entryDate,
            accountName: account.name,
            debit: line.debit,
            credit: line.credit,
            description: line.lineDescription ?? entry.description,
          );
        }).toList());
  }
}
