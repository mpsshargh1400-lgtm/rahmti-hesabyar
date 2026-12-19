import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../utils/persian_utils.dart';

/// کارت مالی: آیکون، عنوان و مبلغ
/// [badge] و [badgeReal] برای برچسب «آزمایشی» یا «واقعی» است.
/// [isCount]: مقدار به‌صورت «تعداد» نمایش داده می‌شود (بدون واحد تومان).
class FinanceCard extends StatelessWidget {
  const FinanceCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.softColor,
    this.badge,
    this.badgeReal = false,
    this.isCount = false,
  });

  final String title;
  final int value;
  final IconData icon;
  final Color color;
  final Color softColor;
  final String? badge;
  final bool badgeReal;
  final bool isCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: softColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 4),
                    _Badge(label: badge!, real: badgeReal),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isCount ? toFa(value.toString()) : formatMoney(value),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.real});

  final String label;
  final bool real;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: real ? AppColors.successSoft : AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: real ? null : Border.all(color: AppColors.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          color: real ? AppColors.emeraldDark : AppColors.textSecondary,
        ),
      ),
    );
  }
}
