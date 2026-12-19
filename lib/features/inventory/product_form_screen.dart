import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/database/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'category_picker_sheet.dart';

import '../../data/repositories/product_repository.dart';
/// فرم ثبت و ویرایش کالا (یک فرم مشترک برای دو حالت)
/// قیمت‌ها: خرید، فروش (خرده)، عمده و حداقل قیمت فروش مجاز —
/// هر تغییر قیمت در تاریخچه قیمت ثبت می‌شود.
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});

  final String? productId;

  bool get isEdit => productId != null;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _purchaseController = TextEditingController();
  final _saleController = TextEditingController();
  final _wholesaleController = TextEditingController();
  final _minSaleController = TextEditingController();
  final _initialController = TextEditingController();
  final _minStockController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _categoryId;
  String? _unitId;
  bool _filled = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _barcodeController.dispose();
    _purchaseController.dispose();
    _saleController.dispose();
    _wholesaleController.dispose();
    _minSaleController.dispose();
    _initialController.dispose();
    _minStockController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _qtyToText(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(3).replaceAll(RegExp(r'0+$'), '');
  }

  ProductInput _collect() {
    return ProductInput(
      name: _nameController.text.trim(),
      code: _codeController.text.trim().isEmpty ? null : _codeController.text.trim(),
      barcode:
          _barcodeController.text.trim().isEmpty ? null : _barcodeController.text.trim(),
      categoryId: _categoryId,
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      unitId: _unitId!,
      purchasePrice: faToInt(_purchaseController.text) ?? 0,
      salePrice: faToInt(_saleController.text) ?? 0,
      wholesalePrice: faToInt(_wholesaleController.text) ?? 0,
      minSalePrice: faToInt(_minSaleController.text) ?? 0,
      minStock: faToDouble(_minStockController.text) ?? 0,
      initialStock: widget.isEdit ? 0 : (faToDouble(_initialController.text) ?? 0),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_unitId == null) {
      _snack('واحد اندازه‌گیری را انتخاب کنید.');
      return;
    }
    setState(() => _saving = true);
    try {
      if (widget.isEdit) {
        await ref
            .read(productRepositoryProvider)
            .updateProduct(widget.productId!, _collect());
        if (mounted) _snack('تغییرات ذخیره شد.');
      } else {
        await ref.read(productRepositoryProvider).createProduct(_collect());
        if (mounted) _snack('کالا ثبت شد.');
      }
      if (mounted) context.pop();
    } on DuplicateFieldException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitsProvider).valueOrNull ?? const <Unit>[];
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];

    // پرکردن فرم در حالت ویرایش
    if (widget.isEdit) {
      final data =
          ref.watch(productWithStockFamily(widget.productId!)).valueOrNull;
      if (data != null && !_filled) {
        _filled = true;
        _nameController.text = data.product.name;
        _codeController.text = data.product.code ?? '';
        _barcodeController.text = data.product.barcode ?? '';
        _purchaseController.text = data.product.purchasePrice.toString();
        _saleController.text = data.product.salePrice.toString();
        _wholesaleController.text = data.product.wholesalePrice.toString();
        _minSaleController.text = data.product.minSalePrice.toString();
        _minStockController.text = _qtyToText(data.product.minStock);
        _descriptionController.text = data.product.description ?? '';
        _categoryId = data.product.categoryId;
        _unitId = data.product.unitId;
      }
    }
    if (_unitId == null && units.isNotEmpty) {
      final adad = units.where((u) => u.name == 'عدد').toList();
      _unitId = adad.isNotEmpty ? adad.first.id : units.first.id;
    }

    final categoryLabel = categories
            .where((c) => c.id == _categoryId)
            .firstOrNull
            ?.name ??
        'انتخاب کنید';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.isEdit ? 'ویرایش کالا' : 'کالای جدید'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'نام کالا *',
                  hintText: 'مثلاً کاغذ A4',
                ),
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'نام کالا را وارد کنید.' : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _codeController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'کد کالا',
                        hintText: 'اختیاری',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _barcodeController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'بارکد',
                        hintText: 'اختیاری',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // دسته‌بندی
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final selected = await showCategoryPickerSheet(context);
                  if (selected != null && mounted) {
                    setState(() => _categoryId = selected);
                  }
                },
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'دسته‌بندی (اختیاری)',
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded,
                        color: AppColors.textSecondary),
                  ),
                  child: Text(
                    categoryLabel,
                    style: TextStyle(
                      fontSize: 13,
                      color: _categoryId == null
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: _unitId,
                isExpanded: true,
                items: [
                  for (final unit in units)
                    DropdownMenuItem(value: unit.id, child: Text(unit.name, style: const TextStyle(fontSize: 13))),
                ],
                onChanged: (value) => setState(() => _unitId = value),
                decoration: const InputDecoration(
                  labelText: 'واحد اندازه‌گیری *',
                ),
                validator: (value) =>
                    value == null ? 'واحد اندازه‌گیری را انتخاب کنید.' : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _purchaseController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'قیمت خرید (تومان)',
                        hintText: '۰',
                      ),
                      validator: (value) {
                        final v = faToInt(value);
                        if (v != null && v < 0) return 'قیمت نمی‌تواند منفی باشد.';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _saleController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'قیمت فروش خرده (تومان)',
                        hintText: '۰',
                      ),
                      validator: (value) {
                        final v = faToInt(value);
                        if (v != null && v < 0) return 'قیمت نمی‌تواند منفی باشد.';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _wholesaleController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'قیمت فروش عمده (تومان)',
                        hintText: '۰ = بدون قیمت عمده',
                      ),
                      validator: (value) {
                        final v = faToInt(value);
                        if (v != null && v < 0) return 'قیمت نمی‌تواند منفی باشد.';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _minSaleController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'حداقل قیمت فروش مجاز',
                        hintText: '۰ = بدون محدودیت',
                      ),
                      validator: (value) {
                        final v = faToInt(value);
                        if (v != null && v < 0) return 'قیمت نمی‌تواند منفی باشد.';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'فروش کمتر از «حداقل قیمت فروش مجاز» مسدود می‌شود؛ فروش کمتر از بهای تمام‌شده با هشدار و تأیید شما ممکن است.',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (!widget.isEdit)
                    Expanded(
                      child: TextFormField(
                        controller: _initialController,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'موجودی اولیه',
                          hintText: '۰',
                        ),
                        validator: (value) {
                          final v = faToDouble(value);
                          if (v != null && v < 0) return 'موجودی نمی‌تواند منفی باشد.';
                          return null;
                        },
                      ),
                    )
                  else
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Text(
                          'برای تغییر موجودی از ورود/خروج/اصلاح موجودی استفاده کنید.',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                            height: 1.6,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _minStockController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'حداقل موجودی هشدار',
                        hintText: '۰',
                      ),
                      validator: (value) {
                        final v = faToDouble(value);
                        if (v != null && v < 0) return 'حداقل موجودی نمی‌تواند منفی باشد.';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'توضیحات',
                  hintText: 'اختیاری',
                ),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(widget.isEdit ? 'ذخیره تغییرات' : 'ثبت کالا'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
