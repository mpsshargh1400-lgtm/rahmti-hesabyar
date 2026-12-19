import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/repositories/orders_repository.dart';
import '../../data/repositories/purchases_repository.dart';
import '../../data/repositories/sales_repository.dart';

/// مدیریت فاکتورها (بند ۶): فاکتور فروش، فاکتور خرید و سفارش‌ها/پیش‌فاکتورها
/// با جست‌وجو و فیلتر وضعیت؛ فاکتور قطعی حذف نمی‌شود و فقط با عملیات معکوس لغو می‌شود.
class InvoicesHubScreen extends ConsumerWidget {
  const InvoicesHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('فاکتورها'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'فروش'),
              Tab(text: 'خرید'),
              Tab(text: 'سفارش‌ها'),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'خرید جدید',
              onPressed: () => context.push('/purchases/new'),
              icon: const Icon(Icons.local_shipping_rounded),
            ),
            IconButton(
              tooltip: 'فروش جدید',
              onPressed: () => context.push('/sales/new'),
              icon: const Icon(Icons.point_of_sale_rounded),
            ),
          ],
        ),
        body: const TabBarView(
          children: [
            _SalesList(),
            _PurchasesList(),
            _OrdersTab(),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// فاکتورهای فروش
// ─────────────────────────────────────────────────────────────
class _SalesList extends ConsumerStatefulWidget {
  const _SalesList();

  @override
  ConsumerState<_SalesList> createState() => _SalesListState();
}

class _SalesListState extends ConsumerState<_SalesList> {
  String _query = '';
  SaleStatus? _status;

  @override
  Widget build(BuildContext context) {
    final invoices =
        ref.watch(invoicesProvider).valueOrNull ?? const <SaleInvoiceView>[];
    final queryDigits = enDigits(_query).trim();
    final filtered = invoices.where((view) {
      if (_status != null && view.status != _status) return false;
      if (queryDigits.isEmpty) return true;
      return view.customerName.contains(_query.trim()) ||
          view.invoice.invoiceNumber.toString().contains(queryDigits);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              hintText: 'جست‌وجو (شماره فاکتور یا نام مشتری)',
              prefixIcon:
                  Icon(Icons.search_rounded, color: AppColors.textSecondary),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            children: [
              for (final status in <SaleStatus?>[
                null,
                SaleStatus.paid,
                SaleStatus.partial,
                SaleStatus.unpaid,
                SaleStatus.cancelled,
              ])
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(status?.label ?? 'همه'),
                    selected: _status == status,
                    showCheckmark: false,
                    selectedColor: AppColors.navy,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color:
                          _status == status ? Colors.white : AppColors.textSecondary,
                    ),
                    onSelected: (_) => setState(() => _status = status),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.receipt_long_rounded,
                  title: 'فاکتوری پیدا نشد',
                  subtitle: 'فاکتور فروش جدیدی ثبت کنید یا فیلترها را تغییر دهید.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final view = filtered[index];
                    return _InvoiceRow(
                      title: 'فاکتور ${toFa(view.invoice.invoiceNumber.toString())}',
                      subtitle: view.customerName,
                      date: formatJalaliShort(view.invoice.invoiceDate),
                      amount: formatMoney(view.invoice.total),
                      badge: view.status.label,
                      badgeColor: _badgeColor(view.status),
                      badgeFg: _badgeFg(view.status),
                      remaining: view.remaining,
                      onTap: () =>
                          context.push('/sales/invoice/${view.invoice.id}'),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// فاکتورهای خرید
// ─────────────────────────────────────────────────────────────
class _PurchasesList extends ConsumerStatefulWidget {
  const _PurchasesList();

  @override
  ConsumerState<_PurchasesList> createState() => _PurchasesListState();
}

class _PurchasesListState extends ConsumerState<_PurchasesList> {
  String _query = '';
  SaleStatus? _status;

  @override
  Widget build(BuildContext context) {
    final purchases =
        ref.watch(purchasesProvider).valueOrNull ?? const <PurchaseView>[];
    final queryDigits = enDigits(_query).trim();
    final filtered = purchases.where((view) {
      if (_status != null && view.status != _status) return false;
      if (queryDigits.isEmpty) return true;
      return view.supplierName.contains(_query.trim()) ||
          view.purchase.invoiceNumber.toString().contains(queryDigits);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              hintText: 'جست‌وجو (شماره فاکتور یا نام تأمین‌کننده)',
              prefixIcon:
                  Icon(Icons.search_rounded, color: AppColors.textSecondary),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            children: [
              for (final status in <SaleStatus?>[
                null,
                SaleStatus.paid,
                SaleStatus.partial,
                SaleStatus.unpaid,
                SaleStatus.cancelled,
              ])
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(status?.label ?? 'همه'),
                    selected: _status == status,
                    showCheckmark: false,
                    selectedColor: AppColors.navy,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color:
                          _status == status ? Colors.white : AppColors.textSecondary,
                    ),
                    onSelected: (_) => setState(() => _status = status),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.local_shipping_rounded,
                  title: 'فاکتور خریدی پیدا نشد',
                  subtitle: 'خرید جدیدی ثبت کنید یا فیلترها را تغییر دهید.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final view = filtered[index];
                    return _InvoiceRow(
                      title: 'خرید ${toFa(view.purchase.invoiceNumber.toString())}',
                      subtitle: view.supplierName,
                      date: formatJalaliShort(view.purchase.purchaseDate),
                      amount: formatMoney(view.purchase.total),
                      badge: view.status.label,
                      badgeColor: _badgeColor(view.status),
                      badgeFg: _badgeFg(view.status),
                      remaining: view.remaining,
                      onTap: () =>
                          context.push('/purchases/invoice/${view.purchase.id}'),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// سفارش‌ها و پیش‌فاکتورها (لینک به صفحه سفارش‌ها)
// ─────────────────────────────────────────────────────────────
class _OrdersTab extends ConsumerWidget {
  const _OrdersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders =
        ref.watch(ordersProvider).valueOrNull ?? const <OrderDetailView>[];
    if (orders.isEmpty) {
      return const EmptyState(
        icon: Icons.assignment_rounded,
        title: 'سفارشی ثبت نشده است',
        subtitle: 'سفارش‌ها و پیش‌فاکتورها قبل از صدور فاکتور اینجا مدیریت می‌شوند.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: orders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final order = orders[index];
        final kindLabel = order.order.kind == 'proforma' ? 'پیش‌فاکتور' : 'سفارش';
        return _InvoiceRow(
          title: '$kindLabel ${toFa(order.order.orderNumber.toString())}',
          subtitle: order.personName,
          date: formatJalaliShort(order.order.orderDate),
          amount: formatMoney(order.total),
          badge: order.isConverted ? 'تبدیل‌شده به فاکتور' : order.status.label,
          badgeColor:
              order.isConverted ? AppColors.successSoft : AppColors.infoSoft,
          badgeFg: order.isConverted ? AppColors.emeraldDark : AppColors.navy,
          remaining: 0,
          onTap: () => context.push('/orders'),
        );
      },
    );
  }
}

Color _badgeColor(SaleStatus status) => switch (status) {
      SaleStatus.paid => AppColors.successSoft,
      SaleStatus.partial => AppColors.warningSoft,
      SaleStatus.unpaid => AppColors.infoSoft,
      SaleStatus.cancelled => AppColors.surface,
    };

Color _badgeFg(SaleStatus status) => switch (status) {
      SaleStatus.paid => AppColors.emeraldDark,
      SaleStatus.partial => AppColors.warning,
      SaleStatus.unpaid => AppColors.navy,
      SaleStatus.cancelled => AppColors.textSecondary,
    };

class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({
    required this.title,
    required this.subtitle,
    required this.date,
    required this.amount,
    required this.badge,
    required this.badgeColor,
    required this.badgeFg,
    required this.remaining,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String date;
  final String amount;
  final String badge;
  final Color badgeColor;
  final Color badgeFg;
  final int remaining;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: badgeFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    date,
                    style: const TextStyle(
                      fontSize: 10.5,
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
                Text(
                  amount,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                if (remaining > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      'مانده: ${formatMoney(remaining, withUnit: false)}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
