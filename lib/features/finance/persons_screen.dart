import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/finance_models.dart';
import '../../data/finance_providers.dart';

/// مدیریت اشخاص: مشتری، تأمین‌کننده، هر دو، سایر
class PersonsScreen extends ConsumerStatefulWidget {
  const PersonsScreen({super.key});

  @override
  ConsumerState<PersonsScreen> createState() => _PersonsScreenState();
}

class _PersonsScreenState extends ConsumerState<PersonsScreen> {
  String _query = '';
  PersonType? _typeFilter;

  bool _matches(Person person) {
    final query = _query.trim();
    if (query.isNotEmpty) {
      final q = query;
      final qEn = enDigits(query);
      final match = person.name.contains(q) ||
          (person.phone?.contains(q) ?? false) ||
          (person.mobile?.contains(qEn) ?? false);
      if (!match) return false;
    }
    if (_typeFilter != null && PersonTypeX.fromCode(person.personType) != _typeFilter) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final personsAsync = ref.watch(personsProvider);
    final balances = ref.watch(personBalancesProvider).valueOrNull ??
        const <PersonBalance>[];
    final balanceById = {for (final b in balances) b.person.id: b.balance};
    final persons = (personsAsync.valueOrNull ?? const <Person>[])
        .where(_matches)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('اشخاص'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/finance/persons/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('شخص جدید'),
      ),
      body: personsAsync.isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      hintText: 'جست‌وجوی نام یا شماره تماس',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    children: [
                      for (final type in PersonType.values)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(type.label),
                            selected: _typeFilter == type,
                            showCheckmark: false,
                            selectedColor: AppColors.infoSoft,
                            labelStyle: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _typeFilter == type
                                  ? AppColors.navy
                                  : AppColors.textSecondary,
                            ),
                            onSelected: (selected) => setState(() =>
                                _typeFilter = selected ? type : null),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: persons.isEmpty
                      ? const EmptyState(
                          icon: Icons.people_alt_outlined,
                          title: 'شخصی یافت نشد',
                          subtitle: 'شخص جدید اضافه کنید یا جست‌وجو را تغییر دهید.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          itemCount: persons.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final person = persons[index];
                            final balance = balanceById[person.id] ?? 0;
                            final type = PersonTypeX.fromCode(person.personType);
                            return InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () =>
                                  context.push('/finance/persons/${person.id}'),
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            person.name,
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
                                              if (person.mobile != null)
                                                toFa(person.mobile!),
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
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          balance == 0
                                              ? 'تسویه‌شده'
                                              : (balance > 0
                                                  ? 'بدهکار'
                                                  : 'بستانکار'),
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: balance > 0
                                                ? AppColors.warning
                                                : balance < 0
                                                    ? AppColors.emeraldDark
                                                    : AppColors.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        if (balance != 0)
                                          Text(
                                            formatMoney(balance.abs(),
                                                withUnit: false),
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.textPrimary,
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
}
