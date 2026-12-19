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

/// جریان همه چک‌ها
final _allChecksProvider = StreamProvider<List<Check>>((ref) {
  return ref.watch(checksRepositoryProvider).watchChecks();
});

/// مدیریت چک‌ها: ثبت دریافتی/پرداختی، وصول، برگشت، ابطال و هشدار سررسید
class ChecksScreen extends ConsumerStatefulWidget {
  const ChecksScreen({super.key});

  @override
  ConsumerState<ChecksScreen> createState() => _ChecksScreenState();
}

enum _CheckFilter { all, received, paid, dueSoon }

class _ChecksScreenState extends ConsumerState<ChecksScreen> {
  _CheckFilter _filter = _CheckFilter.all;

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showRegisterSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CheckRegisterSheet(),
    );
  }

  Future<void> _showStatusSheet(Check check) async {
    final current = CheckStatusX.fromCode(check.status);
    if (current.isFinal) {
      _snack('این چک وضعیت نهایی دارد.');
      return;
    }
    CheckStatus? target;
    String? accountId;
    final accounts = ref.read(activeFinancialAccountsProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(builder: (sheetContext, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'تغییر وضعیت چک',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final status in [
                          CheckStatus.cleared,
                          CheckStatus.bounced,
                          CheckStatus.cancelled,
                        ])
                          ChoiceChip(
                            label: Text(status.label),
                            selected: target == status,
                            showCheckmark: false,
                            selectedColor: AppColors.infoSoft,
                            labelStyle: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: target == status
                                  ? AppColors.navy
                                  : AppColors.textSecondary,
                            ),
                            onSelected: (_) => setSheetState(() => target = status),
                          ),
                      ],
                    ),
                    if (target == CheckStatus.cleared) ...[
                      const SizedBox(height: 12),
                      AccountDropdown(
                        accounts: accounts,
                        value: accountId,
                        onChanged: (value) => setSheetState(() => accountId = value),
                        label: check.checkKind == 'received'
                            ? 'واریز به حساب'
                            : 'پرداخت از حساب',
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('ثبت وضعیت'),
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
    if (target == null) return;
    try {
      await ref.read(checksRepositoryProvider).changeStatus(
            checkId: check.id,
            to: target!,
            financialAccountId: target == CheckStatus.cleared ? accountId : null,
          );
      if (mounted) _snack('وضعیت چک به «${target!.label}» تغییر کرد و سند ثبت شد.');
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('تغییر وضعیت انجام نشد.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final checks = ref.watch(_allChecksProvider).valueOrNull ?? const <Check>[];

    final now = DateTime.now();
    bool isDue(Check c) {
      final status = CheckStatusX.fromCode(c.status);
      if (status.isFinal) return false;
      return c.dueDate.isBefore(DateTime(now.year, now.month, now.day + 8));
    }

    final filtered = checks.where((c) {
      switch (_filter) {
        case _CheckFilter.all:
          return true;
        case _CheckFilter.received:
          return c.checkKind == 'received';
        case _CheckFilter.paid:
          return c.checkKind == 'paid';
        case _CheckFilter.dueSoon:
          return isDue(c);
      }
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('چک‌ها'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        onPressed: _showRegisterSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('چک جدید'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                for (final filter in _CheckFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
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
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'چکی یافت نشد',
                    subtitle: 'چک جدید ثبت کنید یا فیلتر را تغییر دهید.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final check = filtered[index];
                      final status = CheckStatusX.fromCode(check.status);
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _showStatusSheet(check),
                        child: Container(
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
                                      'چک ${toFa(check.checkNumber)} — ${check.bankName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'سررسید: ${formatJalaliShort(check.dueDate)}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatMoney(check.amount),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _statusBg(status),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      status.label,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: _statusFg(status),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _label(_CheckFilter filter) => switch (filter) {
        _CheckFilter.all => 'همه',
        _CheckFilter.received => 'دریافتی',
        _CheckFilter.paid => 'پرداختی',
        _CheckFilter.dueSoon => 'سررسید نزدیک',
      };

  Color _statusBg(CheckStatus status) => switch (status) {
        CheckStatus.cleared => AppColors.successSoft,
        CheckStatus.bounced => AppColors.warningSoft,
        _ => AppColors.infoSoft,
      };

  Color _statusFg(CheckStatus status) => switch (status) {
        CheckStatus.cleared => AppColors.emeraldDark,
        CheckStatus.bounced => AppColors.warning,
        _ => AppColors.navy,
      };
}

class _CheckRegisterSheet extends ConsumerStatefulWidget {
  const _CheckRegisterSheet();

  @override
  ConsumerState<_CheckRegisterSheet> createState() => _CheckRegisterSheetState();
}

class _CheckRegisterSheetState extends ConsumerState<_CheckRegisterSheet> {
  final _formKey = GlobalKey<FormState>();
  final _numberController = TextEditingController();
  final _bankController = TextEditingController();
  final _amountController = TextEditingController();
  final _issuerController = TextEditingController();
  final _receiverController = TextEditingController();
  CheckKind _kind = CheckKind.received;
  String? _personId;
  DateTime _issueDate = DateTime.now();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));
  bool _saving = false;

  @override
  void dispose() {
    _numberController.dispose();
    _bankController.dispose();
    _amountController.dispose();
    _issuerController.dispose();
    _receiverController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = faToInt(_amountController.text) ?? 0;
    if (amount <= 0) {
      _snack('مبلغ چک باید بیشتر از صفر باشد.');
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(checksRepositoryProvider);
      if (_kind == CheckKind.received) {
        await repo.registerIncoming(
          amount: amount,
          checkNumber: _numberController.text.trim(),
          bankName: _bankController.text.trim(),
          issueDate: _issueDate,
          dueDate: _dueDate,
          personId: _personId,
          issuerName: _issuerController.text.trim(),
        );
      } else {
        await repo.registerOutgoing(
          amount: amount,
          checkNumber: _numberController.text.trim(),
          bankName: _bankController.text.trim(),
          issueDate: _issueDate,
          dueDate: _dueDate,
          personId: _personId,
          receiverName: _receiverController.text.trim(),
        );
      }
      if (mounted) {
        _snack('چک ثبت شد؛ تا زمان وصول اثری بر موجودی نقدی ندارد.');
        Navigator.pop(context);
      }
    } on FinanceValidationException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت چک انجام نشد.');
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
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<CheckKind>(
                    segments: const [
                      ButtonSegment(value: CheckKind.received, label: Text('دریافتی')),
                      ButtonSegment(value: CheckKind.paid, label: Text('پرداختی')),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (s) => setState(() => _kind = s.first),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _numberController,
                          decoration:
                              const InputDecoration(labelText: 'شماره چک *'),
                          validator: (value) =>
                              (value == null || value.trim().isEmpty)
                                  ? 'شماره چک را وارد کنید.'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _bankController,
                          decoration:
                              const InputDecoration(labelText: 'بانک *'),
                          validator: (value) =>
                              (value == null || value.trim().isEmpty)
                                  ? 'نام بانک را وارد کنید.'
                                  : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'مبلغ (تومان) *'),
                    validator: (value) {
                      final v = faToInt(value);
                      if (v == null || v <= 0) return 'مبلغ را درست وارد کنید.';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  FinanceDateField(
                    label: 'تاریخ صدور',
                    date: _issueDate,
                    onChanged: (value) => setState(() => _issueDate = value),
                  ),
                  const SizedBox(height: 12),
                  FinanceDateField(
                    label: 'تاریخ سررسید',
                    date: _dueDate,
                    onChanged: (value) => setState(() => _dueDate = value),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _personId,
                    isExpanded: true,
                    hint: const Text('شخص مرتبط', style: TextStyle(fontSize: 13)),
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
                    decoration: const InputDecoration(
                        labelText: 'شخص مرتبط (اختیاری)'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _kind == CheckKind.received
                        ? _issuerController
                        : _receiverController,
                    decoration: InputDecoration(
                      labelText: _kind == CheckKind.received
                          ? 'نام صادرکننده'
                          : 'نام دریافت‌کننده',
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(_saving ? '...' : 'ثبت چک'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'ثبت چک موجودی نقدی/بانک را تغییر نمی‌دهد؛ فقط وصول چک اثر مالی دارد.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 10.5, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
