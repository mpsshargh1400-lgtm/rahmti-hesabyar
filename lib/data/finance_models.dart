import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import 'database/app_database.dart';

export 'database/app_database.dart';

// ─────────────────────────────────────────────────────────────
// انواع حسابداری و برچسب‌های فارسی (مرحله ۳)
// ─────────────────────────────────────────────────────────────
enum AccountType { asset, liability, equity, income, expense }

extension AccountTypeX on AccountType {
  String get code => switch (this) {
        AccountType.asset => 'asset',
        AccountType.liability => 'liability',
        AccountType.equity => 'equity',
        AccountType.income => 'income',
        AccountType.expense => 'expense',
      };

  String get label => switch (this) {
        AccountType.asset => 'دارایی',
        AccountType.liability => 'بدهی',
        AccountType.equity => 'سرمایه',
        AccountType.income => 'درآمد',
        AccountType.expense => 'هزینه',
      };

  static AccountType fromCode(String code) => switch (code) {
        'asset' => AccountType.asset,
        'liability' => AccountType.liability,
        'equity' => AccountType.equity,
        'income' => AccountType.income,
        'expense' => AccountType.expense,
        _ => AccountType.asset,
      };
}

enum JournalStatus { draft, finalized }

extension JournalStatusX on JournalStatus {
  String get code => this == JournalStatus.draft ? 'draft' : 'finalized';
  String get label => this == JournalStatus.draft ? 'پیش‌نویس' : 'قطعی';
}

enum PersonType { customer, supplier, both, other }

extension PersonTypeX on PersonType {
  String get code => switch (this) {
        PersonType.customer => 'customer',
        PersonType.supplier => 'supplier',
        PersonType.both => 'both',
        PersonType.other => 'other',
      };

  String get label => switch (this) {
        PersonType.customer => 'مشتری',
        PersonType.supplier => 'تأمین‌کننده',
        PersonType.both => 'مشتری و تأمین‌کننده',
        PersonType.other => 'سایر',
      };

  static PersonType fromCode(String code) => switch (code) {
        'customer' => PersonType.customer,
        'supplier' => PersonType.supplier,
        'both' => PersonType.both,
        'other' => PersonType.other,
        _ => PersonType.other,
      };
}

enum FinancialAccountType { cash, bank, card, other }

extension FinancialAccountTypeX on FinancialAccountType {
  String get code => switch (this) {
        FinancialAccountType.cash => 'cash',
        FinancialAccountType.bank => 'bank',
        FinancialAccountType.card => 'card',
        FinancialAccountType.other => 'other',
      };

  String get label => switch (this) {
        FinancialAccountType.cash => 'صندوق نقدی',
        FinancialAccountType.bank => 'حساب بانکی',
        FinancialAccountType.card => 'کارت بانکی',
        FinancialAccountType.other => 'سایر',
      };

  IconData get icon => switch (this) {
        FinancialAccountType.cash => Icons.savings_rounded,
        FinancialAccountType.bank => Icons.account_balance_rounded,
        FinancialAccountType.card => Icons.credit_card_rounded,
        FinancialAccountType.other => Icons.wallet_rounded,
      };

  static FinancialAccountType fromCode(String code) => switch (code) {
        'cash' => FinancialAccountType.cash,
        'bank' => FinancialAccountType.bank,
        'card' => FinancialAccountType.card,
        _ => FinancialAccountType.other,
      };
}

enum FinanceTransactionType {
  receipt,
  payment,
  transfer,
  income,
  expense,
  debt,
  claim,
}

extension FinanceTransactionTypeX on FinanceTransactionType {
  String get code => switch (this) {
        FinanceTransactionType.receipt => 'receipt',
        FinanceTransactionType.payment => 'payment',
        FinanceTransactionType.transfer => 'transfer',
        FinanceTransactionType.income => 'income',
        FinanceTransactionType.expense => 'expense',
        FinanceTransactionType.debt => 'debt',
        FinanceTransactionType.claim => 'claim',
      };

  String get label => switch (this) {
        FinanceTransactionType.receipt => 'دریافت',
        FinanceTransactionType.payment => 'پرداخت',
        FinanceTransactionType.transfer => 'انتقال وجه',
        FinanceTransactionType.income => 'درآمد',
        FinanceTransactionType.expense => 'هزینه',
        FinanceTransactionType.debt => 'بدهی',
        FinanceTransactionType.claim => 'طلب',
      };

  static FinanceTransactionType fromCode(String code) => switch (code) {
        'receipt' => FinanceTransactionType.receipt,
        'payment' => FinanceTransactionType.payment,
        'transfer' => FinanceTransactionType.transfer,
        'income' => FinanceTransactionType.income,
        'expense' => FinanceTransactionType.expense,
        'debt' => FinanceTransactionType.debt,
        'claim' => FinanceTransactionType.claim,
        _ => FinanceTransactionType.receipt,
      };
}

enum PaymentMethod { cash, pos, cardToCard, bankTransfer, cheque, other }

extension PaymentMethodX on PaymentMethod {
  String get code => switch (this) {
        PaymentMethod.cash => 'cash',
        PaymentMethod.pos => 'pos',
        PaymentMethod.cardToCard => 'cardToCard',
        PaymentMethod.bankTransfer => 'bankTransfer',
        PaymentMethod.cheque => 'cheque',
        PaymentMethod.other => 'other',
      };

  String get label => switch (this) {
        PaymentMethod.cash => 'نقدی',
        PaymentMethod.pos => 'کارت‌خوان',
        PaymentMethod.cardToCard => 'کارت به کارت',
        PaymentMethod.bankTransfer => 'واریز بانکی',
        PaymentMethod.cheque => 'چک',
        PaymentMethod.other => 'سایر',
      };

  static PaymentMethod fromCode(String code) => switch (code) {
        'cash' => PaymentMethod.cash,
        'pos' => PaymentMethod.pos,
        'cardToCard' => PaymentMethod.cardToCard,
        'bankTransfer' => PaymentMethod.bankTransfer,
        'cheque' => PaymentMethod.cheque,
        _ => PaymentMethod.other,
      };
}

enum CheckKind { received, paid }

extension CheckKindX on CheckKind {
  String get code => this == CheckKind.received ? 'received' : 'paid';
  String get label => this == CheckKind.received ? 'چک دریافتی' : 'چک پرداختی';

  static CheckKind fromCode(String code) =>
      code == 'received' ? CheckKind.received : CheckKind.paid;
}

enum CheckStatus { received, paid, pending, cleared, bounced, cancelled }

extension CheckStatusX on CheckStatus {
  String get code => switch (this) {
        CheckStatus.received => 'received',
        CheckStatus.paid => 'paid',
        CheckStatus.pending => 'pending',
        CheckStatus.cleared => 'cleared',
        CheckStatus.bounced => 'bounced',
        CheckStatus.cancelled => 'cancelled',
      };

  String get label => switch (this) {
        CheckStatus.received => 'دریافت‌شده',
        CheckStatus.paid => 'پرداخت‌شده',
        CheckStatus.pending => 'در انتظار وصول',
        CheckStatus.cleared => 'وصول‌شده',
        CheckStatus.bounced => 'برگشتی',
        CheckStatus.cancelled => 'باطل‌شده',
      };

  bool get isFinal =>
      this == CheckStatus.cleared ||
      this == CheckStatus.bounced ||
      this == CheckStatus.cancelled;

  static CheckStatus fromCode(String code) => switch (code) {
        'received' => CheckStatus.received,
        'paid' => CheckStatus.paid,
        'pending' => CheckStatus.pending,
        'cleared' => CheckStatus.cleared,
        'bounced' => CheckStatus.bounced,
        'cancelled' => CheckStatus.cancelled,
        _ => CheckStatus.pending,
      };
}

// ─────────────────────────────────────────────────────────────
// مدل‌های نمایشی
// ─────────────────────────────────────────────────────────────
/// حساب مالی (صندوق/بانک) همراه با موجودی محاسبه‌شده از اسناد
class FinancialAccountWithBalance {
  const FinancialAccountWithBalance({
    required this.account,
    required this.balance,
  });

  final FinancialAccount account;
  final int balance;
}

/// مانده حساب یک شخص از روی اسناد
/// مثبت = شخص بدهکار است (به ما بدهی دارد)
/// منفی = شخص بستانکار است (ما بدهکاریم)
class PersonBalance {
  const PersonBalance({required this.person, required this.balance});

  final Person person;
  final int balance;

  bool get isDebtor => balance > 0;
  bool get isCreditor => balance < 0;
}

/// یک سطر گردش حساب شخص
class PersonLedgerRow {
  const PersonLedgerRow({
    required this.entryDate,
    required this.accountName,
    required this.debit,
    required this.credit,
    this.description,
  });

  final DateTime entryDate;
  final String accountName;
  final int debit;
  final int credit;
  final String? description;
}

/// سطر تراز آزمایشی
class TrialBalanceRow {
  const TrialBalanceRow({
    required this.account,
    required this.debitSum,
    required this.creditSum,
  });

  final Account account;
  final int debitSum;
  final int creditSum;

  int get balanceDebit {
    final d = debitSum - creditSum;
    return d > 0 ? d : 0;
  }

  int get balanceCredit {
    final c = creditSum - debitSum;
    return c > 0 ? c : 0;
  }
}

/// جمع درآمد/هزینه یک بازه
class IncomeExpenseTotals {
  const IncomeExpenseTotals({required this.income, required this.expense});

  final int income;
  final int expense;

  int get net => income - expense;
}

/// مقایسه ماهانه درآمد و هزینه
class MonthlyIncomeExpense {
  const MonthlyIncomeExpense({
    required this.monthLabel,
    required this.income,
    required this.expense,
  });

  final String monthLabel;
  final int income;
  final int expense;

  int get net => income - expense;
}

// ─────────────────────────────────────────────────────────────
// خطاها با پیام فارسی
// ─────────────────────────────────────────────────────────────
class FinanceValidationException implements Exception {
  FinanceValidationException(this.message);

  final String message;
}

class UnbalancedEntryException implements Exception {
  UnbalancedEntryException(this.message);

  final String message;
}
