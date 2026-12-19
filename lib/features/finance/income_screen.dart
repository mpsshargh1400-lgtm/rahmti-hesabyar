import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';
import 'finance_form_widgets.dart';

/// ثبت درآمد (با سند حسابداری متوازن)
class IncomeScreen extends ConsumerStatefulWidget {
  const IncomeScreen({super.key});

  @override
  ConsumerState<IncomeScreen> createState() => _IncomeScreenState();
}

class _IncomeScreenState extends ConsumerState<IncomeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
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
    _descriptionController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null || _accountId == null) {
      _snack('دسته‌بندی درآمد و حساب دریافت‌کننده را انتخاب کنید.');
      return;
    }
    final amount = faToInt(_amountController.text) ?? 0;
    if (amount <= 0) {
      _snack('مبلغ درآمد باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(transactionsRepositoryProvider).registerIncome(
            title: _titleController.text.trim(),
            categoryCode: _categoryId!,
            amount: amount,
            date: _date,
            financialAccountId: _accountId!,
            personId: _personId,
            description: _descriptionController.text.trim(),
          );
      if (mounted) {
        _snack('درآمد ثبت شد و سند حسابداری ایجاد شد.');
        context.pop();
      }
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت درآمد انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(activeFinancialAccountsProvider);
    final persons = ref.watch(activePersonsProvider);
    final categories = ref.watch(incomeAccountsProvider).valueOrNull;

    if (accounts.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('ثبت درآمد'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyState(
                icon: Icons.account_balance_wallet_outlined,
                title: 'حساب مالی وجود ندارد',
                subtitle: 'برای ثبت درآمد، اول یک حساب مالی (صندوق/بانک) بسازید.',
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
        title: const Text('ثبت درآمد'),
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
                  labelText: 'عنوان درآمد *',
                  hintText: 'مثلاً فروش خدمات طراحی',
                ),
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'عنوان درآمد را وارد کنید.' : null,
              ),
              const SizedBox(height: 14),
              AccountCodeDropdown(
                accounts: categories ?? const [],
                value: _categoryId,
                onChanged: (value) => setState(() => _categoryId = value),
                label: 'دسته‌بندی درآمد',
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
                label: 'حساب دریافت‌کننده',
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
                child: Text(_saving ? '...' : 'ثبت درآمد'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
