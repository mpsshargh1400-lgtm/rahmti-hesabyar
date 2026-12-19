import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';

/// گزارش‌های مالی — همه از اسناد معتبر محاسبه می‌شوند.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

enum _ReportSection {
  incomeExpense,
  receiptPayment,
  persons,
  cashBank,
  trialBalance,
  profitLoss,
}

enum _ReportRange { thisMonth, thisYear, all }

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _ReportSection _section = _ReportSection.incomeExpense;
  _ReportRange _range = _ReportRange.thisMonth;
  late Future<IncomeExpenseTotals> _ieFuture;

  @override
  void initState() {
    super.initState();
    _ieFuture = _loadTotals();
  }

  Future<IncomeExpenseTotals> _loadTotals() {
    final now = DateTime.now();
    final range = _rangeDates(_range, now);
    return ref
        .read(accountingRepositoryProvider)
        .incomeExpenseTotals(from: range.$1, to: range.$2);
  }

  (DateTime, DateTime) _rangeDates(_ReportRange range, DateTime now) {
    switch (range) {
      case _ReportRange.thisMonth:
        return (DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 1));
      case _ReportRange.thisYear:
        return (DateTime(now.year, 1, 1), DateTime(now.year + 1, 1, 1));
      case _ReportRange.all:
        return (DateTime(2000), DateTime(now.year + 1, 1, 1));
    }
  }

  String _rangeLabel(_ReportRange range) => switch (range) {
        _ReportRange.thisMonth => 'این ماه',
        _ReportRange.thisYear => 'امسال',
        _ReportRange.all => 'همه',
      };

  @override
  Widget build(BuildContext context) {
    final balances = ref.watch(financialAccountsWithBalancesProvider).valueOrNull ??
        const <FinancialAccountWithBalance>[];
    final personBalances = ref.watch(personBalancesProvider).valueOrNull ??
        const <PersonBalance>[];

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('گزارش‌های مالی'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                for (final section in _ReportSection.values)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(_sectionLabel(section)),
                      selected: _section == section,
                      showCheckmark: false,
                      selectedColor: AppColors.navy,
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _section == section
                            ? Colors.white
                            : AppColors.textSecondary,
                      ),
                      onSelected: (_) => setState(() {
                        _section = section;
                        if (section == _ReportSection.incomeExpense ||
                            section == _ReportSection.profitLoss) {
                          _ieFuture = _loadTotals();
                        }
                      }),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: _buildSection(balances, personBalances),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSection(
    List<FinancialAccountWithBalance> balances,
    List<PersonBalance> personBalances,
  ) {
    switch (_section) {
      case _ReportSection.incomeExpense:
        return _incomeExpenseSection();
      case _ReportSection.receiptPayment:
        return _receiptPaymentSection();
      case _ReportSection.persons:
        return _personsSection(personBalances);
      case _ReportSection.cashBank:
        return _cashBankSection(balances);
      case _ReportSection.trialBalance:
        return _trialBalanceSection();
      case _ReportSection.profitLoss:
        return _profitLossSection();
    }
  }

  // ── درآمد و هزینه ──
  List<Widget> _incomeExpenseSection() {
    return [
      _rangeChips(),
      const SizedBox(height: 12),
      FutureBuilder<IncomeExpenseTotals>(
        future: _ieFuture,
        builder: (context, snapshot) {
          final totals = snapshot.data;
          if (totals == null) {
            return const Center(
                child: CircularProgressIndicator(strokeWidth: 2));
          }
          return SectionCard(
            title: 'درآمد و هزینه',
            subtitle: 'بر اساس اسناد ثبت‌شده در بازه انتخابی',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _kv('مجموع درآمد', formatMoney(totals.income), AppColors.emeraldDark),
                _kv('مجموع هزینه', formatMoney(totals.expense), AppColors.warning),
                _kv('خالص درآمد', formatMoney(totals.net), AppColors.navy),
              ],
            ),
          );
        },
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'مقایسه ماهانه',
        subtitle: 'شش ماه گذشته',
        child: _monthlyList(),
      ),
    ];
  }

  Widget _monthlyList() {
    final repo = ref.read(accountingRepositoryProvider);
    return FutureBuilder<List<MonthlyIncomeExpense>>(
      future: repo.monthlyIncomeExpense(6),
      builder: (context, snapshot) {
        final rows = snapshot.data ?? const <MonthlyIncomeExpense>[];
        if (rows.isEmpty) {
          return const Text(
            'داده‌ای برای نمایش وجود ندارد.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          );
        }
        return Column(
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(row.monthLabel,
                          style: const TextStyle(
                              fontSize: 11.5, color: AppColors.textSecondary)),
                    ),
                    Expanded(
                      child: Text(
                          'درآمد: ${formatMoney(row.income, withUnit: false)}',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.emeraldDark)),
                    ),
                    Text('هزینه: ${formatMoney(row.expense, withUnit: false)}',
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.warning)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  // ── دریافت و پرداخت ──
  List<Widget> _receiptPaymentSection() {
    final rows = ref.watch(typeMethodTotalsProvider).valueOrNull ??
        const <(String, String, int)>[];
    return [
      SectionCard(
        title: 'دریافت و پرداخت',
        subtitle: 'تفکیک بر اساس روش',
        child: rows.isEmpty
            ? const Text(
                'دریافت یا پرداختی ثبت نشده است.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              )
            : Column(
                children: [
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Text(
                            row.$1 == 'receipt' ? 'دریافت' : 'پرداخت',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: row.$1 == 'receipt'
                                  ? AppColors.emeraldDark
                                  : AppColors.warning,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              row.$2 == ''
                                  ? '—'
                                  : PaymentMethodX.fromCode(row.$2).label,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary),
                            ),
                          ),
                          Text(
                            formatMoney(row.$3),
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    ];
  }

  // ── اشخاص ──
  List<Widget> _personsSection(List<PersonBalance> balances) {
    final debtors = balances.where((b) => b.balance > 0).toList();
    final creditors = balances.where((b) => b.balance < 0).toList();
    return [
      SectionCard(
        title: 'بدهکاران',
        subtitle: 'به ما بدهکارند',
        child: _personRows(debtors, AppColors.warning),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'بستانکاران',
        subtitle: 'ما به آن‌ها بدهکاریم',
        child: _personRows(creditors, AppColors.emeraldDark),
      ),
    ];
  }

  Widget _personRows(List<PersonBalance> rows, Color color) {
    if (rows.isEmpty) {
      return const Text(
        'موردی وجود ندارد.',
        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
      );
    }
    return Column(
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    row.person.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textPrimary),
                  ),
                ),
                Text(
                  formatMoney(row.balance.abs()),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: color),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ── صندوق و بانک ──
  List<Widget> _cashBankSection(List<FinancialAccountWithBalance> balances) {
    return [
      SectionCard(
        title: 'موجودی صندوق و بانک',
        child: Column(
          children: [
            for (final item in balances)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.account.name,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textPrimary),
                      ),
                    ),
                    Text(
                      formatMoney(item.balance),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  // ── تراز آزمایشی ──
  List<Widget> _trialBalanceSection() {
    final rows = ref.watch(trialBalanceProvider).valueOrNull ??
        const <TrialBalanceRow>[];
    final activeRows =
        rows.where((r) => r.debitSum != 0 || r.creditSum != 0).toList();
    return [
      SectionCard(
        title: 'تراز آزمایشی',
        subtitle: 'حساب‌های دارای گردش',
        child: activeRows.isEmpty
            ? const Text(
                'سندی ثبت نشده است.',
                style:
                    TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              )
            : Column(
                children: [
                  for (final row in activeRows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Text(
                            toFa(row.account.code),
                            style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              row.account.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textPrimary),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'بدهکار ${formatMoney(row.balanceDebit, withUnit: false)} / بستانکار ${formatMoney(row.balanceCredit, withUnit: false)}',
                            style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    ];
  }

  // ── سود و زیان ──
  List<Widget> _profitLossSection() {
    return [
      _rangeChips(),
      const SizedBox(height: 12),
      FutureBuilder<IncomeExpenseTotals>(
        future: _ieFuture,
        builder: (context, snapshot) {
          final totals = snapshot.data;
          if (totals == null) {
            return const Center(
                child: CircularProgressIndicator(strokeWidth: 2));
          }
          return SectionCard(
            title: 'سود و زیان',
            subtitle: 'بر اساس درآمدها و هزینه‌های ثبت‌شده',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _kv('درآمدها', formatMoney(totals.income), AppColors.emeraldDark),
                _kv('هزینه‌ها', formatMoney(totals.expense), AppColors.warning),
                _kv(
                  totals.net >= 0 ? 'سود خالص' : 'زیان خالص',
                  formatMoney(totals.net),
                  totals.net >= 0 ? AppColors.navy : AppColors.warning,
                ),
              ],
            ),
          );
        },
      ),
      const SizedBox(height: 12),
      const Text(
        'تا پیاده‌سازی ماژول فروش و خرید، سود ناخالص واقعی کالاها قابل محاسبه نیست.',
        style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
      ),
    ];
  }

  Widget _rangeChips() {
    return Row(
      children: [
        for (final range in _ReportRange.values) ...[
          Expanded(
            child: ChoiceChip(
              label: Text(_rangeLabel(range)),
              selected: _range == range,
              showCheckmark: false,
              selectedColor: AppColors.infoSoft,
              labelStyle: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _range == range ? AppColors.navy : AppColors.textSecondary,
              ),
              onSelected: (_) => setState(() {
                _range = range;
                _ieFuture = _loadTotals();
              }),
            ),
          ),
          if (range != _ReportRange.all) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _kv(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color)),
        ],
      ),
    );
  }

  String _sectionLabel(_ReportSection section) => switch (section) {
        _ReportSection.incomeExpense => 'درآمد و هزینه',
        _ReportSection.receiptPayment => 'دریافت و پرداخت',
        _ReportSection.persons => 'اشخاص',
        _ReportSection.cashBank => 'صندوق و بانک',
        _ReportSection.trialBalance => 'تراز آزمایشی',
        _ReportSection.profitLoss => 'سود و زیان',
      };
}
