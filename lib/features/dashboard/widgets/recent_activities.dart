import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/jalali_utils.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../core/widgets/common.dart';
import '../../../data/providers.dart';

/// فهرست آخرین فعالیت‌ها — ترکیب واقعی فروش، گردش انبار و دریافت/پرداخت
class RecentActivities extends ConsumerWidget {
  const RecentActivities({super.key});

  String _timeText(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    if (day == today) {
      String two(int value) => value.toString().padLeft(2, '0');
      return toFa('${two(dt.hour)}:${two(dt.minute)}');
    }
    if (day == today.subtract(const Duration(days: 1))) return 'دیروز';
    return formatJalaliShort(dt);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(recentActivitiesProvider);
    return SectionCard(
      title: 'آخرین فعالیت‌ها',
      child: items.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'هنوز فعالیتی ثبت نشده است؛ با اولین فروش یا گردش انبار، اینجا به‌روز می‌شود.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 18),
                  _ActivityTile(item: items[i], timeText: _timeText(items[i].createdAt)),
                ],
              ],
            ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.item, required this.timeText});

  final ActivityView item;
  final String timeText;

  @override
  Widget build(BuildContext context) {
    final String amountText;
    final Color amountColor;
    if (item.quantityNote != null) {
      amountText = item.quantityNote!;
      amountColor = AppColors.textSecondary;
    } else if (item.amount != null) {
      amountText =
          '${item.isIncome ? '+' : '−'}${formatMoney(item.amount!.abs(), withUnit: false)} تومان';
      amountColor = item.isIncome ? AppColors.emeraldDark : AppColors.warning;
    } else {
      amountText = '—';
      amountColor = AppColors.textSecondary;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: item.isIncome ? AppColors.successSoft : AppColors.infoSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              item.icon,
              size: 18,
              color: item.isIncome ? AppColors.emeraldDark : AppColors.navyLight,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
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
                amountText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                timeText,
                style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
