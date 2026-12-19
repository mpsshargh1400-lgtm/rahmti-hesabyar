import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../shared/auth/access_control.dart';

/// مدیریت نقش‌ها و دسترسی‌ها (بند ۶ مرحله ۵)
/// نقش فعال نشست، مجوز عملیات حساس را در لایه منطق کنترل می‌کند؛
/// کاربران واقعی روی جدول app_users (با رمز هش‌شده) نگه‌داری می‌شوند.
class RolesScreen extends ConsumerWidget {
  const RolesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentRoleAsync = ref.watch(sessionRoleProvider);
    final usersAsync = ref.watch(usersProvider);
    final users = usersAsync.valueOrNull ?? const <AppUser>[];

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('نقش‌ها و دسترسی‌ها'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.infoSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'نقش فعال، مجوز عملیات حساس (مثل بازیابی اطلاعات) را در لایه منطق '
              'کنترل می‌کند. ساختار کاربران و رمزهای هش‌شده روی جدول app_users '
              'آماده است؛ صفحه ورود فعلی نمایشی است و این محدودیت در گزارش '
              'امنیت نسخه نهایی مستند شده است.',
              style: TextStyle(
                  fontSize: 11.5, color: AppColors.textPrimary, height: 1.7),
            ),
          ),
          const SizedBox(height: 16),

          // ── انتخاب نقش فعال ──
          const Align(
            alignment: Alignment.centerRight,
            child: Text(
              'نقش فعال این دستگاه',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 10),
          currentRoleAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => const Text(
              'خواندن نقش فعال ناموفق بود.',
              style: TextStyle(fontSize: 12, color: AppColors.warning),
            ),
            data: (currentRole) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final role in AppRole.values)
                      ChoiceChip(
                        label: Text(role.label),
                        selected: currentRole == role,
                        showCheckmark: false,
                        selectedColor: AppColors.infoSoft,
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: currentRole == role
                              ? AppColors.navy
                              : AppColors.textSecondary,
                        ),
                        onSelected: (_) => ref
                            .read(sessionRoleProvider.notifier)
                            .setRole(role),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    currentRole.description,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.6,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── ماتریس مجوزهای نقش فعال ──
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'مجوزهای نقش فعال',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < Permission.values.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 16),
                        ListTile(
                          dense: true,
                          leading: Icon(
                            currentRole.permissions
                                    .contains(Permission.values[i])
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                            size: 18,
                            color: currentRole.permissions
                                    .contains(Permission.values[i])
                                ? AppColors.emeraldDark
                                : AppColors.textSecondary,
                          ),
                          title: Text(
                            Permission.values[i].label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ── کاربران ثبت‌شده (جدول app_users) ──
          const Align(
            alignment: Alignment.centerRight,
            child: Text(
              'کاربران ثبت‌شده (پایه ورود واقعی)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (users.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'کاربری ثبت نشده است.',
                style: TextStyle(
                    fontSize: 11.5, color: AppColors.textSecondary),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < users.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 16),
                    ListTile(
                      dense: true,
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppColors.infoSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          size: 18,
                          color: AppColors.navy,
                        ),
                      ),
                      title: Text(
                        '${users[i].name} — ${AppRoleX.fromCode(users[i].role).label}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        [
                          users[i].isActive ? 'فعال' : 'غیرفعال',
                          if (users[i].lastLoginAt != null)
                            'آخرین ورود: ${formatJalaliDateTime(users[i].lastLoginAt!)}',
                        ].join(' · '),
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          const Text(
            'رمز کاربران فقط به‌صورت هش (sha256 با salt) ذخیره می‌شود و '
            'هیچ رمزی در کد یا پایگاه داده به‌صورت خام وجود ندارد.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
