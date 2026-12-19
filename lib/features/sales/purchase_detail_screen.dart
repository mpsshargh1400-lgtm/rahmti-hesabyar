import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/providers.dart';
import '../../data/repositories/purchases_repository.dart';
import '../../data/repositories/sales_repository.dart'
    show SaleStatus, SaleStatusX;
import '../../shared/services/pdf_service.dart';
import '../finance/finance_form_widgets.dart';

/// جزئیات فاکتور خرید: ردیف‌ها، وضعیت پرداخت، ثبت پرداخت،
/// برگشت به تأمین‌کننده، ابطال و خروجی PDF/چاپ
class PurchaseDetailScreen extends ConsumerStatefulWidget {
  const PurchaseDetailScreen({super.key, required this.purchaseId});

  final String purchaseId;

  @override
  ConsumerState<PurchaseDetailScreen> createState() =>
      _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends ConsumerState<PurchaseDetailScreen> {
  final _amountController = TextEditingController();
  final _returnQtyController = TextEditingController();
  final _cashController = TextEditingController();
  final _reasonController = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;
  String? _accountId;
  bool _saving = false;

  @override
  void dispose() {
    _amountController.dispose();
    _returnQtyController.dispose();
    _cashController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  double? _parseQty(String raw) {
    final text = enDigits(raw)
        .replaceAll(',', '')
        .replaceAll('٫', '.')
        .replaceAll('/', '.')
        .trim();
    return double.tryParse(text);
  }

  Future<void> _payPurchase(PurchaseView view) async {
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
                    'ثبت پرداخت بابت فاکتور خرید',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AmountField(
                    controller: _amountController,
                    label: 'مبلغ پرداختی (تومان)',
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
                    label: 'حساب پرداخت‌کننده',
                  ),
                  const SizedBox(height: 14),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text('روش پرداخت',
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
                              _snack('حساب پرداخت‌کننده را انتخاب کنید.');
                              return;
                            }
                            setSheetState(() => _saving = true);
                            try {
                              await ref
                                  .read(purchasesRepositoryProvider)
                                  .registerPurchasePayment(
                                    purchaseId: widget.purchaseId,
                                    financialAccountId: _accountId!,
                                    amount: amount,
                                    method: _method,
                                    allowNegativeBalance: ref
                                            .read(negativeBalanceAllowedProvider)
                                            .valueOrNull ??
                                        false,
                                  );
                              if (sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                              _snack('پرداخت ثبت و فاکتور به‌روزرسانی شد.');
                            } on FinanceValidationException catch (error) {
                              _snack(error.message);
                            } catch (_) {
                              _snack('ثبت پرداخت انجام نشد.');
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                    child: Text(_saving ? '...' : 'ثبت پرداخت'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── برگشت به تأمین‌کننده (بند ۸) ──
  Future<void> _createReturn(
    PurchaseView view,
    List<PurchaseItemView> items,
  ) async {
    if (items.isEmpty) {
      _snack('ردیفی برای برگشت وجود ندارد.');
      return;
    }
    final accounts = ref.read(activeFinancialAccountsProvider);
    _cashController.text = '0';
    _reasonController.clear();
    final qtyControllers = {
      for (final item in items) item.item.id: TextEditingController(text: '0'),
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
                      'برگشت به تأمین‌کننده',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'تعداد برگشتی از مقدار خریداری‌شده و برگشت‌نشده بیشتر نمی‌تواند باشد و موجودی قابل فروش کنترل می‌شود.',
                      style: TextStyle(
                          fontSize: 10.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    for (final item in items) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item.productName} (خریداری‌شده: ${formatQty(item.item.quantity)} ${item.unitName})',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          SizedBox(
                            width: 90,
                            child: TextFormField(
                              controller: qtyControllers[item.item.id],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration:
                                  const InputDecoration(labelText: 'برگشتی'),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 12),
                    ],
                    const SizedBox(height: 8),
                    AmountField(
                      controller: _cashController,
                      label: 'وجه نقدی دریافتی از تأمین‌کننده (تومان)',
                      validator: (value) {
                        final v = faToInt(value) ?? 0;
                        if (v < 0) return 'مبلغ منفی مجاز نیست.';
                        return null;
                      },
                    ),
                    if ((faToInt(_cashController.text) ?? 0) > 0) ...[
                      const SizedBox(height: 10),
                      AccountDropdown(
                        accounts: accounts,
                        value: _accountId,
                        onChanged: (value) =>
                            setSheetState(() => _accountId = value),
                        label: 'حساب دریافت‌کننده وجه',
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
                              final returnItems =
                                  <(PurchaseItem, double)>[];
                              for (final item in items) {
                                final qty =
                                    _parseQty(qtyControllers[item.item.id]!.text);
                                if (qty == null || qty <= 0) continue;
                                returnItems.add((item.item, qty));
                              }
                              if (returnItems.isEmpty) {
                                _snack(
                                    'تعداد برگشتی حداقل یک کالا را وارد کنید.');
                                return;
                              }
                              setSheetState(() => _saving = true);
                              try {
                                await ref
                                    .read(purchasesRepositoryProvider)
                                    .createPurchaseReturn(
                                      purchaseId: widget.purchaseId,
                                      items: returnItems,
                                      date: DateTime.now(),
                                      reason: _reasonController.text.trim(),
                                      cashReceived:
                                          faToInt(_cashController.text) ?? 0,
                                      financialAccountId:
                                          (faToInt(_cashController.text) ?? 0) > 0
                                              ? _accountId
                                              : null,
                                    );
                                if (sheetContext.mounted) {
                                  Navigator.pop(sheetContext);
                                }
                                _snack(
                                    'برگشت ثبت شد؛ خروج کالا و سند اصلاحی ثبت گردید.');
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

  Future<void> _cancelPurchase(PurchaseView view) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ابطال فاکتور خرید'),
        content: Text(
          'فاکتور خرید ${toFa(view.purchase.invoiceNumber.toString())} باطل شود؟\n\n'
          '• اگر کالاها هنوز فروخته نشده باشند، از انبار خارج می‌شوند.\n'
          '• سند اصلاحی ثبت می‌شود و سوابق حفظ می‌شود.',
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
      await ref.read(purchasesRepositoryProvider).cancelPurchase(widget.purchaseId);
      _snack('فاکتور خرید باطل شد و سند اصلاحی ثبت شد.');
    } on FinanceValidationException catch (error) {
      _snack(error.message);
    } catch (_) {
      _snack('ابطال فاکتور انجام نشد.');
    }
  }

  Future<void> _exportPdf(PurchaseView view, List<PurchaseItemView> items) async {
    try {
      final file = await PdfService.invoicePdf(
        docTypeLabel: 'فاکتور خرید',
        number: view.purchase.invoiceNumber,
        date: view.purchase.purchaseDate,
        personLabel: 'تأمین‌کننده',
        personName: view.supplierName,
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
          ('جمع کالاها', formatMoney(view.purchase.subtotal, withUnit: false)),
          if (view.purchase.discount > 0)
            ('تخفیف', '− ${formatMoney(view.purchase.discount, withUnit: false)}'),
          if (view.purchase.taxAmount > 0)
            ('مالیات', formatMoney(view.purchase.taxAmount, withUnit: false)),
          if (view.purchase.shippingCost > 0)
            ('هزینه حمل', formatMoney(view.purchase.shippingCost, withUnit: false)),
          ('مبلغ فاکتور', formatMoney(view.purchase.total, withUnit: false)),
          ('پرداخت‌شده', formatMoney(view.purchase.paidAmount, withUnit: false)),
          ('مانده', formatMoney(view.remaining, withUnit: false)),
        ],
        notes: view.purchase.notes,
        statusLabel: view.status.label,
      );
      await PdfService.shareOrPrint(
          file, 'purchase-${view.purchase.invoiceNumber}.pdf');
    } catch (error) {
      _snack('$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerAsync = ref.watch(purchaseHeaderFamily(widget.purchaseId));
    final itemsAsync = ref.watch(purchaseItemsFamily(widget.purchaseId));
    final view = headerAsync.valueOrNull;

    if (view == null) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('جزئیات فاکتور خرید'),
        ),
        body: headerAsync.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const Center(
                child: EmptyState(
                  icon: Icons.receipt_long_rounded,
                  title: 'فاکتور خرید یافت نشد',
                  subtitle: 'ممکن است حذف شده باشد.',
                ),
              ),
      );
    }

    final purchase = view.purchase;
    final items = itemsAsync.valueOrNull ?? const <PurchaseItemView>[];
    final remaining = view.remaining;
    final canPay = remaining > 0 && purchase.supplierId != null;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text('خرید ${toFa(purchase.invoiceNumber.toString())}'),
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
          // ── سربرگ ──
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
                    const Icon(Icons.local_shipping_rounded,
                        size: 18, color: AppColors.navy),
                    const SizedBox(width: 8),
                    Text(
                      'فاکتور خرید شماره ${toFa(purchase.invoiceNumber.toString())}',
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
                  'تأمین‌کننده: ${view.supplierName}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                if (purchase.supplierInvoiceNumber != null &&
                    purchase.supplierInvoiceNumber!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'شماره فاکتور تأمین‌کننده: ${toFa(purchase.supplierInvoiceNumber!)}',
                      style: const TextStyle(
                          fontSize: 10.5, color: AppColors.textSecondary),
                    ),
                  ),
                const SizedBox(height: 3),
                Text(
                  formatJalaliDateTime(purchase.purchaseDate),
                  style: const TextStyle(
                      fontSize: 10.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── ردیف‌ها ──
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
                              '${formatQty(items[i].item.quantity)} ${items[i].unitName} × ${formatMoney(items[i].item.unitPrice, withUnit: false)}'
                              '${items[i].item.allocatedCost > 0 ? ' — بهای تخصیص‌یافته: ${formatMoney(items[i].item.allocatedCost, withUnit: false)}' : ''}',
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
                _row('جمع کالاها', formatMoney(purchase.subtotal)),
                if (purchase.discount > 0)
                  _row('تخفیف', '− ${formatMoney(purchase.discount)}'),
                if (purchase.taxAmount > 0)
                  _row('مالیات', formatMoney(purchase.taxAmount)),
                if (purchase.shippingCost > 0)
                  _row('هزینه حمل', formatMoney(purchase.shippingCost)),
                _row('مبلغ فاکتور', formatMoney(purchase.total), bold: true),
                _row('پرداخت‌شده', formatMoney(purchase.paidAmount)),
                _row(
                  'مانده (بدهی به تأمین‌کننده)',
                  formatMoney(remaining),
                  bold: true,
                  valueColor: remaining > 0
                      ? AppColors.warning
                      : AppColors.emeraldDark,
                ),
              ],
            ),
          ),
          if (purchase.notes != null && purchase.notes!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.infoSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                purchase.notes!,
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textPrimary),
              ),
            ),
          ],
          const SizedBox(height: 18),

          // ── عملیات ──
          if (canPay)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FilledButton.icon(
                onPressed: () => _payPurchase(view),
                icon: const Icon(Icons.call_made_rounded, size: 18),
                label: const Text('ثبت پرداخت بابت خرید'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ),
          if (purchase.status != SaleStatus.cancelled.code && items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton.icon(
                onPressed: () => _createReturn(view, items),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: const Text('برگشت کالا به تأمین‌کننده'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ),
          if (purchase.status != SaleStatus.cancelled.code)
            OutlinedButton.icon(
              onPressed: () => _cancelPurchase(view),
              icon: const Icon(Icons.cancel_outlined, size: 18),
              label: const Text('ابطال فاکتور خرید'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: AppColors.warning,
              ),
            ),
          if (purchase.status == SaleStatus.cancelled.code)
            const Text(
              'این فاکتور لغو شده است؛ سوابق و سند اصلاحی آن حفظ شده است.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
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
