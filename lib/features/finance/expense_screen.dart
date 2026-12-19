import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';
import 'finance_form_widgets.dart';

/// ثبت هزینه (حساب پرداخت‌کننده اجباری است)
class ExpenseScreen extends ConsumerStatefulWidget {
  const ExpenseScreen({super.key});

  @override
  ConsumerState<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends ConsumerState<ExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _categoryId;
  String? _accountId;
  String? _personId;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _referenceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null || _accountId == null) {
      _snack('دسته‌بندی هزینه و حساب پرداخت‌کننده را انتخاب کنید.');
      return;
    }
    final amount = faToInt(_amountController.text) ?? 0;
    if (amount <= 0) {
      _snack('مبلغ هزینه باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      final allowNegative =
          ref.watch(negativeBalanceAllowedProvider).valueOrNull ?? false;
      await ref.read(transactionsRepositoryProvider).registerExpense(
            title: _titleController.text.trim(),
            categoryCode: _categoryId!,
            amount: amount,
            date: _date,
            financialAccountId: _accountId!,
            allowNegativeBalance: allowNegative,
            personId: _personId,
            referenceNumber: _referenceController.text.trim(),
            description: _descriptionController.text.trim(),
          );
      if (mounted) {
        _snack('هزینه ثبت شد و سند حسابداری ایجاد شد.');
        context.pop();
      }
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت هزینه انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(activeFinancialAccountsProvider);
    final persons = ref.watch(activePersonsProvider);
    final categories = ref.watch(expenseAccountsProvider).valueOrNull;

    if (accounts.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('ثبت هزینه'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyState(
                icon: Icons.account_balance_wallet_outlined,
                title: 'حساب مالی وجود ندارد',
                subtitle: 'برای ثبت هزینه، اول یک حساب مالی (صندوق/بانک) بسازید.',
              ),
              ElevatedButton.icon(
                onPressed: () => context.push('/finance/accounts/new'),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('افزودن حساب مالی'),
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
        title: const Text('ثبت هزینه'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'عنوان هزینه *',
                  hintText: 'مثلاً اجاره مغازه — دی ماه',
                ),
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'عنوان هزینه را وارد کنید.' : null,
              ),
              const SizedBox(height: 14),
              AccountCodeDropdown(
                accounts: categories ?? const [],
                value: _categoryId,
                onChanged: (value) => setState(() => _categoryId = value),
                label: 'دسته‌بندی هزینه',
              ),
              const SizedBox(height: 14),
              AmountField(controller: _amountController, label: 'مبلغ (تومان)'),
              const SizedBox(height: 14),
              FinanceDateField(
                label: 'تاریخ',
                date: _date,
                onChanged: (value) => setState(() => _date = value),
              ),
              const SizedBox(height: 14),
              AccountDropdown(
                accounts: accounts,
                value: _accountId,
                onChanged: (value) => setState(() => _accountId = value),
                label: 'حساب پرداخت‌کننده',
              ),
              const SizedBox(height: 14),
              PersonDropdown(
                persons: persons,
                value: _personId,
                onChanged: (value) => setState(() => _personId = value),
                label: 'شخص مرتبط (اختیاری)',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _referenceController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'شماره رسید یا فاکتور',
                  hintText: 'اختیاری',
                ),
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
                child: Text(_saving ? '...' : 'ثبت هزینه'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
