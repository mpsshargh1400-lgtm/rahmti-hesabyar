import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/repositories/sales_repository.dart';

/// صفحه فروش: فهرست واقعی فاکتورها از پایگاه داده، جست‌وجو،
/// فیلتر وضعیت پرداخت و ثبت فروش جدید
class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  String _query = '';
  SaleStatus? _status;

  static const List<SaleStatus?> _filters = [
    null,
    SaleStatus.paid,
    SaleStatus.partial,
    SaleStatus.unpaid,
  ];

  String _filterLabel(SaleStatus? status) => status?.label ?? 'همه';

  Color _statusBg(SaleStatus status) => switch (status) {
        SaleStatus.paid => AppColors.successSoft,
        SaleStatus.partial => AppColors.warningSoft,
        SaleStatus.unpaid => AppColors.infoSoft,
        SaleStatus.cancelled => AppColors.surface,
      };

  Color _statusFg(SaleStatus status) => switch (status) {
        SaleStatus.paid => AppColors.emeraldDark,
        SaleStatus.partial => AppColors.warning,
        SaleStatus.unpaid => AppColors.navy,
        SaleStatus.cancelled => AppColors.textSecondary,
      };

  @override
  Widget build(BuildContext context) {
    final invoicesAsync = ref.watch(invoicesProvider);
    final invoices = invoicesAsync.valueOrNull ?? const <SaleInvoiceView>[];

    final queryDigits = enDigits(_query).trim();
    final filtered = invoices.where((view) {
      if (_status != null && view.status != _status) return false;
      if (queryDigits.isEmpty) return true;
      final number = view.invoice.invoiceNumber.toString();
      return view.customerName.contains(_query.trim()) ||
          number.contains(queryDigits);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('فروش'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: FilledButton.icon(
                onPressed: () => context.push('/sales/new'),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('فروش جدید'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                hintText: 'جست‌وجوی فاکتور (شماره یا نام مشتری)',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final filter = _filters[index];
                final selected = _status == filter;
                return ChoiceChip(
                  label: Text(_filterLabel(filter)),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: AppColors.navy,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.textSecondary,
                  ),
                  onSelected: (value) =>
                      setState(() => _status = value ? filter : null),
                );
              },
            ),
          ),
          Expanded(
            child: invoicesAsync.isLoading && invoices.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? EmptyState(
                        icon: invoices.isEmpty
                            ? Icons.receipt_long_rounded
                            : Icons.search_off_rounded,
                        title: invoices.isEmpty
                            ? 'هنوز فروشی ثبت نشده است'
                            : 'فاکتوری پیدا نشد',
                        subtitle: invoices.isEmpty
                            ? 'با دکمه «فروش جدید» اولین فاکتور خود را ثبت کنید.'
                            : 'عبارت دیگری را جست‌وجو کنید یا فیلتر وضعیت را تغییر دهید.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final view = filtered[index];
                          return _InvoiceTile(
                            view: view,
                            statusBg: _statusBg(view.status),
                            statusFg: _statusFg(view.status),
                            onTap: () =>
                                context.push('/sales/invoice/${view.invoice.id}'),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceTile extends StatelessWidget {
  const _InvoiceTile({
    required this.view,
    required this.statusBg,
    required this.statusFg,
    required this.onTap,
  });

  final SaleInvoiceView view;
  final Color statusBg;
  final Color statusFg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final invoice = view.invoice;
    final remaining = view.remaining;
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
                        'فاکتور ${toFa(invoice.invoiceNumber.toString())}',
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
                          color: statusBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          view.status.label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: statusFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    view.customerName,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatJalaliShort(invoice.invoiceDate),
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
                  formatMoney(invoice.total),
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
