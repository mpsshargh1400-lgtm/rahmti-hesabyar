import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/sales_repository.dart';
import '../finance/finance_form_widgets.dart';

/// ثبت فروش جدید: فاکتور چندکالایی با تخفیف (درصدی/ثبت‌شده)، مالیات،
/// پرداخت کامل/جزئی/نسیه، کنترل سقف اعتبار مشتری و هشدار فروش زیر
/// بهای تمام‌شده. ثبت نهایی اتمیک است: گردش خروج انبار + سند دوطرفه.
class NewSaleScreen extends ConsumerStatefulWidget {
  const NewSaleScreen({super.key});

  @override
  ConsumerState<NewSaleScreen> createState() => _NewSaleScreenState();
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
        _PayMode.partial => 'پرداخت جزئی (ترکیبی)',
        _PayMode.none => 'نسیه (پرداخت بعداً)',
      };
}

enum _DiscountMode { amount, percent }

class _NewSaleScreenState extends ConsumerState<NewSaleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _discountController = TextEditingController();
  final _taxController = TextEditingController();
  final _partialController = TextEditingController();
  final _notesController = TextEditingController();
  final List<_ItemRow> _items = [_ItemRow()];
  String? _customerId;
  String? _accountId;
  PaymentMethod _method = PaymentMethod.cash;
  _PayMode _mode = _PayMode.full;
  _DiscountMode _discountMode = _DiscountMode.amount;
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
    _partialController.dispose();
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

  int get _discount {
    final raw = faToInt(_discountController.text) ?? 0;
    final subtotal = _subtotal;
    if (_discountMode == _DiscountMode.percent) {
      final percent = raw.clamp(0, 100);
      return ((subtotal * percent) / 100).round();
    }
    return raw.clamp(0, subtotal);
  }

  int get _taxAmount => faToInt(_taxController.text) ?? 0;

  int get _total => _subtotal - _discount + _taxAmount;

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
        _items[index].price.text = product.salePrice.toString();
      }
    });
  }

  /// هشدار فروش زیر بهای تمام‌شده — فقط با تأیید صریح کاربر (بند ۹)
  Future<bool> _confirmBelowCost() async {
    final inventory = ref.read(inventoryRepositoryProvider);
    final products = ref.read(productsWithStockProvider).valueOrNull ??
        const <ProductWithStock>[];
    final below = <String>[];
    for (final row in _items) {
      if (row.productId == null) continue;
      final price = faToInt(row.price.text) ?? 0;
      if (price <= 0) continue;
      final avg = (await inventory.weightedAverageCost(row.productId!)).round();
      if (avg > 0 && price < avg) {
        final matches = products
            .where((p) => p.product.id == row.productId)
            .map((p) => p.product.name)
            .toList();
        final name = matches.isEmpty ? 'کالا' : matches.first;
        below.add(
            '$name — قیمت: ${formatMoney(price)} / بهای تمام‌شده: ${formatMoney(avg)}');
      }
    }
    if (below.isEmpty) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('فروش زیر بهای تمام‌شده'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'قیمت فروش برخی کالاها کمتر از بهای تمام‌شده آن‌ها است:',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 8),
            for (final line in below)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $line', style: const TextStyle(fontSize: 11.5)),
              ),
            const SizedBox(height: 8),
            const Text('ادامه فروش زیر بهای تمام‌شده را تأیید می‌کنید؟',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأیید و ثبت فروش'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  /// هشدار عبور از سقف اعتبار — ادامه فقط با تأیید و ثبت دلیل (بند ۱۰)
  Future<String?> _confirmOverCredit(int unpaid) async {
    final persons = ref.read(activePersonsProvider);
    final matches = persons.where((p) => p.id == _customerId).toList();
    if (matches.isEmpty) return null;
    final customer = matches.first;
    if (customer.creditLimit == null || customer.creditLimit! <= 0) {
      return null; // سقفی تعیین نشده
    }
    final balances =
        ref.read(personBalancesProvider).valueOrNull ?? const <PersonBalance>[];
    final debtMatches = balances
        .where((b) => b.person.id == _customerId)
        .map((b) => b.balance)
        .toList();
    final currentDebt = debtMatches.isEmpty ? 0 : debtMatches.first;
    final wouldBe = currentDebt + unpaid;
    if (wouldBe <= customer.creditLimit!) return null;
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('عبور از سقف اعتبار'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'سقف اعتبار «${customer.name}»: ${formatMoney(customer.creditLimit!)}',
              style: const TextStyle(fontSize: 12.5),
            ),
            Text(
              'بدهی فعلی: ${formatMoney(currentDebt)}',
              style: const TextStyle(fontSize: 12.5),
            ),
            Text(
              'بدهی پس از این فروش: ${formatMoney(wouldBe)}',
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.warning),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'دلیل ادامه فروش (ثبت می‌شود)',
                hintText: 'مثلاً مشتری قدیمی و خوش‌حساب',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ادامه با تأیید'),
          ),
        ],
      ),
    );
    if (confirmed != true) return null;
    return reasonController.text.trim();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final items = <SaleItemInput>[];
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
        _snack('قیمت فروش هر کالا را وارد کنید.');
        return;
      }
      items.add(SaleItemInput(
          productId: row.productId!, quantity: qty, unitPrice: price));
    }
    final total = _total;
    if (total <= 0) {
      _snack('مبلغ فاکتور باید بیشتر از صفر باشد.');
      return;
    }
    final paid = _paid;
    if (_mode == _PayMode.partial && (faToInt(_partialController.text) ?? 0) <= 0) {
      _snack('مبلغ پرداخت جزئی را وارد کنید.');
      return;
    }
    if (paid > 0 && _accountId == null) {
      _snack('حساب دریافت‌کننده وجه را انتخاب کنید.');
      return;
    }
    final unpaid = total - paid;
    if (unpaid > 0 && _customerId == null) {
      _snack('برای فروش نسیه ابتدا مشتری را انتخاب کنید.');
      return;
    }

    // هشدار فروش زیر بهای تمام‌شده
    if (!await _confirmBelowCost()) return;

    // کنترل سقف اعتبار
    String? overCreditReason;
    if (unpaid > 0) {
      overCreditReason = await _confirmOverCredit(unpaid);
      if (overCreditReason == null && _isOverCredit(unpaid)) return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(salesRepositoryProvider).createInvoice(SaleInvoiceInput(
            items: items,
            customerId: _customerId,
            discount: _discount,
            taxAmount: _taxAmount,
            paidAmount: paid,
            financialAccountId: paid > 0 ? _accountId : null,
            paymentMethod: paid > 0 ? _method : null,
            date: _date,
            notes: overCreditReason == null || overCreditReason.isEmpty
                ? _notesController.text.trim()
                : _mergeNotes(_notesController.text.trim(),
                    'دلیل عبور از سقف اعتبار: $overCreditReason'),
            allowOverCredit: overCreditReason != null,
          ));
      if (mounted) {
        _snack('فروش ثبت شد؛ موجودی انبار و اسناد حسابداری به‌روزرسانی شد.');
        context.pop();
      }
    } on FinanceValidationException catch (error) {
      _snack(error.message);
    } catch (_) {
      _snack('ثبت فروش انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _isOverCredit(int unpaid) {
    final persons = ref.read(activePersonsProvider);
    final matches = persons.where((p) => p.id == _customerId).toList();
    if (matches.isEmpty) return false;
    final customer = matches.first;
    if (customer.creditLimit == null || customer.creditLimit! <= 0) return false;
    final balances =
        ref.read(personBalancesProvider).valueOrNull ?? const <PersonBalance>[];
    final debtMatches = balances
        .where((b) => b.person.id == _customerId)
        .map((b) => b.balance)
        .toList();
    final currentDebt = debtMatches.isEmpty ? 0 : debtMatches.first;
    return currentDebt + unpaid > customer.creditLimit!;
  }

  String? _mergeNotes(String? base, String extra) {
    final clean = (base == null || base.isEmpty) ? null : base;
    if (clean == null) return extra;
    return '$clean — $extra';
  }

  @override
  Widget build(BuildContext context) {
    final persons = ref.watch(activePersonsProvider);
    final accounts = ref.watch(activeFinancialAccountsProvider);
    final customerMatches =
        persons.where((p) => p.id == _customerId).toList();
    final customer = customerMatches.isEmpty ? null : customerMatches.first;
    final balances =
        ref.watch(personBalancesProvider).valueOrNull ?? const <PersonBalance>[];
    final debtMatches = balances
        .where((b) => b.person.id == _customerId)
        .map((b) => b.balance)
        .toList();
    final customerDebt = debtMatches.isEmpty ? 0 : debtMatches.first;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('فروش جدید'),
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

            // ── مشتری (با نمایش اعتبار) ──
            PersonDropdown(
              persons: persons,
              value: _customerId,
              onChanged: (value) => setState(() => _customerId = value),
              label: 'مشتری (اختیاری — برای فروش نسیه لازم است)',
            ),
            if (customer != null &&
                customer.creditLimit != null &&
                customer.creditLimit! > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'سقف اعتبار: ${formatMoney(customer.creditLimit!)} — بدهی فعلی: ${formatMoney(customerDebt)} — باقی‌مانده: ${formatMoney((customer.creditLimit! - customerDebt).clamp(0, 1 << 31))}',
                  style: const TextStyle(
                      fontSize: 10.5, color: AppColors.textSecondary),
                ),
              ),
            const SizedBox(height: 14),

            // ── تخفیف (درصدی یا مبلغ ثابت) و تاریخ ──
            Row(
              children: [
                SizedBox(
                  width: 92,
                  child: SegmentedButton<_DiscountMode>(
                    segments: const [
                      ButtonSegment(value: _DiscountMode.amount, label: Text('مبلغ')),
                      ButtonSegment(value: _DiscountMode.percent, label: Text('درصد')),
                    ],
                    selected: {_discountMode},
                    onSelectionChanged: (selection) =>
                        setState(() => _discountMode = selection.first),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      textStyle: WidgetStatePropertyAll(
                        TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _discountController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: _discountMode == _DiscountMode.percent
                          ? 'تخفیف (٪)'
                          : 'تخفیف (تومان)',
                      hintText: '۰',
                    ),
                    validator: (value) {
                      final v = faToInt(value) ?? 0;
                      if (v < 0) return 'تخفیف منفی مجاز نیست.';
                      if (_discountMode == _DiscountMode.percent && v > 100) {
                        return 'درصد بین ۰ تا ۱۰۰.';
                      }
                      if (_discountMode == _DiscountMode.amount && v > _subtotal) {
                        return 'تخفیف بیشتر از مبلغ کالاها است.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FinanceDateField(
                    label: 'تاریخ فروش',
                    date: _date,
                    onChanged: (value) => setState(() => _date = value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _taxController,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'مالیات فاکتور (تومان) — اختیاری',
                hintText: '۰',
              ),
              validator: (value) {
                final v = faToInt(value) ?? 0;
                if (v < 0) return 'مالیات منفی مجاز نیست.';
                return null;
              },
            ),
            const SizedBox(height: 16),

            // ── جمع فاکتور ──
            _summaryTile('جمع کالاها', formatMoney(_subtotal)),
            if (_discount > 0) _summaryTile('تخفیف', '− ${formatMoney(_discount)}'),
            if (_taxAmount > 0) _summaryTile('مالیات', '+ ${formatMoney(_taxAmount)}'),
            _summaryTile('مبلغ قابل پرداخت', formatMoney(_total), bold: true),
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
                label: 'مبلغ دریافت‌شده (تومان)',
                validator: (value) {
                  final v = faToInt(value);
                  if (v == null || v <= 0) return 'مبلغ دریافت‌شده را وارد کنید.';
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
                label: 'حساب دریافت‌کننده',
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('روش دریافت',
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
            _summaryTile('مانده (نسیه)', formatMoney(_total - _paid)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? '...' : 'ثبت فروش'),
            ),
            const SizedBox(height: 8),
            const Text(
              'با ثبت فروش، خروج کالا از انبار و سند حسابداری متوازن (با بهای تمام‌شده میانگین موزون) ثبت می‌شود.',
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
          if (product != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: _StockHint(productId: product.product.id),
            ),
          ],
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
                      const InputDecoration(labelText: 'قیمت واحد (تومان)'),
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

/// نمایش موجودی واقعی، رزروشده و قابل فروش (تفکیک بند ۱۱)
class _StockHint extends ConsumerWidget {
  const _StockHint({required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sellable = ref.watch(sellableStockFamily(productId)).valueOrNull;
    final reserved = ref.watch(reservedStockFamily(productId)).valueOrNull;
    if (sellable == null || reserved == null) {
      return const Text(
        'محاسبه موجودی...',
        style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
      );
    }
    return Text(
      'قابل فروش: ${formatQty(sellable)} — رزروشده برای سفارش‌ها: ${formatQty(reserved)}',
      style: TextStyle(
        fontSize: 10.5,
        color: sellable <= 0 ? AppColors.warning : AppColors.textSecondary,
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
                            'موجودی: ${formatQty(item.stock)} ${item.unitName}',
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          trailing: Text(
                            formatMoney(item.product.salePrice, withUnit: false),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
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
