import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';

/// فرم افزودن/ویرایش شخص
/// مرحله ۴: سقف اعتبار فروش نسیه و تخفیف پیش‌فرض درصدی مشتری
class PersonFormScreen extends ConsumerStatefulWidget {
  const PersonFormScreen({super.key, this.personId});

  final String? personId;

  bool get isEdit => personId != null;

  @override
  ConsumerState<PersonFormScreen> createState() => _PersonFormScreenState();
}

class _PersonFormScreenState extends ConsumerState<PersonFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _mobileController = TextEditingController();
  final _addressController = TextEditingController();
  final _economicCodeController = TextEditingController();
  final _nationalIdController = TextEditingController();
  final _creditLimitController = TextEditingController();
  final _defaultDiscountController = TextEditingController();
  final _descriptionController = TextEditingController();
  PersonType _type = PersonType.customer;
  bool _filled = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _mobileController.dispose();
    _addressController.dispose();
    _economicCodeController.dispose();
    _nationalIdController.dispose();
    _creditLimitController.dispose();
    _defaultDiscountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String? _validateMobile(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final digits = enDigits(value).trim();
    if (digits.length != 11 || !digits.startsWith('09')) {
      return 'شماره همراه معتبر نیست؛ نمونه: ۰۹۱۲۳۴۵۶۷۸۹';
    }
    return null;
  }

  String? _validateNationalId(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final digits = enDigits(value).trim();
    if (digits.length != 10) return 'شناسه ملی باید ۱۰ رقم باشد.';
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final creditLimitRaw = faToInt(_creditLimitController.text);
      final creditLimit =
          (creditLimitRaw == null || creditLimitRaw <= 0) ? null : creditLimitRaw;
      final discount =
          ((faToDouble(_defaultDiscountController.text) ?? 0).clamp(0, 100)).toDouble();
      if (widget.isEdit) {
        await ref.read(personRepositoryProvider).update(
              widget.personId!,
              name: _nameController.text,
              type: _type,
              phone: _phoneController.text.trim().isEmpty
                  ? null
                  : _phoneController.text.trim(),
              mobile: _mobileController.text.trim().isEmpty
                  ? null
                  : _mobileController.text.trim(),
              address: _addressController.text.trim().isEmpty
                  ? null
                  : _addressController.text.trim(),
              economicCode: _economicCodeController.text.trim().isEmpty
                  ? null
                  : _economicCodeController.text.trim(),
              nationalId: _nationalIdController.text.trim().isEmpty
                  ? null
                  : _nationalIdController.text.trim(),
              description: _descriptionController.text.trim().isEmpty
                  ? null
                  : _descriptionController.text.trim(),
              creditLimit: creditLimit,
              defaultDiscountPercent: discount,
            );
        if (mounted) _snack('تغییرات ذخیره شد.');
      } else {
        await ref.read(personRepositoryProvider).add(
              name: _nameController.text,
              type: _type,
              phone: _phoneController.text.trim().isEmpty
                  ? null
                  : _phoneController.text.trim(),
              mobile: _mobileController.text.trim().isEmpty
                  ? null
                  : _mobileController.text.trim(),
              address: _addressController.text.trim().isEmpty
                  ? null
                  : _addressController.text.trim(),
              economicCode: _economicCodeController.text.trim().isEmpty
                  ? null
                  : _economicCodeController.text.trim(),
              nationalId: _nationalIdController.text.trim().isEmpty
                  ? null
                  : _nationalIdController.text.trim(),
              description: _descriptionController.text.trim().isEmpty
                  ? null
                  : _descriptionController.text.trim(),
              creditLimit: creditLimit,
              defaultDiscountPercent: discount,
            );
        if (mounted) _snack('شخص ثبت شد.');
      }
      if (mounted) context.pop();
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // پرکردن فرم در حالت ویرایش
    if (widget.isEdit && !_filled) {
      final persons = ref.watch(personsProvider).valueOrNull ?? const <Person>[];
      final matches = persons.where((p) => p.id == widget.personId).toList();
      if (matches.isNotEmpty) {
        final person = matches.first;
        _filled = true;
        _nameController.text = person.name;
        _phoneController.text = person.phone ?? '';
        _mobileController.text = person.mobile ?? '';
        _addressController.text = person.address ?? '';
        _economicCodeController.text = person.economicCode ?? '';
        _nationalIdController.text = person.nationalId ?? '';
        _creditLimitController.text =
            person.creditLimit == null ? '' : person.creditLimit.toString();
        _defaultDiscountController.text = person.defaultDiscountPercent == 0
            ? ''
            : person.defaultDiscountPercent.toString();
        _descriptionController.text = person.description ?? '';
        _type = PersonTypeX.fromCode(person.personType);
      }
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.isEdit ? 'ویرایش شخص' : 'شخص جدید'),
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
                  labelText: 'نام و نام خانوادگی یا نام شرکت *',
                ),
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'نام را وارد کنید.' : null,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<PersonType>(
                value: _type,
                items: [
                  for (final type in PersonType.values)
                    DropdownMenuItem(
                        value: type, child: Text(type.label, style: const TextStyle(fontSize: 13))),
                ],
                onChanged: (value) => setState(() => _type = value ?? PersonType.customer),
                decoration: const InputDecoration(labelText: 'نوع شخص *'),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'شماره تماس',
                        hintText: 'اختیاری',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _mobileController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'شماره همراه',
                        hintText: '۰۹۱۲۳۴۵۶۷۸۹',
                      ),
                      validator: _validateMobile,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _creditLimitController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'سقف اعتبار نسیه (تومان)',
                        hintText: 'خالی = بدون سقف',
                      ),
                      validator: (value) {
                        final v = faToInt(value);
                        if (v != null && v < 0) return 'سقف اعتبار منفی مجاز نیست.';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _defaultDiscountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'تخفیف پیش‌فرض (٪)',
                        hintText: '۰ تا ۱۰۰',
                      ),
                      validator: (value) {
                        final v = faToDouble(value) ?? 0;
                        if (v < 0 || v > 100) return 'درصد بین ۰ تا ۱۰۰.';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'فروش نسیه بالاتر از سقف اعتبار، با هشدار و فقط با تأیید شما و ثبت دلیل ممکن است.',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _addressController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'آدرس',
                  hintText: 'اختیاری',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _economicCodeController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'کد اقتصادی',
                        hintText: 'اختیاری',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final digits = enDigits(value).trim();
                        if (digits.length < 10 || digits.length > 12) {
                          return 'کد اقتصادی باید ۱۰ تا ۱۲ رقم باشد.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _nationalIdController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'شناسه ملی',
                        hintText: 'اختیاری',
                      ),
                      validator: _validateNationalId,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'توضیحات',
                  hintText: 'اختیاری',
                ),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? '...' : (widget.isEdit ? 'ذخیره تغییرات' : 'ثبت شخص')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
