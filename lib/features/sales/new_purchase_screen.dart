import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/purchases_repository.dart';
import '../finance/finance_form_widgets.dart';

import '../../data/finance_models.dart';
/// ثبت خرید جدید: فاکتور چندکالایی از تأمین‌کننده با تخفیف، مالیات و
/// هزینه حمل. هزینه‌های مستقیم به بهای تمام‌شده کالاها تخصیص می‌یابند
/// و ثبت نهایی اتمیک است: گردش ورود انبار + سند دوطرفه + بدهی تأمین‌کننده.
class NewPurchaseScreen extends ConsumerStatefulWidget {
  const NewPurchaseScreen({super.key});

  @override
  ConsumerState<NewPurchaseScreen> createState() => _NewPurchaseScreenState();
}

class _ItemRow {
  String? productId;
  final TextEditingController qty = TextEditingController(text: '1');
  final TextEditingController price = TextEditingController();
}

enum _PayMode { full, partial, none }

extension _PayModeX on _PayMode {
  String get label => switch (this) {
        _PayMode.full => 'پرداخت کامل',
        _PayMode.partial => 'پرداخت جزئی',
        _PayMode.none => 'نسیه (پرداخت بعداً)',
      };
}

class _NewPurchaseScreenState extends ConsumerState<NewPurchaseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _discountController = TextEditingController();
  final _taxController = TextEditingController();
  final _shippingController = TextEditingController();
  final _partialController = TextEditingController();
  final _supplierInvoiceController = TextEditingController();
  final _notesController = TextEditingController();
  final List<_ItemRow> _items = [_ItemRow()];
  String? _supplierId;
  String? _accountId;
  PaymentMethod _method = PaymentMethod.cash;
  _PayMode _mode = _PayMode.full;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    for (final item in _items) {
      item.qty.dispose();
      item.price.dispose();
    }
    _discountController.dispose();
    _taxController.dispose();
    _shippingController.dispose();
    _partialController.dispose();
    _supplierInvoiceController.dispose();
    _notesController.dispose();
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

  int get _subtotal {
    var sum = 0;
    for (final item in _items) {
      if (item.productId == null) continue;
      final qty = _parseQty(item.qty.text) ?? 0;
      final price = faToInt(item.price.text) ?? 0;
      sum += (qty * price).round();
    }
    return sum;
  }

  int get _invoiceDiscount =>
      (faToInt(_discountController.text) ?? 0).clamp(0, _subtotal);

  int get _taxAmount => faToInt(_taxController.text) ?? 0;

  int get _shipping => faToInt(_shippingController.text) ?? 0;

  int get _total => _subtotal - _invoiceDiscount + _taxAmount + _shipping;

  int get _paid {
    switch (_mode) {
      case _PayMode.full:
        return _total;
      case _PayMode.partial:
        final value = faToInt(_partialController.text) ?? 0;
        return value.clamp(0, _total);
      case _PayMode.none:
        return 0;
    }
  }

  void _addRow() => setState(() => _items.add(_ItemRow()));

  void _removeRow(int index) {
    setState(() {
      final item = _items.removeAt(index);
      item.qty.dispose();
      item.price.dispose();
    });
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
      builder: (context) => _ProductPicker(products: active),
    );
    if (selected == null) return;
    setState(() {
      _items[index].productId = selected;
      final product =
          active.firstWhere((p) => p.product.id == selected).product;
      final current = faToInt(_items[index].price.text);
      if (current == null || current == 0) {
        _items[index].price.text = product.purchasePrice.toString();
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final rawItems = <(String, double, int)>[];
    for (final row in _items) {
      if (row.productId == null) {
        _snack('برای هر ردیف، کالا را انتخاب کنید.');
        return;
      }
      final qty = _parseQty(row.qty.text) ?? 0;
      final price = faToInt(row.price.text) ?? 0;
      if (qty <= 0) {
        _snack('تعداد کالا باید بیشتر از صفر باشد.');
        return;
      }
      if (price <= 0) {
        _snack('قیمت خرید هر کالا را وارد کنید.');
        return;
      }
      rawItems.add((row.productId!, qty, price));
    }
    final subtotal = _subtotal;
    if (subtotal <= 0) {
      _snack('مبلغ فاکتور باید بیشتر از صفر باشد.');
      return;
    }
    final paid = _paid;
    if (_mode == _PayMode.partial && (faToInt(_partialController.text) ?? 0) <= 0) {
      _snack('مبلغ پرداخت جزئی را وارد کنید.');
      return;
    }
    if (paid > 0 && _accountId == null) {
      _snack('حساب پرداخت‌کننده وجه را انتخاب کنید.');
      return;
    }
    final unpaid = _total - paid;
    if (unpaid > 0 && _supplierId == null) {
      _snack('برای خرید نسیه ابتدا تأمین‌کننده را انتخاب کنید.');
      return;
    }

    // تخصیص شفاف مالیات کل بین ردیف‌ها به نسبت مبلغ هر ردیف
    final items = <PurchaseItemInput>[];
    if (_taxAmount > 0) {
      var distributed = 0;
      for (var i = 0; i < rawItems.length; i++) {
        final share = rawItems[i].$3 * rawItems[i].$2 / subtotal;
        var shareTax = ((_taxAmount * share) * rawItems[i].$2).round();
        if (i == rawItems.length - 1) {
          shareTax = _taxAmount - distributed;
        }
        distributed += shareTax;
        items.add(PurchaseItemInput(
          productId: rawItems[i].$1,
          quantity: rawItems[i].$2,
          unitPrice: rawItems[i].$3,
          lineTax: shareTax,
        ));
      }
    } else {
      items.addAll([
        for (final (productId, qty, price) in rawItems)
          PurchaseItemInput(productId: productId, quantity: qty, unitPrice: price),
      ]);
    }

    setState(() => _saving = true);
    try {
      await ref.read(purchasesRepositoryProvider).createPurchase(
            PurchaseInvoiceInput(
              items: items,
              supplierId: _supplierId,
              supplierInvoiceNumber: _supplierInvoiceController.text.trim(),
              invoiceDiscount: _invoiceDiscount,
              shippingCost: _shipping,
              paidAmount: paid,
              financialAccountId: paid > 0 ? _accountId : null,
              paymentMethod: paid > 0 ? _method : null,
              date: _date,
              notes: _notesController.text.trim(),
              allowNegativeBalance:
                  ref.read(negativeBalanceAllowedProvider).valueOrNull ?? false,
            ),
          );
      if (mounted) {
        _snack('خرید ثبت شد؛ موجودی انبار، بهای تمام‌شده و اسناد به‌روزرسانی شد.');
        context.pop();
      }
    } on FinanceValidationException catch (error) {
      _snack(error.message);
    } catch (_) {
      _snack('ثبت خرید انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final persons = ref.watch(activePersonsProvider);
    final accounts = ref.watch(activeFinancialAccountsProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('خرید جدید'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // ── ردیف‌های کالا ──
            for (var i = 0; i < _items.length; i++) _itemCard(i),
            OutlinedButton.icon(
              onPressed: _addRow,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('افزودن کالا'),
            ),
            const SizedBox(height: 16),

            // ── تأمین‌کننده و فاکتور او ──
            PersonDropdown(
              persons: persons,
              value: _supplierId,
              onChanged: (value) => setState(() => _supplierId = value),
              label: 'تأمین‌کننده (برای خرید نسیه لازم است)',
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FinanceDateField(
                    label: 'تاریخ خرید',
                    date: _date,
                    onChanged: (value) => setState(() => _date = value),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _supplierInvoiceController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'شماره فاکتور تأمین‌کننده',
                      hintText: 'اختیاری — جلوی ثبت دوباره را می‌گیرد',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _discountController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'تخفیف کل (تومان)',
                      hintText: '۰',
                    ),
                    validator: (value) {
                      final v = faToInt(value) ?? 0;
                      if (v < 0) return 'تخفیف منفی مجاز نیست.';
                      if (v > _subtotal) return 'تخفیف بیشتر از مبلغ کالاها است.';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _taxController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'مالیات (تومان)',
                      hintText: '۰',
                    ),
                    validator: (value) {
                      final v = faToInt(value) ?? 0;
                      if (v < 0) return 'مالیات منفی مجاز نیست.';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _shippingController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'هزینه حمل (تومان)',
                      hintText: '۰',
                    ),
                    validator: (value) {
                      final v = faToInt(value) ?? 0;
                      if (v < 0) return 'هزینه حمل منفی مجاز نیست.';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── جمع فاکتور ──
            _summaryTile('جمع کالاها', formatMoney(_subtotal)),
            if (_invoiceDiscount > 0)
              _summaryTile('تخفیف کل', '− ${formatMoney(_invoiceDiscount)}'),
            if (_taxAmount > 0) _summaryTile('مالیات', '+ ${formatMoney(_taxAmount)}'),
            if (_shipping > 0) _summaryTile('هزینه حمل', '+ ${formatMoney(_shipping)}'),
            _summaryTile('مبلغ فاکتور', formatMoney(_total), bold: true),
            const SizedBox(height: 6),
            const Text(
              'حمل و مالیات بین کالاها تخصیص می‌شود و بهای تمام‌شده آن‌ها را بالا می‌برد.',
              style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),

            // ── پرداخت ──
            const Align(
              alignment: Alignment.centerRight,
              child: Text('وضعیت پرداخت',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mode in _PayMode.values)
                  ChoiceChip(
                    label: Text(mode.label),
                    selected: _mode == mode,
                    showCheckmark: false,
                    selectedColor: AppColors.infoSoft,
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color:
                          _mode == mode ? AppColors.navy : AppColors.textSecondary,
                    ),
                    onSelected: (_) => setState(() => _mode = mode),
                  ),
              ],
            ),
            if (_mode == _PayMode.partial) ...[
              const SizedBox(height: 12),
              AmountField(
                controller: _partialController,
                label: 'مبلغ پرداخت‌شده (تومان)',
                validator: (value) {
                  final v = faToInt(value);
                  if (v == null || v <= 0) return 'مبلغ پرداخت‌شده را وارد کنید.';
                  if (v > _total) return 'بیشتر از مبلغ فاکتور است.';
                  return null;
                },
              ),
            ],
            if (_paid > 0) ...[
              const SizedBox(height: 14),
              AccountDropdown(
                accounts: accounts,
                value: _accountId,
                onChanged: (value) => setState(() => _accountId = value),
                label: 'حساب پرداخت‌کننده',
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('روش پرداخت',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              MethodChips(
                selected: _method,
                onChanged: (method) => setState(() => _method = method),
              ),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'توضیحات',
                hintText: 'اختیاری',
              ),
            ),
            const SizedBox(height: 12),
            _summaryTile('مانده (بدهی به تأمین‌کننده)', formatMoney(_total - _paid)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? '...' : 'ثبت خرید'),
            ),
            const SizedBox(height: 8),
            const Text(
              'با ثبت خرید، ورود کالا به انبار و سند حسابداری متوازن (موجودی در برابر وجه/بدهی) ثبت می‌شود.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemCard(int index) {
    final products =
        ref.watch(productsWithStockProvider).valueOrNull ?? const <ProductWithStock>[];
    final row = _items[index];
    final selected = products
        .where((p) => p.product.id == row.productId)
        .cast<ProductWithStock>()
        .toList();
    final product = selected.isEmpty ? null : selected.first;
    final qty = _parseQty(row.qty.text) ?? 0;
    final price = faToInt(row.price.text) ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _pickProduct(index),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'کالا',
                filled: true,
                fillColor: AppColors.surface,
                suffixIcon: const Icon(
                  Icons.arrow_drop_down_rounded,
                  color: AppColors.textSecondary,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
              child: Text(
                product?.product.name ?? 'انتخاب کالا',
                style: TextStyle(
                  fontSize: 13,
                  color: product == null
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: row.qty,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'تعداد'),
                  validator: (value) {
                    final v = _parseQty(value ?? '');
                    if (v == null || v <= 0) return 'تعداد را وارد کنید.';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: row.price,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration:
                      const InputDecoration(labelText: 'قیمت خرید واحد (تومان)'),
                  validator: (value) {
                    final v = faToInt(value);
                    if (v == null || v <= 0) return 'قیمت را وارد کنید.';
                    return null;
                  },
                ),
              ),
              IconButton(
                onPressed: _items.length > 1 ? () => _removeRow(index) : null,
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                color: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${formatMoney((qty * price).round())} تومان',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryTile(String label, String value, {bool bold = false}) {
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
              color: bold ? AppColors.navy : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// انتخاب کالا از فهرست با جست‌وجو
class _ProductPicker extends StatefulWidget {
  const _ProductPicker({required this.products});

  final List<ProductWithStock> products;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.products.where((p) {
      if (_query.trim().isEmpty) return true;
      final query = enDigits(_query).trim();
      return p.product.name.contains(_query.trim()) ||
          (p.product.code ?? '').contains(query);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                hintText: 'جست‌وجوی نام یا کد کالا',
                prefixIcon:
                    Icon(Icons.search_rounded, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'کالایی پیدا نشد.',
                        style: TextStyle(
                            fontSize: 12.5, color: AppColors.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return ListTile(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          title: Text(
                            item.product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                          subtitle: Text(
                            'قیمت خرید ثبت‌شده: ${formatMoney(item.product.purchasePrice, withUnit: false)}',
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          onTap: () =>
                              Navigator.pop(context, item.product.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
