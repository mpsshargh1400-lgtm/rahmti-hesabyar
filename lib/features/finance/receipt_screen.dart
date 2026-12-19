import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';
import 'finance_form_widgets.dart';

/// ثبت دریافت از شخص (تسویه بدهی یا علی‌الحساب)
/// اگر روش «چک» انتخاب شود، چک ثبت می‌شود (بدون اثر نقدی تا زمان وصول).
class ReceiptScreen extends ConsumerStatefulWidget {
  const ReceiptScreen({super.key, this.preselectedPersonId});

  final String? preselectedPersonId;

  @override
  ConsumerState<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends ConsumerState<ReceiptScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _trackingController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _checkNumberController = TextEditingController();
  final _bankNameController = TextEditingController();
  String? _personId;
  String? _accountId;
  PaymentMethod _method = PaymentMethod.cash;
  DateTime _date = DateTime.now();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _personId = widget.preselectedPersonId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _trackingController.dispose();
    _descriptionController.dispose();
    _checkNumberController.dispose();
    _bankNameController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_personId == null || _accountId == null) {
      _snack('شخص و حساب دریافت‌کننده را انتخاب کنید.');
      return;
    }
    final amount = faToInt(_amountController.text) ?? 0;
    if (amount <= 0) {
      _snack('مبلغ دریافتی باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      if (_method == PaymentMethod.cheque) {
        await ref.read(checksRepositoryProvider).registerIncoming(
              personId: _personId,
              amount: amount,
              checkNumber: _checkNumberController.text.trim(),
              bankName: _bankNameController.text.trim(),
              issueDate: _date,
              dueDate: _dueDate,
              description: _descriptionController.text.trim(),
            );
        if (mounted) _snack('چک دریافتی ثبت شد (بخش چک‌ها).');
      } else {
        await ref.read(transactionsRepositoryProvider).registerReceipt(
              personId: _personId!,
              financialAccountId: _accountId!,
              amount: amount,
              date: _date,
              method: _method,
              trackingNumber: _trackingController.text.trim(),
              description: _descriptionController.text.trim(),
            );
        if (mounted) _snack('دریافت ثبت شد و سند حسابداری ایجاد شد.');
      }
      if (mounted) context.pop();
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت دریافت انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final persons = ref.watch(activePersonsProvider);
    final accounts = ref.watch(activeFinancialAccountsProvider);

    if (persons.isEmpty || accounts.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('ثبت دریافت'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyState(
                icon: Icons.people_alt_outlined,
                title: 'پیش‌نیازها آماده نیست',
                subtitle:
                    'برای ثبت دریافت، حداقل یک شخص و یک حساب مالی (صندوق/بانک) لازم است.',
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () => context.push('/finance/accounts/new'),
                    child: const Text('افزودن حساب مالی'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => context.push('/finance/persons/new'),
                    child: const Text('افزودن شخص'),
                  ),
                ],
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
        title: const Text('ثبت دریافت'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PersonDropdown(
                persons: persons,
                value: _personId,
                onChanged: (value) => setState(() => _personId = value),
              ),
              const SizedBox(height: 14),
              AccountDropdown(
                accounts: accounts,
                value: _accountId,
                onChanged: (value) => setState(() => _accountId = value),
                label: 'حساب دریافت‌کننده',
              ),
              const SizedBox(height: 14),
              AmountField(controller: _amountController, label: 'مبلغ دریافتی (تومان)'),
              const SizedBox(height: 14),
              FinanceDateField(
                label: 'تاریخ دریافت',
                date: _date,
                onChanged: (value) => setState(() => _date = value),
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('روش دریافت',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              MethodChips(
                selected: _method,
                onChanged: (method) => setState(() => _method = method),
              ),
              const SizedBox(height: 14),
              if (_method == PaymentMethod.cheque) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _checkNumberController,
                        decoration: const InputDecoration(labelText: 'شماره چک *'),
                        validator: (value) => (value == null || value.trim().isEmpty)
                            ? 'شماره چک را وارد کنید.'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _bankNameController,
                        decoration: const InputDecoration(labelText: 'بانک *'),
                        validator: (value) => (value == null || value.trim().isEmpty)
                            ? 'نام بانک را وارد کنید.'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FinanceDateField(
                  label: 'تاریخ سررسید چک',
                  date: _dueDate,
                  onChanged: (value) => setState(() => _dueDate = value),
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _trackingController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'شماره پیگیری',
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
                child: Text(_saving ? '...' : 'ثبت دریافت'),
              ),
              const SizedBox(height: 8),
              const Text(
                'پس از ثبت، سند متوازن ایجاد و موجودی حساب و مانده شخص به‌روزرسانی می‌شود.',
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
