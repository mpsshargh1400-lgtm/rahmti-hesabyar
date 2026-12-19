import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/profile/avatar_provider.dart';
import '../constants/app_colors.dart';

/// آواتار کاربر؛ در نبود عکس، آواتار پیش‌فرض نشان داده می‌شود.
class AppAvatar extends ConsumerWidget {
  const AppAvatar({super.key, this.radius = 20, this.onTap});

  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = ref.watch(avatarProvider).valueOrNull;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.08),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: CircleAvatar(
          radius: radius,
          backgroundColor: AppColors.successSoft,
          backgroundImage: path != null ? FileImage(File(path)) : null,
          onBackgroundImageError: path != null ? (error, stackTrace) {} : null,
          child: path == null
              ? Icon(Icons.person_rounded, size: radius, color: AppColors.navyLight)
              : null,
        ),
      ),
    );
  }
}
