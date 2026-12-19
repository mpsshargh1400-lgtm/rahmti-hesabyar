import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/dashboard_header.dart';
import '../../core/widgets/finance_card.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_providers.dart';
import '../../data/repositories/business_reports_repository.dart';
import '../../data/repositories/sales_repository.dart';
import 'widgets/alerts_list.dart';
import 'widgets/inventory_summary.dart';
import 'widgets/recent_activities.dart';
import 'widgets/sales_chart.dart';

/// داشبورد مدیریتی (بند ۱۴): همه کارت‌ها و نمودارها از داده واقعی
/// فاکتورها، انبار و اسناد حسابداری محاسبه می‌شوند؛ بدون داده خالی وضعیت
/// خالی نمایش داده می‌شود.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inventoryStats = ref.watch(inventoryStatsProvider);
    final cashTotal = ref.watch(cashTotalProvider);
    final receivables = ref.watch(receivablesTotalProvider);
    final payables = ref.watch(payablesTotalProvider);
    final todaySales = ref.watch(todaySalesStatsProvider).valueOrNull ??
        const SalesTodayStats();
    final monthSales = ref.watch(monthSalesStatsProvider).valueOrNull ??
        const SalesTodayStats();
    final monthPurchases = ref.watch(monthPurchasesProvider).valueOrNull ??
        const SalesTodayStats();
    final openOrders = ref.watch(openOrdersCountProvider).valueOrNull ?? 0;
    final unsettled = ref.watch(unsettledCombinedProvider);

    final cards = <Widget>[
      FinanceCard(
        title: 'موجودی نقد و بانک',
        value: cashTotal,
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.navy,
        softColor: AppColors.infoSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'فروش امروز',
        value: todaySales.totalSales,
        icon: Icons.point_of_sale_rounded,
        color: AppColors.emeraldDark,
        softColor: AppColors.successSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'فروش ماه جاری',
        value: monthSales.totalSales,
        icon: Icons.storefront_rounded,
        color: AppColors.emeraldDark,
        softColor: AppColors.successSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'خرید ماه جاری',
        value: monthPurchases.totalSales,
        icon: Icons.local_shipping_rounded,
        color: AppColors.navy,
        softColor: AppColors.infoSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'سود ناخالص ماه جاری',
        value: monthSales.profit,
        icon: Icons.trending_up_rounded,
        color: AppColors.emeraldDark,
        softColor: AppColors.successSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'مطالبات مشتریان',
        value: receivables,
        icon: Icons.people_alt_rounded,
        color: AppColors.navy,
        softColor: AppColors.infoSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'بدهی تأمین‌کنندگان',
        value: payables,
        icon: Icons.local_atm_rounded,
        color: AppColors.warning,
        softColor: AppColors.warningSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'ارزش موجودی انبار',
        value: inventoryStats.totalValue,
        icon: Icons.inventory_2_rounded,
        color: AppColors.navy,
        softColor: AppColors.infoSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'سفارش‌های باز',
        value: openOrders,
        isCount: true,
        icon: Icons.assignment_rounded,
        color: AppColors.navy,
        softColor: AppColors.infoSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
      FinanceCard(
        title: 'فاکتورهای تسویه‌نشده',
        value: unsettled,
        isCount: true,
        icon: Icons.receipt_long_rounded,
        color: AppColors.warning,
        softColor: AppColors.warningSoft,
        badge: 'واقعی',
        badgeReal: true,
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          const DashboardHeader(),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'وضعیت کسب‌وکار',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, left: 16, right: 16),
            child: Text(
              'همه کارت‌ها از فاکتورها، انبار و اسناد واقعی حسابداری محاسبه می‌شوند.',
              style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth > 620 ? 3 : 2;
                return GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.3,
                  padding: EdgeInsets.zero,
                  children: cards,
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: SalesChart(),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _TopProductsCard(),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: InventorySummary(),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: RecentActivities(),
          ),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: AlertsList(),
          ),
        ],
      ),
    );
  }
}

/// پرفروش‌ترین کالاهای ماه جاری — واقعی از ردیف فاکتورهای فروش
class _TopProductsCard extends ConsumerWidget {
  const _TopProductsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topAsync = ref.watch(topProductsMonthProvider);
    return SectionCard(
      title: 'پرفروش‌ترین کالاهای ماه',
      subtitle: 'از ردیف‌های واقعی فاکتورهای فروش',
      child: topAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => const Text(
          'گزارش در دسترس نیست.',
          style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        data: (rows) {
          if (rows.isEmpty) {
            return const Text(
              'در این ماه فروشی ثبت نشده است.',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            );
          }
          return Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(
                        toFa((i + 1).toString()),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          rows[i].productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatMoney(rows[i].sales),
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
          );
        },
      ),
    );
  }
}
