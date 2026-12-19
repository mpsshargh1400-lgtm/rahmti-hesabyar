import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../core/widgets/common.dart';
import '../../../data/finance_providers.dart';
import '../../../data/repositories/purchases_repository.dart';
import '../../../data/repositories/sales_repository.dart';

/// نمودار روند: فروش هفتگی / فروش ماهانه / خرید ماهانه — همگی از
/// فاکتورهای واقعی (بدون لغوشده‌ها)
class SalesChart extends ConsumerStatefulWidget {
  const SalesChart({super.key});

  @override
  ConsumerState<SalesChart> createState() => _SalesChartState();
}

class _SalesChartState extends ConsumerState<SalesChart> {
  int _mode = 0; // ۰: فروش هفتگی — ۱: فروش ماهانه — ۲: خرید ماهانه

  @override
  Widget build(BuildContext context) {
    final salesAsync = ref.watch(salesSeriesProvider);
    final purchasesAsync = ref.watch(purchasesSeriesProvider);
    final salesSeries = salesAsync.valueOrNull;
    final purchaseSeries = purchasesAsync.valueOrNull;

    final List<SalesPoint> points;
    String subtitle;
    switch (_mode) {
      case 0:
        points = salesSeries?.weekly ?? const [];
        subtitle = 'فروش هفت روز گذشته';
      case 1:
        points = salesSeries?.monthly ?? const [];
        subtitle = 'فروش شش ماه گذشته';
      default:
        points = [
          for (final purchase in purchaseSeries ?? const <PurchasePoint>[])
            SalesPoint(label: purchase.label, value: purchase.value),
        ];
        subtitle = 'خرید شش ماه گذشته';
    }

    return SectionCard(
      title: 'روند فروش و خرید',
      subtitle: subtitle,
      trailing: SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 0, label: Text('هفتگی')),
          ButtonSegment(value: 1, label: Text('فروش ماهانه')),
          ButtonSegment(value: 2, label: Text('خرید')),
        ],
        selected: {_mode},
        onSelectionChanged: (selection) => setState(() => _mode = selection.first),
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          textStyle: WidgetStatePropertyAll(
            TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      child: points.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'در حال بارگذاری...',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            )
          : Column(
              children: [
                SizedBox(
                  height: 176,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final maxValue =
                          points.fold<int>(0, (max, p) => p.value > max ? p.value : max);
                      final maxIndex = points
                          .indexWhere((p) => p.value == maxValue && maxValue > 0);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < points.length; i++) ...[
                            Expanded(
                              child: _Bar(
                                value: points[i].value,
                                maxValue: maxValue,
                                label: points[i].label,
                                highlight: i == maxIndex,
                              ),
                            ),
                            if (i < points.length - 1) const SizedBox(width: 8),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                _trendNote(points),
              ],
            ),
    );
  }

  Widget _trendNote(List<SalesPoint> points) {
    if (points.every((p) => p.value == 0)) {
      return const _Note(
        text: 'هنوز داده‌ای در این بازه ثبت نشده است.',
      );
    }
    if (_mode == 0) {
      final maxValue = points.fold<int>(0, (max, p) => p.value > max ? p.value : max);
      final best = points.firstWhere((p) => p.value == maxValue);
      return _Note(
        text:
            'بیشترین فروش: ${best.detail ?? best.label} — ${formatCompactToman(maxValue)} تومان',
      );
    }
    final last = points.last.value;
    final prev = points[points.length - 2].value;
    if (prev == 0) {
      return _Note(
          text:
              '${_mode == 1 ? 'فروش' : 'خرید'} این ماه: ${formatCompactToman(last)} تومان');
    }
    final pct = ((last - prev) / prev * 100).round();
    final up = pct >= 0;
    return _Note(
      icon: up ? '▲' : '▼',
      color: up ? AppColors.emeraldDark : AppColors.warning,
      text:
          '${up ? 'رشد' : 'کاهش'} ${toFa(pct.abs().toString())}٪ نسبت به ماه قبل (${_mode == 1 ? 'فروش' : 'خرید'})',
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.icon, this.color});

  final String text;
  final String? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          if (icon != null)
            TextSpan(
              text: '$icon ',
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          TextSpan(
            text: text,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.value,
    required this.maxValue,
    required this.label,
    required this.highlight,
  });

  final int value;
  final int maxValue;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final fraction = maxValue == 0 ? 0.0 : value / maxValue;
    final height = (110.0 * fraction).clamp(0.0, 110.0).toDouble();
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatCompactToman(value),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: highlight ? AppColors.emeraldDark : AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Container(
          height: height,
          decoration: BoxDecoration(
            color: highlight ? AppColors.emerald : AppColors.navyLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
