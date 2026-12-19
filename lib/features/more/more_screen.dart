import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_strings.dart';
import '../../core/widgets/app_avatar.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/common.dart';
import '../profile/profile_provider.dart';

/// صفحه بیشتر: فاکتورها، سفارش‌ها، اشخاص، گزارش‌ها، کنترل صحت،
/// نقش‌ها، پشتیبان‌گیری، درباره و ویرایش پروفایل
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final name = profile?.name ?? 'کاربر نمونه';
    final business = profile?.business ?? AppStrings.demoBusiness;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('بیشتر'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // خلاصه پروفایل
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => context.push('/profile'),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const AppAvatar(radius: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          business,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                _item(
                  context,
                  icon: Icons.receipt_long_rounded,
                  label: 'فاکتورها',
                  onTap: () => context.push('/invoices'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.assignment_rounded,
                  label: 'سفارش‌ها و پیش‌فاکتورها',
                  onTap: () => context.push('/orders'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.people_alt_rounded,
                  label: 'مشتریان و تأمین‌کنندگان',
                  onTap: () => context.push('/finance/persons'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.query_stats_rounded,
                  label: 'گزارش‌های تجاری',
                  onTap: () => context.push('/reports/business'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.account_balance_rounded,
                  label: 'گزارش‌های مالی',
                  onTap: () => context.push('/finance/reports'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.fact_check_rounded,
                  label: 'کنترل صحت و مغایرت‌گیری',
                  onTap: () => context.push('/more/integrity'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.admin_panel_settings_rounded,
                  label: 'نقش‌ها و دسترسی‌ها',
                  onTap: () => context.push('/more/roles'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.backup_rounded,
                  label: 'پشتیبان‌گیری و بازیابی',
                  onTap: () => context.push('/more/backup'),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.info_rounded,
                  label: 'درباره رحمتی حساب‌یار',
                  onTap: () => _about(context),
                ),
                _divider(),
                _item(
                  context,
                  icon: Icons.edit_rounded,
                  label: 'ویرایش پروفایل',
                  onTap: () => context.push('/profile'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => const Divider(height: 1, indent: 56);

  Widget _item(
    BuildContext context, {
    required IconData icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return ListTile(
      onTap: onTap ?? () => showComingSoon(context, title: label),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.infoSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: AppColors.navy),
      ),
      title: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      trailing: const Icon(
        Icons.chevron_left_rounded,
        size: 20,
        color: AppColors.textSecondary,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  void _about(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppLogo(size: 64),
                const SizedBox(height: 14),
                const Text(
                  AppStrings.appName,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  AppStrings.appNameEn,
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 3,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  AppStrings.slogan,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'نسخه ۱.۰.۰ — نسخه نهایی (مرحله پنجم: کنترل کیفیت، امنیت و انتشار)',
                  style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('بستن'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
