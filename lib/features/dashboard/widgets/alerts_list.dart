import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/jalali_utils.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../core/widgets/common.dart';
import '../../../data/finance_models.dart';
import '../../../data/providers.dart';

/// هشدارها — همه واقعی و از پایگاه داده:
/// کمبود موجودی انبار + چک‌های سررسیدشده یا نزدیک سررسید
class AlertsList extends ConsumerWidget {
  const AlertsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lowStock = ref.watch(lowStockProductsProvider);
    final dueChecks = ref.watch(dueChecksProvider).valueOrNull ?? const <Check>[];
    final hasAnyAlert = lowStock.isNotEmpty || dueChecks.isNotEmpty;

    return SectionCard(
      title: 'هشدارها',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!hasAnyAlert)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      size: 18, color: AppColors.emeraldDark),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'هیچ هشدار فعالی وجود ندارد؛ موجودی کالاها و چک‌ها بررسی شد.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.emeraldDark,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // ── کمبود موجودی (واقعی از گردش انبار) ──
            for (final item in lowStock)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2_rounded,
                        size: 18, color: AppColors.warning),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.product.name,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'موجودی: ${formatQty(item.stock)} ${item.unitName} — حداقل: ${formatQty(item.product.minStock)}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // ── چک‌های سررسیدشده یا نزدیک سررسید (واقعی) ──
            for (final check in dueChecks)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.infoSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.receipt_long_rounded,
                        size: 18, color: AppColors.navy),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'چک ${CheckKindX.fromCode(check.checkKind).label} — ${check.bankName}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'سررسید: ${formatJalaliShort(check.dueDate)} — مبلغ: ${formatMoney(check.amount)}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.textSecondary,
                            ),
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
}
