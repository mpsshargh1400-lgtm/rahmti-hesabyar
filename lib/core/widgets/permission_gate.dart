import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../shared/auth/access_control.dart';
import '../constants/app_colors.dart';

/// گیت دسترسی مسیرها (بند ۶ مرحله ۵)
/// کنترل در لایه مسیریابی انجام می‌شود و در کنار گیت‌های لایه منطق
/// (SessionGuard در مخزن‌ها) عمل می‌کند.
class PermissionGate extends ConsumerWidget {
  const PermissionGate({
    super.key,
    required this.permissions,
    required this.child,
  });

  /// اگر کاربر یکی از این مجوزها را داشته باشد، مسیر باز است.
  final Set<Permission> permissions;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);

    if (user == null) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded,
                  size: 44, color: AppColors.textSecondary),
              const SizedBox(height: 12),
              const Text(
                'برای دسترسی به این بخش وارد شوید',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go('/login'),
                child: const Text('ورود'),
              ),
            ],
          ),
        ),
      );
    }

    final role = AppRoleX.fromCode(user.role);
    final allowed = permissions.any(role.permissions.contains);
    if (!allowed) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          title: const Text('دسترسی ندارید'),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block_rounded, size: 44, color: AppColors.warning),
              const SizedBox(height: 12),
              const Text(
                'نقش شما اجازه دسترسی به این بخش را ندارد.',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'نقش فعلی: ${role.label}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => context.pop(),
                child: const Text('بازگشت'),
              ),
            ],
          ),
        ),
      );
    }

    return child;
  }
}
