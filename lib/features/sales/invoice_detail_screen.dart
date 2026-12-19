import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/providers.dart';
import '../../data/repositories/sales_repository.dart';
import '../../shared/services/pdf_service.dart';
import '../finance/finance_form_widgets.dart';

/// جزئیات فاکتور فروش: ردیف‌ها، وضعیت پرداخت، ثبت دریافت،
/// برگشت از فروش، ابطال و خروجی PDF/چاپ
class InvoiceDetailScreen extends ConsumerStatefulWidget {
  const InvoiceDetailScreen({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  ConsumerState<InvoiceDetailScreen> createState() =>
      _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends ConsumerState<InvoiceDetailScreen> {
  final _amountController = TextEditingController();
  final _returnQtyController = TextEditingController();
  final _refundController = TextEditingController();
  final _reasonController = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;
  String? _accountId;
  bool _saving = false;
  final Set<int> _defectiveIndexes = {};

  @override
  void dispose() {
    _amountController.dispose();
    _returnQtyController.dispose();
    _refundController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _receivePayment(SaleInvoiceView view) async {
    final accounts = ref.read(activeFinancialAccountsProvider);
    if (accounts.isEmpty) {
      _snack('ابتدا یک حساب مالی (صندوق/بانک) بسازید.');
      return;
    }
    _amountController.text = view.remaining.toString();
    _accountId = accounts.first.account.id;
    _method = PaymentMethod.cash;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'ثبت دریافت بابت فاکتور',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AmountField(
                    controller: _amountController,
                    label: 'مبلغ دریافتی (تومان)',
                    validator: (value) {
                      final v = faToInt(value);
                      if (v == null || v <= 0) return 'مبلغ را وارد کنید.';
                      if (v > view.remaining) return 'بیشتر از مانده فاکتور است.';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  AccountDropdown(
                    accounts: accounts,
                    value: _accountId,
                    onChanged: (value) =>
                        setSheetState(() => _accountId = value),
                    label: 'حساب دریافت‌کننده',
                  ),
                  const SizedBox(height: 14),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text('روش دریافت',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 8),
                  MethodChips(
                    selected: _method,
                    onChanged: (method) =>
                        setSheetState(() => _method = method),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _saving
                        ? null
                        : () async {
                            final amount = faToInt(_amountController.text) ?? 0;
                            if (amount <= 0 || amount > view.remaining) {
                              _snack('مبلغ معتبر نیست.');
                              return;
                            }
                            if (_accountId == null) {
                              _snack('حساب دریافت‌کننده را انتخاب کنید.');
                              return;
                            }
                            setSheetState(() => _saving = true);
                            try {
                              await ref
                                  .read(salesRepositoryProvider)
                                  .registerInvoicePayment(
                                    invoiceId: widget.invoiceId,
                                    financialAccountId: _accountId!,
                                    amount: amount,
                                    method: _method,
                                  );
                              if (sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                              _snack('دریافت ثبت و فاکتور به‌روزرسانی شد.');
                            } on FinanceValidationException catch (error) {
                              _snack(error.message);
                            } catch (_) {
                              _snack('ثبت دریافت انجام نشد.');
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                    child: Text(_saving ? '...' : 'ثبت دریافت'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── برگشت از فروش (بند ۷) ──
  Future<void> _createReturn(
    SaleInvoiceView view,
    List<SaleItemView> items,
  ) async {
    if (items.isEmpty) {
      _snack('ردیفی برای برگشت وجود ندارد.');
      return;
    }
    final accounts = ref.read(activeFinancialAccountsProvider);
    _refundController.text = '0';
    _reasonController.clear();
    _defectiveIndexes.clear();
    final qtyControllers = {
      for (final item in items)
        item.item.id: TextEditingController(text: '0'),
    };

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'برگشت از فروش',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'تعداد برگشتی هر کالا را وارد کنید؛ کالای معیوب به ضایعات منتقل می‌شود.',
                      style: TextStyle(
                          fontSize: 10.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < items.length; i++) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${items[i].productName} (فروخته‌شده: ${formatQty(items[i].item.quantity)} ${items[i].unitName})',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          SizedBox(
                            width: 90,
                            child: TextFormField(
                              controller: qtyControllers[items[i].item.id],
                              keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true),
                              decoration:
                                  const InputDecoration(labelText: 'برگشتی'),
                            ),
                          ),
                          Checkbox(
                            value: _defectiveIndexes.contains(i),
                            onChanged: (value) => setSheetState(() {
                              if (value == true) {
                                _defectiveIndexes.add(i);
                              } else {
                                _defectiveIndexes.remove(i);
                              }
                            }),
                          ),
                        ],
                      ),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'معیوب است',
                          style: TextStyle(
                              fontSize: 9.5, color: AppColors.textSecondary),
                        ),
                      ),
                      const Divider(height: 12),
                    ],
                    const SizedBox(height: 8),
                    AmountField(
                      controller: _refundController,
                      label: 'وجه نقدی مستردشده (تومان)',
                      validator: (value) {
                        final v = faToInt(value) ?? 0;
                        if (v < 0) return 'مبلغ منفی مجاز نیست.';
                        return null;
                      },
                    ),
                    if ((faToInt(_refundController.text) ?? 0) > 0) ...[
                      const SizedBox(height: 10),
                      AccountDropdown(
                        accounts: accounts,
                        value: _accountId,
                        onChanged: (value) =>
                            setSheetState(() => _accountId = value),
                        label: 'حساب پرداخت‌کننده وجه',
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _reasonController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'علت برگشت',
                        hintText: 'مثلاً کالا معیوب بود',
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: _saving
                          ? null
                          : () async {
                              final returnItems = <SaleReturnItemInput>[];
                              for (var i = 0; i < items.length; i++) {
                                final qty = _parseQty(
                                    qtyControllers[items[i].item.id]!.text);
                                if (qty == null || qty <= 0) continue;
                                returnItems.add(SaleReturnItemInput(
                                  saleItemId: items[i].item.id,
                                  productId: items[i].item.productId,
                                  quantity: qty,
                                  defective: _defectiveIndexes.contains(i),
                                ));
                              }
                              if (returnItems.isEmpty) {
                                _snack('تعداد برگشتی حداقل یک کالا را وارد کنید.');
                                return;
                              }
                              setSheetState(() => _saving = true);
                              try {
                                await ref
                                    .read(salesRepositoryProvider)
                                    .createSaleReturn(SaleReturnInput(
                                      saleInvoiceId: widget.invoiceId,
                                      items: returnItems,
                                      date: DateTime.now(),
                                      reason: _reasonController.text.trim(),
                                      refundAmount:
                                          faToInt(_refundController.text) ?? 0,
                                      financialAccountId:
                                          (faToInt(_refundController.text) ?? 0) > 0
                                              ? _accountId
                                              : null,
                                    ));
                                if (sheetContext.mounted) {
                                  Navigator.pop(sheetContext);
                                }
                                _snack(
                                    'برگشت ثبت شد؛ موجودی انبار و سند اصلاحی ثبت گردید.');
                              } on FinanceValidationException catch (error) {
                                _snack(error.message);
                              } catch (_) {
                                _snack('ثبت برگشت انجام نشد.');
                              } finally {
                                if (mounted) setState(() => _saving = false);
                              }
                            },
                      child: Text(_saving ? '...' : 'ثبت برگشت'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (final controller in qtyControllers.values) {
      controller.dispose();
    }
  }

  double? _parseQty(String raw) {
    final text = enDigits(raw)
        .replaceAll(',', '')
        .replaceAll('٫', '.')
        .replaceAll('/', '.')
        .trim();
    return double.tryParse(text);
  }

  Future<void> _cancelInvoice(SaleInvoiceView view) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ابطال فاکتور'),
        content: Text(
          'فاکتور ${toFa(view.invoice.invoiceNumber.toString())} باطل شود؟\n\n'
          '• موجودی کالاها به انبار برمی‌گردد.\n'
          '• سند اصلاحی ثبت می‌شود و سوابق حفظ می‌شود.\n'
          '• وجه دریافت‌شده قابل استرداد به مشتری است.',
          style: const TextStyle(fontSize: 12.5, height: 1.8),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ابطال فاکتور'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(salesRepositoryProvider).cancelInvoice(widget.invoiceId);
      _snack('فاکتور باطل شد؛ موجودی انبار برگشت و سند اصلاحی ثبت شد.');
    } on FinanceValidationException catch (error) {
      _snack(error.message);
    } catch (_) {
      _snack('ابطال فاکتور انجام نشد.');
    }
  }

  // ── خروجی PDF / چاپ / اشتراک ──
  Future<void> _exportPdf(
    SaleInvoiceView view,
    List<SaleItemView> items,
  ) async {
    try {
      final file = await PdfService.invoicePdf(
        docTypeLabel: 'فاکتور فروش',
        number: view.invoice.invoiceNumber,
        date: view.invoice.invoiceDate,
        personLabel: 'مشتری',
        personName: view.customerName,
        rows: [
          for (final item in items)
            PdfInvoiceRow(
              name: item.productName,
              quantity: formatQty(item.item.quantity),
              unitPrice: formatMoney(item.item.unitPrice, withUnit: false),
              total: formatMoney(item.item.lineTotal, withUnit: false),
            ),
        ],
        summary: [
          ('جمع کالاها', formatMoney(view.invoice.subtotal, withUnit: false)),
          if (view.invoice.discount > 0)
            ('تخفیف', '− ${formatMoney(view.invoice.discount, withUnit: false)}'),
          if (view.invoice.taxAmount > 0)
            ('مالیات', formatMoney(view.invoice.taxAmount, withUnit: false)),
          ('مبلغ فاکتور', formatMoney(view.invoice.total, withUnit: false)),
          ('دریافت‌شده', formatMoney(view.invoice.paidAmount, withUnit: false)),
          ('مانده', formatMoney(view.remaining, withUnit: false)),
        ],
        notes: view.invoice.notes,
        statusLabel: view.status.label,
      );
      await PdfService.shareOrPrint(
          file, 'invoice-${view.invoice.invoiceNumber}.pdf');
    } catch (error) {
      _snack('$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerAsync = ref.watch(invoiceHeaderFamily(widget.invoiceId));
    final itemsAsync = ref.watch(invoiceItemsFamily(widget.invoiceId));
    final returnsAsync = ref.watch(invoiceReturnsFamily(widget.invoiceId));
    final view = headerAsync.valueOrNull;

    if (view == null) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('جزئیات فاکتور'),
        ),
        body: headerAsync.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const Center(
                child: EmptyState(
                  icon: Icons.receipt_long_rounded,
                  title: 'فاکتور یافت نشد',
                  subtitle: 'ممکن است حذف شده باشد.',
                ),
              ),
      );
    }

    final invoice = view.invoice;
    final items = itemsAsync.valueOrNull ?? const <SaleItemView>[];
    final returns = returnsAsync.valueOrNull ?? const <SaleReturnView>[];
    final remaining = view.remaining;
    final canReceive = remaining > 0 && invoice.customerId != null;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text('فاکتور ${toFa(invoice.invoiceNumber.toString())}'),
        actions: [
          IconButton(
            tooltip: 'چاپ / PDF',
            onPressed: () => _exportPdf(view, items),
            icon: const Icon(Icons.print_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // ── سربرگ فاکتور ──
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.receipt_long_rounded,
                        size: 18, color: AppColors.navy),
                    const SizedBox(width: 8),
                    Text(
                      'فاکتور شماره ${toFa(invoice.invoiceNumber.toString())}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      view.status.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: view.status == SaleStatus.paid
                            ? AppColors.emeraldDark
                            : view.status == SaleStatus.cancelled
                                ? AppColors.textSecondary
                                : AppColors.warning,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'مشتری: ${view.customerName}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 3),
                Text(
                  formatJalaliDateTime(invoice.invoiceDate),
                  style: const TextStyle(
                      fontSize: 10.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── ردیف‌های فاکتور ──
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].productName,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${formatQty(items[i].item.quantity)} ${items[i].unitName} × ${formatMoney(items[i].item.unitPrice, withUnit: false)}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatMoney(items[i].item.lineTotal, withUnit: false),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 20),
                _row('جمع کالاها', formatMoney(invoice.subtotal)),
                if (invoice.discount > 0)
                  _row('تخفیف', '− ${formatMoney(invoice.discount)}'),
                if (invoice.taxAmount > 0)
                  _row('مالیات', formatMoney(invoice.taxAmount)),
                _row('مبلغ فاکتور', formatMoney(invoice.total), bold: true),
                _row('دریافت‌شده', formatMoney(invoice.paidAmount)),
                _row(
                  'مانده',
                  formatMoney(remaining),
                  bold: true,
                  valueColor: remaining > 0
                      ? AppColors.warning
                      : AppColors.emeraldDark,
                ),
              ],
            ),
          ),
          if (invoice.notes != null && invoice.notes!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.infoSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                invoice.notes!,
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textPrimary),
              ),
            ),
          ],
          const SizedBox(height: 18),

          // ── عملیات ──
          if (canReceive)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FilledButton.icon(
                onPressed: () => _receivePayment(view),
                icon: const Icon(Icons.call_received_rounded, size: 18),
                label: const Text('ثبت دریافت بابت فاکتور'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ),
          if (invoice.status != SaleStatus.cancelled.code && items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton.icon(
                onPressed: () => _createReturn(view, items),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: const Text('برگشت کالا از این فاکتور'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ),
          if (invoice.status != SaleStatus.cancelled.code)
            OutlinedButton.icon(
              onPressed: () => _cancelInvoice(view),
              icon: const Icon(Icons.cancel_outlined, size: 18),
              label: const Text('ابطال فاکتور'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: AppColors.warning,
              ),
            ),
          if (invoice.status == SaleStatus.cancelled.code)
            const Text(
              'این فاکتور لغو شده است؛ سوابق و سند اصلاحی آن حفظ شده است.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),

          // ── تاریخچه برگشت‌ها ──
          if (returns.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              'برگشت‌های این فاکتور',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            for (final returnRow in returns)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'برگشت شماره ${toFa(returnRow.returnRow.returnNumber.toString())} — ${formatJalaliShort(returnRow.returnRow.returnDate)}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    for (final item in returnRow.items)
                      Text(
                        '• ${formatQty(item.quantity)} ${item.defective ? '(معیوب → ضایعات)' : ''} — ارزش ردیف: ${formatMoney((item.quantity * item.unitReturnPrice).round(), withUnit: false)}',
                        style: const TextStyle(
                            fontSize: 10.5, color: AppColors.textSecondary),
                      ),
                    if (returnRow.returnRow.refundAmount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'وجه مستردشده: ${formatMoney(returnRow.returnRow.refundAmount, withUnit: false)} تومان',
                          style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.warning),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value,
      {bool bold = false, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: bold ? AppColors.textPrimary : AppColors.textSecondary,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
