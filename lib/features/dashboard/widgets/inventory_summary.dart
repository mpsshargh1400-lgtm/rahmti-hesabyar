import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/jalali_utils.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../core/widgets/common.dart';
import '../../../data/models.dart';
import '../../../data/providers.dart';

/// بخش انبار داشبورد: آمار واقعی کالاها، کم‌موجودی‌ها و آخرین گردش‌ها
class InventorySummary extends ConsumerWidget {
  const InventorySummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products =
        ref.watch(productsWithStockProvider).valueOrNull ?? const <ProductWithStock>[];
    final movements =
        ref.watch(recentMovementsProvider).valueOrNull ?? const <MovementView>[];

    if (products.isEmpty) {
      return SectionCard(
        title: 'انبار',
        subtitle: 'به پایگاه داده واقعی متصل است.',
        child: Column(
          children: [
            const Text(
              'هنوز کالایی ثبت نشده است.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => context.push('/inventory/new-product'),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('افزودن کالای جدید'),
              ),
            ),
          ],
        ),
      );
    }

    final stats = ref.watch(inventoryStatsProvider);
    return SectionCard(
      title: 'انبار',
      subtitle: 'ارزش انبار = موجودی فعلی × قیمت خرید',
      trailing: TextButton(
        onPressed: () => context.go('/inventory'),
        child: const Text('مدیریت کالاها', style: TextStyle(fontSize: 11.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatTile(
                  title: 'تعداد کالاها (فعال)',
                  value: '${formatCount(stats.activeProductCount)} عدد',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  title: 'کالاهای کم‌موجودی',
                  value: '${formatCount(stats.lowStockCount)} قلم',
                  valueColor:
                      stats.lowStockCount > 0 ? AppColors.warning : AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'آخرین گردش‌های انبار',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          if (movements.isEmpty)
            const Text(
              'هنوز گردشی ثبت نشده است.',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            )
          else
            Column(
              children: [
                for (final movement in movements.take(3)) _MovementRow(view: movement),
              ],
            ),
        ],
      ),
    );
  }
}

class _MovementRow extends StatelessWidget {
  const _MovementRow({required this.view});

  final MovementView view;

  @override
  Widget build(BuildContext context) {
    final m = view.movement;
    final type = view.type;
    final qtyText = m.quantity >= 0
        ? '+${formatQty(m.quantity)}'
        : '−${formatQty(m.quantity.abs())}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: type.bgColor,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(type.icon, size: 15, color: type.fgColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  view.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  [
                    if (view.operationLabel != null) view.operationLabel!,
                    formatJalaliDateTime(m.createdAt),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            qtyText,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: m.quantity >= 0 ? AppColors.emeraldDark : AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }
}
