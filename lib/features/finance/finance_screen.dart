import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';

/// هاب مالی (مرحله ۳): حساب‌های واقعی، دریافت/پرداخت، درآمد/هزینه،
/// اشخاص، بدهکاران/بستانکاران، چک‌ها و گزارش‌ها
class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balances = ref.watch(financialAccountsWithBalancesProvider).valueOrNull ??
        const <FinancialAccountWithBalance>[];
    final activeBalances =
        balances.where((b) => b.account.isActive).toList();
    final personBalances = ref.watch(personBalancesProvider).valueOrNull ??
        const <PersonBalance>[];
    final receivables = personBalances.fold<int>(
        0, (sum, b) => b.balance > 0 ? sum + b.balance : sum);
    final payables = personBalances.fold<int>(
        0, (sum, b) => b.balance < 0 ? sum - b.balance : sum);
    final totalCash = activeBalances.fold<int>(0, (sum, b) => sum + b.balance);
    final negativeAllowed =
        ref.watch(negativeBalanceAllowedProvider).valueOrNull ?? false;
    final dueChecks = ref.watch(dueChecksProvider).valueOrNull ?? const <Check>[];

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('مالی'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // ── آمار کلی (واقعی از اسناد) ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: StatTile(
                  title: 'موجودی نقد و بانک',
                  value: formatMoney(totalCash, withUnit: false) + ' تومان',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  title: 'طلب از اشخاص',
                  value: formatMoney(receivables, withUnit: false) + ' تومان',
                  valueColor: AppColors.emeraldDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  title: 'بدهی به اشخاص',
                  value: formatMoney(payables, withUnit: false) + ' تومان',
                  valueColor: AppColors.warning,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── عملیات سریع ──
          Row(
            children: [
              Expanded(
                child: _action(context,
                    icon: Icons.call_received_rounded,
                    label: 'دریافت',
                    route: '/finance/receipt',
                    filled: true),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _action(context,
                    icon: Icons.call_made_rounded,
                    label: 'پرداخت',
                    route: '/finance/payment'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _action(context,
                    icon: Icons.swap_horiz_rounded,
                    label: 'انتقال وجه',
                    route: '/finance/transfer'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _action(context,
                    icon: Icons.trending_up_rounded,
                    label: 'درآمد',
                    route: '/finance/income'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _action(context,
                    icon: Icons.trending_down_rounded,
                    label: 'هزینه',
                    route: '/finance/expense'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── حساب‌های من ──
          SectionCard(
            title: 'حساب‌های من',
            subtitle: 'موجودی از اسناد حسابداری محاسبه می‌شود',
            trailing: TextButton(
              onPressed: () => context.push('/finance/accounts'),
              child: const Text('همه', style: TextStyle(fontSize: 11.5)),
            ),
            child: activeBalances.isEmpty
                ? Column(
                    children: [
                      const Text(
                        'هنوز حساب مالی ثبت نشده است.',
                        style: TextStyle(
                            fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => context.push('/finance/accounts/new'),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('افزودن صندوق / حساب بانکی'),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      for (final item in activeBalances.take(3))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                FinancialAccountTypeX.fromCode(
                                        item.account.accountType)
                                    .icon,
                                size: 18,
                                color: AppColors.navy,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.account.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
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
          const SizedBox(height: 16),

          // ── بخش‌های مالی ──
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                _link(context, Icons.people_alt_rounded, 'اشخاص',
                    '/finance/persons'),
                const Divider(height: 1, indent: 56),
                _link(context, Icons.balance_rounded, 'بدهکاران و بستانکاران',
                    '/finance/debts'),
                const Divider(height: 1, indent: 56),
                _link(
                    context,
                    Icons.receipt_long_rounded,
                    dueChecks.isEmpty
                        ? 'چک‌ها'
                        : 'چک‌ها (${toFa(dueChecks.length.toString())} سررسید نزدیک)',
                    '/finance/checks'),
                const Divider(height: 1, indent: 56),
                _link(context, Icons.query_stats_rounded, 'گزارش‌های مالی',
                    '/finance/reports'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── تنظیم مانده منفی ──
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: SwitchListTile(
              value: negativeAllowed,
              onChanged: (value) => ref
                  .read(negativeBalanceAllowedProvider.notifier)
                  .setAllowed(value),
              title: const Text(
                'اجازه مانده منفی صندوق/بانک',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'به‌صورت آگاهانه اجازه پرداخت بیشتر از موجودی را می‌دهد.',
                style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
              ),
              activeColor: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String route,
    bool filled = false,
  }) {
    if (filled) {
      return FilledButton.icon(
        onPressed: () => context.push(route),
        icon: Icon(icon, size: 17),
        label: Text(label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
      );
    }
    return OutlinedButton.icon(
      onPressed: () => context.push(route),
      icon: Icon(icon, size: 17),
      label: Text(label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
    );
  }

  Widget _link(BuildContext context, IconData icon, String label, String route) {
    return ListTile(
      onTap: () => context.push(route),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.infoSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: AppColors.navy),
      ),
      title: Text(label,
          style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary)),
      trailing: const Icon(Icons.chevron_left_rounded,
          size: 20, color: AppColors.textSecondary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
