import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/database/app_database.dart';
import '../../data/finance_models.dart';

/// ویجت‌های مشترک فرم‌های مالی (بدون تکرار بین صفحات)

/// انتخاب شخص
class PersonDropdown extends StatelessWidget {
  const PersonDropdown({
    super.key,
    required this.persons,
    required this.value,
    required this.onChanged,
    this.label = 'انتخاب شخص',
  });

  final List<Person> persons;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      hint: Text(label, style: const TextStyle(fontSize: 13)),
      items: [
        for (final person in persons)
          DropdownMenuItem(
            value: person.id,
            child: Text(
              '${person.name} (${PersonTypeX.fromCode(person.personType).label})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
      ],
      onChanged: onChanged,
      decoration: const InputDecoration(labelText: 'شخص *'),
      validator: (v) => v == null ? 'شخص را انتخاب کنید.' : null,
    );
  }
}

/// انتخاب حساب مالی (صندوق/بانک)
class AccountDropdown extends StatelessWidget {
  const AccountDropdown({
    super.key,
    required this.accounts,
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final List<FinancialAccountWithBalance> accounts;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      hint: Text(label, style: const TextStyle(fontSize: 13)),
      items: [
        for (final item in accounts)
          DropdownMenuItem(
            value: item.account.id,
            child: Text(
              '${item.account.name} — موجودی: ${formatMoney(item.balance, withUnit: false)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
      ],
      onChanged: onChanged,
      decoration: InputDecoration(labelText: label),
      validator: (v) => v == null ? '$label را انتخاب کنید.' : null,
    );
  }
}

/// انتخاب حساب از روی کد سرفصل (دسته‌بندی درآمد/هزینه)
class AccountCodeDropdown extends StatelessWidget {
  const AccountCodeDropdown({
    super.key,
    required this.accounts,
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final List<Account> accounts;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      hint: Text(label, style: const TextStyle(fontSize: 13)),
      items: [
        for (final account in accounts)
          DropdownMenuItem(
            value: account.code,
            child: Text(
              '${account.name} (${toFa(account.code)})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
      ],
      onChanged: onChanged,
      decoration: InputDecoration(labelText: label),
      validator: (v) => v == null ? '$label را انتخاب کنید.' : null,
    );
  }
}

/// فیلد مبلغ (تومان)
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(labelText: label, hintText: '۰'),
      validator: validator ??
          (value) {
            final v = faToInt(value);
            if (v == null || v <= 0) return '$label را درست وارد کنید.';
            return null;
          },
    );
  }
}

/// انتخاب روش دریافت/پرداخت
class MethodChips extends StatelessWidget {
  const MethodChips({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final PaymentMethod selected;
  final ValueChanged<PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final method in PaymentMethod.values)
          ChoiceChip(
            label: Text(method.label),
            selected: selected == method,
            showCheckmark: false,
            selectedColor: AppColors.infoSoft,
            labelStyle: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: selected == method ? AppColors.navy : AppColors.textSecondary,
            ),
            onSelected: (_) => onChanged(method),
          ),
      ],
    );
  }
}

/// انتخاب تاریخ با نمایش شمسی
class FinanceDateField extends StatelessWidget {
  const FinanceDateField({
    super.key,
    required this.label,
    required this.date,
    required this.onChanged,
  });

  final String label;
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime.now().subtract(const Duration(days: 730)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _pick(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          suffixIcon: const Icon(
            Icons.calendar_month_rounded,
            color: AppColors.textSecondary,
          ),
        ),
        child: Text(
          formatJalaliShort(date),
          style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
        ),
      ),
    );
  }
}
