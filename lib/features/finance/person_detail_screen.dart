import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';

/// جزئیات شخص: اطلاعات، مانده حساب، گردش و تاریخچه دریافت/پرداخت
class PersonDetailScreen extends ConsumerWidget {
  const PersonDetailScreen({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final persons = ref.watch(personsProvider).valueOrNull ?? const <Person>[];
    final matches = persons.where((p) => p.id == personId).toList();
    if (matches.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('جزئیات شخص'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final person = matches.first;
    final balances =
        ref.watch(personBalancesProvider).valueOrNull ?? const <PersonBalance>[];
    final balanceMatches = balances.where((b) => b.person.id == personId).toList();
    final balance = balanceMatches.isEmpty ? 0 : balanceMatches.first.balance;
    final type = PersonTypeX.fromCode(person.personType);
    final ledgerAsync = ref.watch(personLedgerFamily(personId));
    final transactionsAsync = ref.watch(personTransactionsFamily(personId));

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text(person.name),
        actions: [
          IconButton(
            tooltip: 'ویرایش',
            icon: const Icon(Icons.edit_rounded, size: 20),
            onPressed: () => context.push('/finance/persons/$personId/edit'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type.label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  balance == 0
                      ? 'تسویه‌شده'
                      : (balance > 0
                          ? 'بدهکار: ${formatMoney(balance)}'
                          : 'بستانکار: ${formatMoney(-balance)}'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: balance > 0
                        ? AppColors.warning
                        : balance < 0
                            ? AppColors.emeraldDark
                            : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'مانده از روی اسناد حسابداری محاسبه می‌شود.',
                  style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            context.push('/finance/receipt?person=$personId'),
                        icon: const Icon(Icons.call_received_rounded, size: 16),
                        label: const Text('دریافت',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            context.push('/finance/payment?person=$personId'),
                        icon: const Icon(Icons.call_made_rounded, size: 16),
                        label: const Text('پرداخت',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                      ),
                    ),
                  ],
                ),
                if (person.phone != null ||
                    person.mobile != null ||
                    person.address != null) ...[
                  const Divider(height: 24),
                  _infoRow('تماس', person.phone ?? person.mobile ?? '—'),
                  if (person.mobile != null) _infoRow('همراه', toFa(person.mobile!)),
                  if (person.address != null) _infoRow('آدرس', person.address!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'گردش حساب (از اسناد)',
            child: _buildLedger(ledgerAsync),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'تاریخچه دریافت و پرداخت',
            child: _buildTransactions(transactionsAsync),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 11.5, color: AppColors.textSecondary)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLedger(AsyncValue<List<PersonLedgerRow>> async) {
    final rows = async.valueOrNull ?? const <PersonLedgerRow>[];
    if (async.isLoading && rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (rows.isEmpty) {
      return const Text(
        'گردشی ثبت نشده است.',
        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 16),
          _ledgerTile(rows[i]),
        ],
      ],
    );
  }

  Widget _ledgerTile(PersonLedgerRow row) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.accountName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    formatJalaliDateTime(row.entryDate),
                    if (row.description != null) row.description!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (row.debit > 0)
                Text(
                    'بدهکار: ${formatMoney(row.debit, withUnit: false)}',
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy)),
              if (row.credit > 0)
                Text(
                    'بستانکار: ${formatMoney(row.credit, withUnit: false)}',
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emeraldDark)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransactions(AsyncValue<List<FinancialTransaction>> async) {
    final rows = async.valueOrNull ?? const <FinancialTransaction>[];
    if (async.isLoading && rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (rows.isEmpty) {
      return const Text(
        'دریافت یا پرداختی ثبت نشده است.',
        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 16),
          _transactionTile(rows[i]),
        ],
      ],
    );
  }

  Widget _transactionTile(FinancialTransaction transaction) {
    final type = FinanceTransactionTypeX.fromCode(transaction.transactionType);
    final method = transaction.method == null
        ? null
        : PaymentMethodX.fromCode(transaction.method!);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type.label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    formatJalaliDateTime(transaction.transactionDate),
                    if (method != null) method.label,
                    if (transaction.trackingNumber != null)
                      'پیگیری: ${toFa(transaction.trackingNumber!)}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatMoney(transaction.amount),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
