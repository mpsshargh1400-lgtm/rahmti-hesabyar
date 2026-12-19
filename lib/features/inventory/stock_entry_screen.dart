import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// صفحه ثبت ورود کالا به انبار (ورود دستی یا برگشت کالا)
class StockEntryScreen extends ConsumerStatefulWidget {
  const StockEntryScreen({super.key, this.preselectedProductId});

  final String? preselectedProductId;

  @override
  ConsumerState<StockEntryScreen> createState() => _StockEntryScreenState();
}

class _StockEntryScreenState extends ConsumerState<StockEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();
  final _unitPriceController = TextEditingController();
  final _noteController = TextEditingController();
  String? _productId;
  EntryOperation _operation = EntryOperation.manual;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _productId = widget.preselectedProductId;
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _unitPriceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 730)),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (_productId == null) {
      _snack('کالا را انتخاب کنید.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final qty = faToDouble(_qtyController.text) ?? 0;
    if (qty <= 0) {
      _snack('تعداد ورودی باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(inventoryRepositoryProvider).registerEntry(
            productId: _productId!,
            quantity: qty,
            operation: _operation,
            unitPrice: faToInt(_unitPriceController.text),
            date: _date,
            note:
                _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
          );
      if (mounted) {
        _snack('ورود کالا ثبت شد.');
        context.pop();
      }
    } on ArgumentError catch (e) {
      _snack(e.message?.toString() ?? 'ورودی نامعتبر است.');
    } catch (_) {
      _snack('ثبت ورود انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsWithStockProvider).valueOrNull ??
        const <ProductWithStock>[];
    final active = products.where((p) => p.isActive).toList();

    if (active.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('ورود کالا'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'هنوز کالایی ثبت نشده است',
                subtitle: 'برای ثبت ورود کالا، اول یک کالا بسازید.',
              ),
              ElevatedButton.icon(
                onPressed: () => context.push('/inventory/new-product'),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('افزودن کالای جدید'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('ورود کالا'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                value: _productId,
                isExpanded: true,
                hint: const Text('انتخاب کالا', style: TextStyle(fontSize: 13)),
                items: [
                  for (final p in active)
                    DropdownMenuItem(
                      value: p.product.id,
                      child: Text(
                        p.product.code == null
                            ? p.product.name
                            : '${p.product.name} (کد ${toFa(p.product.code!)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _productId = value),
                decoration: const InputDecoration(labelText: 'کالا *'),
                validator: (value) => value == null ? 'کالا را انتخاب کنید.' : null,
              ),
              const SizedBox(height: 14),
              SegmentedButton<EntryOperation>(
                segments: const [
                  ButtonSegment(value: EntryOperation.manual, label: Text('ورود دستی')),
                  ButtonSegment(value: EntryOperation.returned, label: Text('برگشت کالا')),
                ],
                selected: {_operation},
                onSelectionChanged: (selection) =>
                    setState(() => _operation = selection.first),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _qtyController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'تعداد ورودی *',
                  helperText: 'می‌توانید عدد اعشاری وارد کنید (مثل ۲٫۵ کیلوگرم)',
                ),
                validator: (value) {
                  final v = faToDouble(value);
                  if (v == null || v <= 0) return 'تعداد را درست وارد کنید.';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _unitPriceController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'قیمت خرید واحد (تومان)',
                  hintText: 'اختیاری',
                ),
                validator: (value) {
                  final v = faToInt(value);
                  if (v != null && v < 0) return 'قیمت نمی‌تواند منفی باشد.';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'تاریخ ورود',
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    suffixIcon: const Icon(Icons.calendar_month_rounded,
                        color: AppColors.textSecondary),
                  ),
                  child: Text(
                    formatJalaliShort(_date),
                    style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _noteController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'توضیحات',
                  hintText: 'اختیاری',
                ),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? '...' : 'ثبت نهایی ورود'),
              ),
              const SizedBox(height: 8),
              const Text(
                'پس از تأیید، گردش ورود ثبت و موجودی کالا افزایش می‌یابد.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
