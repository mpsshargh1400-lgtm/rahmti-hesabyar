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
/// بدهکاران و بستانکاران — مانده‌ها از اسناد معتبر محاسبه می‌شود.
class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key});

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

enum _DebtFilter { all, debtors, creditors }

class _DebtsScreenState extends ConsumerState<DebtsScreen> {
  _DebtFilter _filter = _DebtFilter.all;

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showRegisterSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _DebtClaimSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final balances = ref.watch(personBalancesProvider).valueOrNull ??
        const <PersonBalance>[];
    final overdueAsync = ref.watch(overdueTransactionsProvider);
    final allRecords = overdueAsync.valueOrNull ?? const <FinancialTransaction>[];
    final balanceById = {for (final b in balances) b.person.id: b.balance};

    // سررسیدگذشته: بدهی/طلبی که سررسیدش گذشته و مانده شخص هنوز صفر نشده
    final today = DateTime.now();
    final overdue = allRecords.where((t) {
      final due = t.dueDate;
      if (due == null) return false;
      if (due.isAfter(today)) return false;
      final balance = balanceById[t.personId] ?? 0;
      if (t.transactionType == 'claim') return balance > 0;
      if (t.transactionType == 'debt') return balance < 0;
      return false;
    }).toList();

    final filtered = balances.where((b) {
      if (b.balance == 0) return false;
      switch (_filter) {
        case _DebtFilter.all:
          return true;
        case _DebtFilter.debtors:
          return b.isDebtor;
        case _DebtFilter.creditors:
          return b.isCreditor;
      }
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('بدهکاران و بستانکاران'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        onPressed: _showRegisterSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('ثبت طلب / بدهی'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Row(
            children: [
              for (final filter in _DebtFilter.values) ...[
                Expanded(
                  child: ChoiceChip(
                    label: Text(_label(filter)),
                    selected: _filter == filter,
                    showCheckmark: false,
                    selectedColor: AppColors.infoSoft,
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _filter == filter
                          ? AppColors.navy
                          : AppColors.textSecondary,
                    ),
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                ),
                if (filter != _DebtFilter.creditors) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const EmptyState(
              icon: Icons.balance_rounded,
              title: 'مانده‌ای وجود ندارد',
              subtitle: 'همه حساب‌ها تسویه‌شده است یا هنوز عملیاتی ثبت نشده.',
            )
          else
            for (final item in filtered)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.person.name,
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
                            item.isDebtor
                                ? 'به ما بدهکار است'
                                : 'ما بدهکار هستیم',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: item.isDebtor
                                  ? AppColors.warning
                                  : AppColors.emeraldDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatMoney(item.balance.abs()),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: item.isDebtor
                            ? AppColors.warning
                            : AppColors.emeraldDark,
                      ),
                    ),
                  ],
                ),
              ),
          if (overdue.isNotEmpty) ...[
            const SizedBox(height: 8),
            SectionCard(
              title: 'بدهی/طلب با سررسید گذشته',
              subtitle: '${toFa(overdue.length.toString())} مورد نیازمند بررسی',
              child: Column(
                children: [
                  for (final record in overdue.take(5))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.schedule_rounded,
                              size: 16, color: AppColors.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              FinanceTransactionTypeX.fromCode(record.transactionType)
                                      .label +
                                  ' — ' +
                                  formatMoney(record.amount),
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary),
                            ),
                          ),
                          Text(
                            formatJalaliShort(record.dueDate!),
                            style: const TextStyle(
                                fontSize: 10, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _label(_DebtFilter filter) => switch (filter) {
        _DebtFilter.all => 'همه',
        _DebtFilter.debtors => 'بدهکاران',
        _DebtFilter.creditors => 'بستانکاران',
      };
}

class _DebtClaimSheet extends ConsumerStatefulWidget {
  const _DebtClaimSheet();

  @override
  ConsumerState<_DebtClaimSheet> createState() => _DebtClaimSheetState();
}

class _DebtClaimSheetState extends ConsumerState<_DebtClaimSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _personId;
  bool _isClaim = true; // true: طلب — false: بدهی
  DateTime? _dueDate;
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
    if (_personId == null) {
      _snack('شخص را انتخاب کنید.');
      return;
    }
    final amount = faToInt(_amountController.text) ?? 0;
    if (amount <= 0) {
      _snack('مبلغ باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(transactionsRepositoryProvider);
      if (_isClaim) {
        await repo.registerClaim(
          personId: _personId!,
          amount: amount,
          date: DateTime.now(),
          dueDate: _dueDate,
          description: _descriptionController.text.trim(),
        );
      } else {
        await repo.registerDebt(
          personId: _personId!,
          amount: amount,
          date: DateTime.now(),
          dueDate: _dueDate,
          description: _descriptionController.text.trim(),
        );
      }
      if (mounted) {
        _snack(_isClaim ? 'طلب ثبت شد.' : 'بدهی ثبت شد.');
        Navigator.pop(context);
      }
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
    final persons = ref.watch(activePersonsProvider);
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
                  'ثبت طلب / بدهی جدید',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('طلب من')),
                    ButtonSegment(value: false, label: Text('بدهی من')),
                  ],
                  selected: {_isClaim},
                  onSelectionChanged: (s) => setState(() => _isClaim = s.first),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _personId,
                  isExpanded: true,
                  hint: const Text('انتخاب شخص', style: TextStyle(fontSize: 13)),
                  items: [
                    for (final person in persons)
                      DropdownMenuItem(
                        value: person.id,
                        child: Text(person.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                      ),
                  ],
                  onChanged: (value) => setState(() => _personId = value),
                  decoration: const InputDecoration(labelText: 'شخص *'),
                  validator: (v) => v == null ? 'شخص را انتخاب کنید.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'مبلغ (تومان) *'),
                  validator: (value) {
                    final v = faToInt(value);
                    if (v == null || v <= 0) return 'مبلغ را درست وارد کنید.';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                FinanceDateField(
                  label: _dueDate == null ? 'تاریخ سررسید (اختیاری)' : 'سررسید',
                  date: _dueDate ?? DateTime.now().add(const Duration(days: 30)),
                  onChanged: (value) => setState(() => _dueDate = value),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'توضیحات',
                    hintText: 'اختیاری',
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(_saving ? '...' : 'ثبت'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
