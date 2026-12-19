import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// صفحه ثبت خروج کالا از انبار (مصرف داخلی، ضایعات، خروج دستی، سایر)
class StockExitScreen extends ConsumerStatefulWidget {
  const StockExitScreen({super.key, this.preselectedProductId});

  final String? preselectedProductId;

  @override
  ConsumerState<StockExitScreen> createState() => _StockExitScreenState();
}

class _StockExitScreenState extends ConsumerState<StockExitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();
  final _noteController = TextEditingController();
  String? _productId;
  ExitReason _reason = ExitReason.internalUse;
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
      _snack('تعداد خروجی باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(inventoryRepositoryProvider).registerExit(
            productId: _productId!,
            quantity: qty,
            reason: _reason,
            date: _date,
            note:
                _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
          );
      if (mounted) {
        _snack('خروج کالا ثبت شد.');
        context.pop();
      }
    } on InsufficientStockException catch (e) {
      _snack(e.userMessage);
    } on ArgumentError catch (e) {
      _snack(e.message?.toString() ?? 'ورودی نامعتبر است.');
    } catch (_) {
      _snack('ثبت خروج انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsWithStockProvider).valueOrNull ??
        const <ProductWithStock>[];
    final active = products.where((p) => p.isActive).toList();
    final selected = active.where((p) => p.product.id == _productId).firstOrNull;

    if (active.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('خروج کالا'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'هنوز کالایی ثبت نشده است',
                subtitle: 'برای ثبت خروج کالا، اول یک کالا بسازید.',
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
        title: const Text('خروج کالا'),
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
              const SizedBox(height: 12),
              if (selected != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.infoSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'موجودی فعلی: ${formatQty(selected.stock)} ${selected.unitName}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _qtyController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'تعداد خروجی *',
                  helperText: selected == null
                      ? null
                      : 'حداکثر: ${formatQty(selected.stock)} ${selected.unitName}',
                ),
                validator: (value) {
                  final v = faToDouble(value);
                  if (v == null || v <= 0) return 'تعداد را درست وارد کنید.';
                  if (selected != null && v > selected.stock + 1e-9) {
                    return 'موجودی کافی نیست؛ موجودی فعلی: ${formatQty(selected.stock)}';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'علت خروج',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final reason in ExitReason.values)
                    ChoiceChip(
                      label: Text(reason.label),
                      selected: _reason == reason,
                      showCheckmark: false,
                      selectedColor: AppColors.warningSoft,
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color:
                            _reason == reason ? AppColors.warning : AppColors.textSecondary,
                      ),
                      onSelected: (_) => setState(() => _reason = reason),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'تاریخ',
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
                child: Text(_saving ? '...' : 'ثبت نهایی خروج'),
              ),
              const SizedBox(height: 8),
              const Text(
                'خروج ناشی از فروش، بعداً به ماژول فروش متصل می‌شود.',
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
