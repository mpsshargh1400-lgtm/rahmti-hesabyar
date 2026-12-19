import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/finance_models.dart';
import '../../data/providers.dart';
import '../../data/repositories/business_reports_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../shared/services/pdf_service.dart';

/// گزارش‌های تجاری (بند ۱۲) — همه از داده واقعی با بازه زمانی دلخواه
class BusinessReportsScreen extends ConsumerStatefulWidget {
  const BusinessReportsScreen({super.key});

  @override
  ConsumerState<BusinessReportsScreen> createState() =>
      _BusinessReportsScreenState();
}

class _ReportBundle {
  List<PeriodPoint> salesDaily = const [];
  List<PeriodPoint> salesMonthly = const [];
  List<PeriodPoint> salesYearly = const [];
  List<PeriodPoint> purchasesDaily = const [];
  List<PeriodPoint> purchasesMonthly = const [];
  List<ProductSalesRow> topProducts = const [];
  List<ProductSalesRow> bottomProducts = const [];
  List<Product> noMovementProducts = const [];
  List<(SalesInvoice, int)> invoiceProfits = const [];
  List<PersonSalesRow> customerSales = const [];
  List<PersonSalesRow> supplierPurchases = const [];
  List<ReturnRow> saleReturns = const [];
  List<ReturnRow> purchaseReturns = const [];
  List<SaleInvoiceView> creditSales = const [];
  List<PersonBalance> receivables = const [];
  List<InventoryValueRow> inventoryValue = const [];
}

class _BusinessReportsScreenState extends ConsumerState<BusinessReportsScreen> {
  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _to = DateTime.now();
  bool _loading = true;
  String? _error;
  _ReportBundle _bundle = _ReportBundle();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final reports = ref.read(businessReportsProvider);
      final from = DateTime(_from.year, _from.month, _from.day);
      final to =
          DateTime(_to.year, _to.month, _to.day).add(const Duration(days: 1));
      final bundle = _ReportBundle();
      bundle.salesDaily = await reports.salesByDay(from, to);
      bundle.salesMonthly = await reports.salesByMonth(from, to);
      bundle.salesYearly = await reports.salesByYear(from, to);
      bundle.purchasesDaily = await reports.purchasesByDay(from, to);
      bundle.purchasesMonthly = await reports.purchasesByMonth(from, to);
      bundle.topProducts = await reports.productSales(from, to, limit: 10);
      bundle.bottomProducts =
          await reports.productSales(from, to, ascending: true, limit: 10);
      bundle.noMovementProducts = await reports.productsWithoutSales(from, to);
      bundle.invoiceProfits = await reports.invoiceProfits(from, to);
      bundle.customerSales = await reports.salesByCustomer(from, to);
      bundle.supplierPurchases = await reports.purchasesBySupplier(from, to);
      bundle.saleReturns = await reports.saleReturns(from, to);
      bundle.purchaseReturns = await reports.purchaseReturns(from, to);
      bundle.creditSales = await reports.creditSales(from: from, to: to);
      bundle.receivables = await reports.receivables();
      bundle.inventoryValue = await reports.inventoryValuation();
      if (mounted) {
        setState(() {
          _bundle = bundle;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'گزارش‌ها ساخته نشد: $error';
          _loading = false;
        });
      }
    }
  }

  Future<void> _pickRange() async {
    final first = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime.now().subtract(const Duration(days: 1095)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      helpText: 'از تاریخ',
    );
    if (first == null) return;
    final last = await showDatePicker(
      context: context,
      initialDate: _to.isBefore(first) ? first : _to,
      firstDate: first,
      lastDate: DateTime.now().add(const Duration(days: 30)),
      helpText: 'تا تاریخ',
    );
    if (last == null) return;
    setState(() {
      _from = first;
      _to = last;
    });
    _load();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _exportPdf({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    String? footer,
  }) async {
    try {
      final file = await PdfService.tableReportPdf(
        title: title,
        subtitle: 'بازه: ${formatJalaliShort(_from)} تا ${formatJalaliShort(_to)}',
        headers: headers,
        rows: rows,
        footerNote: footer,
      );
      await PdfService.shareOrPrint(file, '$title.pdf');
    } catch (error) {
      _snack('$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('گزارش‌های تجاری'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _load,
                        child: const Text('تلاش دوباره'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    // ── انتخاب بازه ──
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _pickRange,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.date_range_rounded,
                                size: 18, color: AppColors.navy),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'بازه گزارش: ${formatJalaliShort(_from)} تا ${formatJalaliShort(_to)}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            const Icon(Icons.chevron_left_rounded,
                                size: 18, color: AppColors.textSecondary),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── فروش ──
                    _sectionCard(
                      title: 'فروش (روزانه / ماهانه / سالانه)',
                      child: Column(
                        children: [
                          _periodRows(_bundle.salesDaily, 'روزانه'),
                          _periodRows(_bundle.salesMonthly, 'ماهانه'),
                          _periodRows(_bundle.salesYearly, 'سالانه'),
                        ],
                      ),
                      onPdf: () => _exportPdf(
                        title: 'گزارش فروش',
                        headers: ['بازه', 'مبلغ (تومان)'],
                        rows: [
                          for (final point in [
                            ..._bundle.salesDaily,
                            ..._bundle.salesMonthly,
                            ..._bundle.salesYearly,
                          ])
                            [point.label, formatMoney(point.value, withUnit: false)],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'خرید (روزانه / ماهانه)',
                      child: Column(
                        children: [
                          _periodRows(_bundle.purchasesDaily, 'روزانه'),
                          _periodRows(_bundle.purchasesMonthly, 'ماهانه'),
                        ],
                      ),
                      onPdf: () => _exportPdf(
                        title: 'گزارش خرید',
                        headers: ['بازه', 'مبلغ (تومان)'],
                        rows: [
                          for (final point in [
                            ..._bundle.purchasesDaily,
                            ..._bundle.purchasesMonthly,
                          ])
                            [point.label, formatMoney(point.value, withUnit: false)],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'پرفروش‌ترین کالاها',
                      child: _productRows(_bundle.topProducts),
                      onPdf: () => _exportPdf(
                        title: 'پرفروش‌ترین کالاها',
                        headers: ['کالا', 'تعداد', 'فروش', 'بهای تمام‌شده', 'سود'],
                        rows: [
                          for (final row in _bundle.topProducts)
                            [
                              row.productName,
                              formatQty(row.quantity),
                              formatMoney(row.sales, withUnit: false),
                              formatMoney(row.cost, withUnit: false),
                              formatMoney(row.profit, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'کم‌فروش‌ترین کالاها',
                      child: _productRows(_bundle.bottomProducts),
                      onPdf: () => _exportPdf(
                        title: 'کم‌فروش‌ترین کالاها',
                        headers: ['کالا', 'تعداد', 'فروش', 'بهای تمام‌شده', 'سود'],
                        rows: [
                          for (final row in _bundle.bottomProducts)
                            [
                              row.productName,
                              formatQty(row.quantity),
                              formatMoney(row.sales, withUnit: false),
                              formatMoney(row.cost, withUnit: false),
                              formatMoney(row.profit, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title:
                          'کالاهای بدون گردش فروش (${toFa(_bundle.noMovementProducts.length.toString())} کالا)',
                      child: _bundle.noMovementProducts.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final product in _bundle.noMovementProducts)
                                  _line(product.name, '—'),
                              ],
                            ),
                    ),
                    _sectionCard(
                      title: 'سود ناخالص هر فاکتور',
                      child: Column(
                        children: [
                          for (final (invoice, profit)
                              in _bundle.invoiceProfits.take(15))
                            _line(
                              'فاکتور ${toFa(invoice.invoiceNumber.toString())}',
                              '${profit >= 0 ? '' : '−'}${formatMoney(profit.abs(), withUnit: false)}',
                            ),
                        ],
                      ),
                      onPdf: () => _exportPdf(
                        title: 'سود ناخالص فاکتورها',
                        headers: ['فاکتور', 'مبلغ', 'بهای تمام‌شده', 'سود ناخالص'],
                        rows: [
                          for (final (invoice, profit) in _bundle.invoiceProfits)
                            [
                              'فاکتور ${toFa(invoice.invoiceNumber.toString())}',
                              formatMoney(invoice.total, withUnit: false),
                              formatMoney(invoice.costAmount, withUnit: false),
                              formatMoney(profit, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'سود ناخالص هر کالا',
                      child: _productRows(_bundle.topProducts),
                      onPdf: () => _exportPdf(
                        title: 'سود ناخالص هر کالا',
                        headers: ['کالا', 'سود ناخالص (تومان)'],
                        rows: [
                          for (final row in _bundle.topProducts)
                            [
                              row.productName,
                              formatMoney(row.profit, withUnit: false)
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'فروش هر مشتری',
                      child: _bundle.customerSales.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final row in _bundle.customerSales)
                                  _line(
                                      '${row.personName} (${toFa(row.invoiceCount.toString())} فاکتور)',
                                      formatMoney(row.total, withUnit: false)),
                              ],
                            ),
                      onPdf: () => _exportPdf(
                        title: 'فروش هر مشتری',
                        headers: ['مشتری', 'تعداد فاکتور', 'مبلغ (تومان)'],
                        rows: [
                          for (final row in _bundle.customerSales)
                            [
                              row.personName,
                              toFa(row.invoiceCount.toString()),
                              formatMoney(row.total, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'خرید از هر تأمین‌کننده',
                      child: _bundle.supplierPurchases.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final row in _bundle.supplierPurchases)
                                  _line(
                                      '${row.personName} (${toFa(row.invoiceCount.toString())} فاکتور)',
                                      formatMoney(row.total, withUnit: false)),
                              ],
                            ),
                      onPdf: () => _exportPdf(
                        title: 'خرید از هر تأمین‌کننده',
                        headers: ['تأمین‌کننده', 'تعداد فاکتور', 'مبلغ (تومان)'],
                        rows: [
                          for (final row in _bundle.supplierPurchases)
                            [
                              row.personName,
                              toFa(row.invoiceCount.toString()),
                              formatMoney(row.total, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'برگشت از فروش',
                      child: _bundle.saleReturns.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final row in _bundle.saleReturns)
                                  _line(
                                    'برگشت ${toFa(row.number.toString())} — ${row.personName}',
                                    '${formatMoney(row.value, withUnit: false)}${row.cashPart > 0 ? ' (نقد: ${formatMoney(row.cashPart, withUnit: false)})' : ''}',
                                  ),
                              ],
                            ),
                      onPdf: () => _exportPdf(
                        title: 'گزارش برگشت از فروش',
                        headers: ['شماره', 'شخص', 'ارزش برگشت', 'وجه مستردشده'],
                        rows: [
                          for (final row in _bundle.saleReturns)
                            [
                              toFa(row.number.toString()),
                              row.personName,
                              formatMoney(row.value, withUnit: false),
                              formatMoney(row.cashPart, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'برگشت از خرید',
                      child: _bundle.purchaseReturns.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final row in _bundle.purchaseReturns)
                                  _line(
                                    'برگشت ${toFa(row.number.toString())} — ${row.personName}',
                                    '${formatMoney(row.value, withUnit: false)}${row.cashPart > 0 ? ' (نقد: ${formatMoney(row.cashPart, withUnit: false)})' : ''}',
                                  ),
                              ],
                            ),
                      onPdf: () => _exportPdf(
                        title: 'گزارش برگشت از خرید',
                        headers: ['شماره', 'شخص', 'ارزش برگشت', 'وجه دریافتی'],
                        rows: [
                          for (final row in _bundle.purchaseReturns)
                            [
                              toFa(row.number.toString()),
                              row.personName,
                              formatMoney(row.value, withUnit: false),
                              formatMoney(row.cashPart, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'فروش اعتباری (تسویه‌نشده)',
                      child: _bundle.creditSales.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final view in _bundle.creditSales)
                                  _line(
                                    'فاکتور ${toFa(view.invoice.invoiceNumber.toString())} — ${view.customerName}',
                                    formatMoney(view.remaining, withUnit: false),
                                  ),
                              ],
                            ),
                      onPdf: () => _exportPdf(
                        title: 'گزارش فروش اعتباری',
                        headers: ['فاکتور', 'مشتری', 'مانده (تومان)'],
                        rows: [
                          for (final view in _bundle.creditSales)
                            [
                              toFa(view.invoice.invoiceNumber.toString()),
                              view.customerName,
                              formatMoney(view.remaining, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'مانده مطالبات (از اسناد حسابداری)',
                      child: _bundle.receivables.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final balance in _bundle.receivables)
                                  _line(
                                    balance.person.name,
                                    formatMoney(balance.balance, withUnit: false),
                                  ),
                              ],
                            ),
                      onPdf: () => _exportPdf(
                        title: 'گزارش مانده مطالبات',
                        headers: ['شخص', 'مانده بدهی (تومان)'],
                        rows: [
                          for (final balance in _bundle.receivables)
                            [
                              balance.person.name,
                              formatMoney(balance.balance, withUnit: false),
                            ],
                        ],
                      ),
                    ),
                    _sectionCard(
                      title: 'ارزش موجودی انبار (میانگین موزون متحرک)',
                      child: _bundle.inventoryValue.isEmpty
                          ? const _EmptyLine()
                          : Column(
                              children: [
                                for (final row in _bundle.inventoryValue)
                                  _line(
                                    '${row.productName} — ${formatQty(row.quantity)} ${row.unitName} (میانگین: ${formatMoney(row.averageCost, withUnit: false)})',
                                    formatMoney(row.value, withUnit: false),
                                  ),
                                const Divider(height: 16),
                                _line(
                                  'جمع ارزش موجودی',
                                  formatMoney(
                                    _bundle.inventoryValue
                                        .fold<int>(0, (sum, row) => sum + row.value),
                                    withUnit: false,
                                  ),
                                  bold: true,
                                ),
                              ],
                            ),
                      onPdf: () => _exportPdf(
                        title: 'گزارش ارزش موجودی انبار',
                        headers: ['کالا', 'موجودی', 'میانگین بها', 'ارزش (تومان)'],
                        rows: [
                          for (final row in _bundle.inventoryValue)
                            [
                              row.productName,
                              formatQty(row.quantity),
                              formatMoney(row.averageCost, withUnit: false),
                              formatMoney(row.value, withUnit: false),
                            ],
                        ],
                        footer:
                            'جمع کل: ${formatMoney(_bundle.inventoryValue.fold<int>(0, (sum, row) => sum + row.value), withUnit: false)} تومان',
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _sectionCard({
    required String title,
    required Widget child,
    VoidCallback? onPdf,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (onPdf != null)
                IconButton(
                  tooltip: 'PDF / چاپ',
                  onPressed: onPdf,
                  icon: const Icon(Icons.print_rounded, size: 20),
                  color: AppColors.navy,
                ),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  Widget _periodRows(List<PeriodPoint> points, String label) {
    if (points.isEmpty) return const SizedBox.shrink();
    final total = points.fold<int>(0, (sum, p) => sum + p.value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label — جمع: ${formatMoney(total)}',
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.navy),
          ),
          const SizedBox(height: 4),
          ...[
            for (final point in points.take(10))
              _line(point.label, formatMoney(point.value, withUnit: false)),
          ],
        ],
      ),
    );
  }

  Widget _productRows(List<ProductSalesRow> rows) {
    if (rows.isEmpty) return const _EmptyLine();
    return Column(
      children: [
        for (final row in rows)
          _line(
            row.productName,
            '${formatQty(row.quantity)} — ${formatMoney(row.sales, withUnit: false)} (سود: ${formatMoney(row.profit, withUnit: false)})',
          ),
      ],
    );
  }

  Widget _line(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                color: bold ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: bold ? AppColors.navy : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'در این بازه داده‌ای ثبت نشده است.',
      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
    );
  }
}
