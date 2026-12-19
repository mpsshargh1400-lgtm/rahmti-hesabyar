import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';
import 'finance_form_widgets.dart';

/// انتقال وجه بین حساب‌های خودی — سند متوازن دارد و
/// درآمد/هزینه حساب نمی‌شود.
class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _fromId;
  String? _toId;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_fromId == null || _toId == null) {
      _snack('حساب مبدأ و مقصد را انتخاب کنید.');
      return;
    }
    if (_fromId == _toId) {
      _snack('حساب مبدأ و مقصد نباید یکسان باشند.');
      return;
    }
    final amount = faToInt(_amountController.text) ?? 0;
    if (amount <= 0) {
      _snack('مبلغ انتقال باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      final allowNegative = ref.watch(negativeBalanceAllowedProvider).valueOrNull ?? false;
      await ref.read(transactionsRepositoryProvider).registerTransfer(
            fromAccountId: _fromId!,
            toAccountId: _toId!,
            amount: amount,
            date: _date,
            allowNegativeBalance: allowNegative,
            description: _descriptionController.text.trim(),
          );
      if (mounted) {
        _snack('انتقال ثبت شد؛ سند متوازن ایجاد شد.');
        context.pop();
      }
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت انتقال انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(activeFinancialAccountsProvider);

    if (accounts.length < 2) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('انتقال وجه'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyState(
                icon: Icons.swap_horiz_rounded,
                title: 'حداقل دو حساب لازم است',
                subtitle: 'برای انتقال وجه، حداقل دو حساب مالی (صندوق/بانک) لازم است.',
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
        title: const Text('انتقال وجه'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AccountDropdown(
                accounts: accounts,
                value: _fromId,
                onChanged: (value) => setState(() => _fromId = value),
                label: 'از حساب (مبدأ)',
              ),
              const SizedBox(height: 14),
              AccountDropdown(
                accounts: accounts,
                value: _toId,
                onChanged: (value) => setState(() => _toId = value),
                label: 'به حساب (مقصد)',
              ),
              const SizedBox(height: 14),
              AmountField(controller: _amountController, label: 'مبلغ انتقال (تومان)'),
              const SizedBox(height: 14),
              FinanceDateField(
                label: 'تاریخ انتقال',
                date: _date,
                onChanged: (value) => setState(() => _date = value),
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
                child: Text(_saving ? '...' : 'ثبت انتقال'),
              ),
              const SizedBox(height: 8),
              const Text(
                'انتقال بین حساب‌های خودی، درآمد یا هزینه محسوب نمی‌شود.',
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
