import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';

import 'finance_form_widgets.dart';
/// مدیریت حساب‌های مالی: صندوق، بانک، کارت و سایر
class FinancialAccountsScreen extends ConsumerWidget {
  const FinancialAccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(financialAccountsWithBalancesProvider).valueOrNull ??
        const <FinancialAccountWithBalance>[];

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('حساب‌های مالی'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        onPressed: () => _showAddSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('حساب جدید'),
      ),
      body: accounts.isEmpty
          ? const Center(
              child: EmptyState(
                icon: Icons.account_balance_outlined,
                title: 'هنوز حساب مالی ثبت نشده است',
                subtitle: 'صندوق نقدی یا حساب بانکی خود را اضافه کنید.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: accounts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = accounts[index];
                final type = FinancialAccountTypeX.fromCode(item.account.accountType);
                final inactive = !item.account.isActive;
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.infoSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(type.icon, size: 20, color: AppColors.navy),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.account.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                type.label,
                                if (item.account.bankName != null) item.account.bankName!,
                                if (item.account.accountNumber != null)
                                  'حساب: ${toFa(item.account.accountNumber!)}',
                                if (inactive) 'غیرفعال',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatMoney(item.balance),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: item.balance < 0
                              ? AppColors.warning
                              : AppColors.navy,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  void _showAddSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AccountFormSheet(),
    );
  }
}

class _AccountFormSheet extends ConsumerStatefulWidget {
  const _AccountFormSheet();

  @override
  ConsumerState<_AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends ConsumerState<_AccountFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _accountNumberController = TextEditingController();
  final _openingBalanceController = TextEditingController();
  FinancialAccountType _type = FinancialAccountType.cash;
  DateTime _openingDate = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _bankNameController.dispose();
    _accountNumberController.dispose();
    _openingBalanceController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(financialAccountRepositoryProvider).add(
            name: _nameController.text.trim(),
            type: _type,
            bankName: _type == FinancialAccountType.cash
                ? null
                : _bankNameController.text.trim(),
            accountNumber: _accountNumberController.text.trim().isEmpty
                ? null
                : _accountNumberController.text.trim(),
            openingBalance: faToInt(_openingBalanceController.text) ?? 0,
            openingDate: _openingDate,
          );
      if (mounted) {
        _snack('حساب مالی ثبت شد.');
        Navigator.pop(context);
      }
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت حساب انجام نشد.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'حساب مالی جدید',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'نام حساب *',
                    hintText: 'مثلاً صندوق مغازه یا بانک ملی',
                  ),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? 'نام حساب را وارد کنید.' : null,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in FinancialAccountType.values)
                      ChoiceChip(
                        label: Text(type.label),
                        selected: _type == type,
                        showCheckmark: false,
                        selectedColor: AppColors.infoSoft,
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _type == type ? AppColors.navy : AppColors.textSecondary,
                        ),
                        onSelected: (_) => setState(() => _type = type),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_type != FinancialAccountType.cash)
                  TextFormField(
                    controller: _bankNameController,
                    decoration:
                        const InputDecoration(labelText: 'نام بانک (اختیاری)'),
                  ),
                if (_type != FinancialAccountType.cash) const SizedBox(height: 12),
                TextFormField(
                  controller: _accountNumberController,
                  decoration: const InputDecoration(
                    labelText: 'شماره حساب یا شناسه دلخواه',
                    hintText: 'اختیاری',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _openingBalanceController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'موجودی افتتاحیه (تومان)',
                          hintText: '۰',
                        ),
                        validator: (value) {
                          final v = faToInt(value);
                          if (v != null && v < 0) return 'موجودی نمی‌تواند منفی باشد.';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FinanceDateField(
                  label: 'تاریخ افتتاح',
                  date: _openingDate,
                  onChanged: (value) => setState(() => _openingDate = value),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(_saving ? '...' : 'ثبت حساب'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'موجودی افتتاحیه با سند حسابداری «سرمایه اولیه» ثبت می‌شود.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
