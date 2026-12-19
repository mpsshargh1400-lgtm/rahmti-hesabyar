import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/dashboard/clock_providers.dart';
import '../../features/profile/profile_provider.dart';
import '../constants/app_colors.dart';
import '../constants/app_strings.dart';
import '../utils/jalali_utils.dart';
import 'app_avatar.dart';
import 'app_logo.dart';
import 'common.dart';

/// سربرگ داشبورد: لوگو، نام کسب‌وکار، تاریخ شمسی، ساعت زنده،
/// اعلان‌ها و عکس پروفایل کاربر.
class DashboardHeader extends ConsumerWidget {
  const DashboardHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final business =
        ref.watch(profileProvider).valueOrNull?.business ?? AppStrings.demoBusiness;

    return SafeArea(
      bottom: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.navy, AppColors.navyLight],
          ),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        child: Row(
          children: [
            const AppLogo(size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    business,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatJalaliFull(now),
                    style: TextStyle(
                      color: Colors.white.withOpacity(.75),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _ClockChip(now: now),
            const SizedBox(width: 4),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: () => showComingSoon(context, title: 'اعلان‌ها'),
              icon: const Badge(
                label: Text('۲'),
                backgroundColor: AppColors.warning,
                child: Icon(Icons.notifications_none_rounded, color: Colors.white),
              ),
            ),
            const SizedBox(width: 4),
            AppAvatar(radius: 19, onTap: () => context.push('/profile')),
          ],
        ),
      ),
    );
  }
}

class _ClockChip extends StatelessWidget {
  const _ClockChip({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(.25)),
      ),
      child: Text(
        formatClock24(now),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
