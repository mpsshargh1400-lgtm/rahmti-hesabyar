import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/orders_repository.dart';
import '../../data/repositories/purchases_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../finance/finance_form_widgets.dart';

/// مدیریت سفارش‌ها و پیش‌فاکتورها (بند ۱۱):
/// ثبت سفارش هیچ موجودی یا سندی تغییر نمی‌دهد؛ فقط سفارش‌های تأییدشده
/// تا «آماده تحویل» موجودی رزرو می‌کنند و «تبدیل به فاکتور» عملیات واقعی
/// فروش/خرید را با گردش انبار و سند حسابداری انجام می‌دهد.
class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders =
        ref.watch(ordersProvider).valueOrNull ?? const <OrderDetailView>[];

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('سفارش‌ها و پیش‌فاکتورها'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        onPressed: () => _showCreateSheet(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('سفارش جدید'),
      ),
      body: orders.isEmpty
          ? const EmptyState(
              icon: Icons.assignment_rounded,
              title: 'سفارشی ثبت نشده است',
              subtitle:
                  'سفارش قبل از صدور فاکتور نهایی ثبت می‌شود و اثری بر انبار و حسابداری ندارد.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: orders.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final order = orders[index];
                final kindLabel =
                    order.order.kind == 'proforma' ? 'پیش‌فاکتور' : 'سفارش';
                final directionLabel =
                    order.order.direction == 'sale' ? 'فروش' : 'خرید';
                final finalized = order.isConverted ||
                    order.status == OrderStatus.cancelled ||
                    order.status == OrderStatus.delivered;
                return Container(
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
                          Expanded(
                            child: Text(
                              '$kindLabel $directionLabel شماره ${toFa(order.order.orderNumber.toString())}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            order.isConverted
                                ? 'تبدیل‌شده به فاکتور'
                                : order.status.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: order.isConverted
                                  ? AppColors.emeraldDark
                                  : order.status == OrderStatus.cancelled
                                      ? AppColors.textSecondary
                                      : AppColors.navy,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${order.personName} — ${formatJalaliShort(order.order.orderDate)}',
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 6),
                      for (final item in order.items)
                        Text(
                          '• ${item.productName}: ${formatQty(item.item.quantity)} ${item.unitName} × ${formatMoney(item.item.unitPrice, withUnit: false)}',
                          style: const TextStyle(
                              fontSize: 10.5, color: AppColors.textSecondary),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'جمع: ${formatMoney(order.total)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (!finalized) ...[
                            PopupMenuButton<OrderStatus>(
                              onSelected: (status) async {
                                try {
                                  await ref
                                      .read(ordersRepositoryProvider)
                                      .updateStatus(order.order.id, status);
                                } on FinanceValidationException catch (error) {
                                  _snack(context, error.message);
                                }
                              },
                              itemBuilder: (context) => [
                                for (final status in const [
                                  OrderStatus.awaiting,
                                  OrderStatus.confirmed,
                                  OrderStatus.preparing,
                                  OrderStatus.ready,
                                ])
                                  PopupMenuItem(
                                    value: status,
                                    child: Text(status.label,
                                        style: const TextStyle(fontSize: 12.5)),
                                  ),
                              ],
                              child: OutlinedButton.icon(
                                onPressed: () {},
                                icon: const Icon(Icons.tune_rounded, size: 16),
                                label: const Text('تغییر وضعیت',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (!order.isConverted &&
                              order.status != OrderStatus.cancelled)
                            FilledButton.icon(
                              onPressed: () => order.order.direction == 'sale'
                                  ? _convertSale(context, ref, order)
                                  : _convertPurchase(context, ref, order),
                              icon: const Icon(Icons.receipt_rounded, size: 16),
                              label: const Text('تبدیل به فاکتور',
                                  style: TextStyle(fontSize: 11.5)),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 40),
                              ),
                            ),
                          if (!finalized) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'لغو سفارش',
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(ordersRepositoryProvider)
                                      .cancelOrder(order.order.id);
                                } on FinanceValidationException catch (error) {
                                  _snack(context, error.message);
                                }
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                              color: AppColors.warning,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  // ── ثبت سفارش/پیش‌فاکتور جدید ──
  void _showCreateSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _OrderFormSheet(),
    );
  }

  // ── تبدیل سفارش فروش به فاکتور واقعی ──
  Future<void> _convertSale(
    BuildContext context,
    WidgetRef ref,
    OrderDetailView order,
  ) async {
    final persons = ref.read(activePersonsProvider);
    final accounts = ref.read(activeFinancialAccountsProvider);
    final items = [
      for (final item in order.items)
        SaleItemInput(
          productId: item.item.productId,
          quantity: item.item.quantity,
          unitPrice: item.item.unitPrice,
        ),
    ];
    String? customerId;
    String? accountId;
    var paidFull = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('تبدیل به فاکتور فروش'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: customerId,
                isExpanded: true,
                hint: const Text('مشتری *'),
                items: [
                  for (final person in persons)
                    DropdownMenuItem(value: person.id, child: Text(person.name)),
                ],
                onChanged: (value) => setDialogState(() => customerId = value),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                value: paidFull,
                onChanged: accounts.isEmpty
                    ? null
                    : (value) => setDialogState(() => paidFull = value),
                title: const Text('دریافت کامل وجه',
                    style: TextStyle(fontSize: 12.5)),
                subtitle: accounts.isEmpty
                    ? const Text('ابتدا حساب مالی بسازید.',
                        style: TextStyle(fontSize: 10.5))
                    : const Text('در غیر این صورت نسیه ثبت می‌شود.',
                        style: TextStyle(fontSize: 10.5)),
                activeColor: AppColors.navy,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: customerId == null
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: const Text('صدور فاکتور'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || customerId == null) return;
    try {
      final invoiceId =
          await ref.read(ordersRepositoryProvider).convertToSaleInvoice(
                orderId: order.order.id,
                sales: ref.read(salesRepositoryProvider),
                input: SaleInvoiceInput(
                  items: items,
                  customerId: customerId,
                  date: DateTime.now(),
                  paidAmount: paidFull ? _orderTotal(order) : 0,
                  financialAccountId: paidFull && accounts.isNotEmpty
                      ? accounts.first.account.id
                      : null,
                  paymentMethod: paidFull ? PaymentMethod.cash : null,
                  notes:
                      'صادرشده از سفارش شماره ${toFa(order.order.orderNumber.toString())}',
                ),
              );
      if (context.mounted) {
        _snack(context, 'فاکتور فروش صادر شد؛ انبار و اسناد به‌روزرسانی شد.');
        context.push('/sales/invoice/$invoiceId');
      }
    } on FinanceValidationException catch (error) {
      _snack(context, error.message);
    } catch (_) {
      _snack(context, 'تبدیل سفارش انجام نشد.');
    }
  }

  // ── تبدیل سفارش خرید به فاکتور واقعی ──
  Future<void> _convertPurchase(
    BuildContext context,
    WidgetRef ref,
    OrderDetailView order,
  ) async {
    final persons = ref.read(activePersonsProvider);
    final accounts = ref.read(activeFinancialAccountsProvider);
    final items = [
      for (final item in order.items)
        PurchaseItemInput(
          productId: item.item.productId,
          quantity: item.item.quantity,
          unitPrice: item.item.unitPrice,
        ),
    ];
    String? supplierId;
    String? accountId;
    var paidFull = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('تبدیل به فاکتور خرید'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: supplierId,
                isExpanded: true,
                hint: const Text('تأمین‌کننده *'),
                items: [
                  for (final person in persons)
                    DropdownMenuItem(value: person.id, child: Text(person.name)),
                ],
                onChanged: (value) => setDialogState(() => supplierId = value),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                value: paidFull,
                onChanged: accounts.isEmpty
                    ? null
                    : (value) => setDialogState(() => paidFull = value),
                title: const Text('پرداخت کامل وجه',
                    style: TextStyle(fontSize: 12.5)),
                subtitle: accounts.isEmpty
                    ? const Text('ابتدا حساب مالی بسازید.',
                        style: TextStyle(fontSize: 10.5))
                    : const Text('در غیر این صورت نسیه ثبت می‌شود.',
                        style: TextStyle(fontSize: 10.5)),
                activeColor: AppColors.navy,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: supplierId == null
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: const Text('صدور فاکتور خرید'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || supplierId == null) return;
    try {
      await ref.read(ordersRepositoryProvider).convertToPurchase(
            orderId: order.order.id,
            purchases: ref.read(purchasesRepositoryProvider),
            input: PurchaseInvoiceInput(
              items: items,
              supplierId: supplierId,
              date: DateTime.now(),
              paidAmount: paidFull ? _orderTotal(order) : 0,
              financialAccountId: paidFull && accounts.isNotEmpty
                  ? accounts.first.account.id
                  : null,
              paymentMethod: paidFull ? PaymentMethod.cash : null,
              notes:
                  'صادرشده از سفارش شماره ${toFa(order.order.orderNumber.toString())}',
            ),
          );
      if (context.mounted) {
        _snack(context, 'فاکتور خرید صادر شد؛ انبار و اسناد به‌روزرسانی شد.');
      }
    } on FinanceValidationException catch (error) {
      _snack(context, error.message);
    } catch (_) {
      _snack(context, 'تبدیل سفارش انجام نشد.');
    }
  }

  int _orderTotal(OrderDetailView order) =>
      order.items.fold(0, (sum, item) => sum + item.item.lineTotal);
}

// ─────────────────────────────────────────────────────────────
// فرم ثبت سفارش/پیش‌فاکتور
// ─────────────────────────────────────────────────────────────
class _OrderFormSheet extends ConsumerStatefulWidget {
  const _OrderFormSheet();

  @override
  ConsumerState<_OrderFormSheet> createState() => _OrderFormSheetState();
}

class _OrderRow {
  String? productId;
  final TextEditingController qty = TextEditingController(text: '1');
  final TextEditingController price = TextEditingController();
}

class _OrderFormSheetState extends ConsumerState<_OrderFormSheet> {
  final List<_OrderRow> _rows = [_OrderRow()];
  String? _personId;
  bool _isProforma = false;
  bool _isPurchase = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final row in _rows) {
      row.qty.dispose();
      row.price.dispose();
    }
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

  Future<void> _pickProduct(int index) async {
    final products = ref.read(productsWithStockProvider).valueOrNull ??
        const <ProductWithStock>[];
    final active = products.where((p) => p.product.isActive).toList();
    if (active.isEmpty) {
      _snack('ابتدا از بخش انبار کالا ثبت کنید.');
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: active.length,
            itemBuilder: (sheetContext, i) => ListTile(
              title: Text(active[i].product.name,
                  style: const TextStyle(fontSize: 13)),
              onTap: () => Navigator.pop(sheetContext, active[i].product.id),
            ),
          ),
        ),
      ),
    );
    if (selected == null) return;
    setState(() {
      _rows[index].productId = selected;
      final product =
          active.firstWhere((p) => p.product.id == selected).product;
      if ((faToInt(_rows[index].price.text) ?? 0) == 0) {
        _rows[index].price.text =
            (_isPurchase ? product.purchasePrice : product.salePrice).toString();
      }
    });
  }

  Future<void> _submit() async {
    final items = <OrderItemInput>[];
    for (final row in _rows) {
      if (row.productId == null) {
        _snack('کالای هر ردیف را انتخاب کنید.');
        return;
      }
      final qty = _parseQty(row.qty.text) ?? 0;
      final price = faToInt(row.price.text) ?? 0;
      if (qty <= 0 || price <= 0) {
        _snack('تعداد و قیمت هر ردیف را درست وارد کنید.');
        return;
      }
      items.add(OrderItemInput(
          productId: row.productId!, quantity: qty, unitPrice: price));
    }
    setState(() => _saving = true);
    try {
      await ref.read(ordersRepositoryProvider).createOrder(OrderInput(
            direction: _isPurchase ? 'purchase' : 'sale',
            kind: _isProforma ? 'proforma' : 'order',
            items: items,
            personId: _personId,
            date: DateTime.now(),
          ));
      if (mounted) {
        _snack('سفارش ثبت شد؛ تا تبدیل به فاکتور، اثری بر انبار و حسابداری ندارد.');
        Navigator.pop(context);
      }
    } on FinanceValidationException catch (error) {
      _snack(error.message);
    } catch (_) {
      _snack('ثبت سفارش انجام نشد.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final persons = ref.watch(activePersonsProvider);
    return SafeArea(
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'سفارش / پیش‌فاکتور جدید',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('سفارش فروش'),
                      selected: !_isPurchase && !_isProforma,
                      showCheckmark: false,
                      selectedColor: AppColors.infoSoft,
                      onSelected: (_) => setState(() {
                        _isPurchase = false;
                        _isProforma = false;
                      }),
                    ),
                    ChoiceChip(
                      label: const Text('پیش‌فاکتور فروش'),
                      selected: !_isPurchase && _isProforma,
                      showCheckmark: false,
                      selectedColor: AppColors.infoSoft,
                      onSelected: (_) => setState(() {
                        _isPurchase = false;
                        _isProforma = true;
                      }),
                    ),
                    ChoiceChip(
                      label: const Text('سفارش خرید'),
                      selected: _isPurchase,
                      showCheckmark: false,
                      selectedColor: AppColors.infoSoft,
                      onSelected: (_) => setState(() {
                        _isPurchase = true;
                        _isProforma = false;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _personId,
                  isExpanded: true,
                  hint: Text(
                      _isPurchase ? 'تأمین‌کننده (اختیاری)' : 'مشتری (اختیاری)'),
                  items: [
                    for (final person in persons)
                      DropdownMenuItem(
                          value: person.id, child: Text(person.name)),
                  ],
                  onChanged: (value) => setState(() => _personId = value),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < _rows.length; i++) ...[
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => _pickProduct(i),
                          child: InputDecorator(
                            decoration: const InputDecoration(labelText: 'کالا'),
                            child: Text(
                              _productName(_rows[i].productId),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _rows[i].productId == null
                                    ? AppColors.textSecondary
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 70,
                        child: TextFormField(
                          controller: _rows[i].qty,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'تعداد'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 96,
                        child: TextFormField(
                          controller: _rows[i].price,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'قیمت'),
                        ),
                      ),
                      IconButton(
                        onPressed: _rows.length > 1
                            ? () => setState(() => _rows.removeAt(i))
                            : null,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        color: AppColors.warning,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  onPressed: () => setState(() => _rows.add(_OrderRow())),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('افزودن کالا'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(_saving ? '...' : 'ثبت سفارش'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _productName(String? productId) {
    if (productId == null) return 'انتخاب کالا';
    final products = ref.read(productsWithStockProvider).valueOrNull ??
        const <ProductWithStock>[];
    return products
            .where((p) => p.product.id == productId)
            .map((p) => p.product.name)
            .firstOrNull ??
        'کالا';
  }
}
