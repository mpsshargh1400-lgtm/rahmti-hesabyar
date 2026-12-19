import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../shared/services/backup_service.dart';

/// پشتیبان‌گیری و بازیابی محلی (بند ۱۶) + تنظیمات ارزش‌گذاری (بند ۵)
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;
  List<File> _backups = const [];
  DateTime? _lastBackup;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final service = ref.read(backupServiceProvider);
    final backups = await service.listBackups();
    final last = await service.lastBackupTime();
    if (mounted) {
      setState(() {
        _backups = backups;
        _lastBackup = last;
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _createBackup() async {
    setState(() => _busy = true);
    try {
      final file = await ref.read(backupServiceProvider).createBackup();
      await _refresh();
      _snack('نسخه پشتیبان ذخیره شد: ${file.uri.pathSegments.last}');
    } catch (error) {
      _snack('تهیه نسخه پشتیبان انجام نشد: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkHealth(File file) async {
    setState(() => _busy = true);
    try {
      final health = await ref.read(backupServiceProvider).checkHealth(file);
      _snack(health.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(File file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('بازیابی نسخه پشتیبان'),
        content: const Text(
          'با بازیابی، تمام داده فعلی با محتوای نسخه پشتیبان جایگزین می‌شود.\n\n'
          '• قبل از بازیابی، از داده فعلی نسخه پشتیبان امنیتی گرفته می‌شود.\n'
          '• اگر فایل پشتیبان سالم نباشد، بازیابی انجام نمی‌شود.',
          style: TextStyle(fontSize: 12.5, height: 1.8),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('بازیابی'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      // اتصال فعلی بسته می‌شود و پس از بازیابی نوسازی می‌شود.
      final result = await ref.read(backupServiceProvider).restoreFrom(
            file,
            closeDatabase: () async {
              try {
                final db = ref.read(appDatabaseProvider);
                await db.close();
              } catch (_) {
                // اتصال از قبل بسته شده است.
              }
            },
          );
      if (result.success) {
        ref.invalidate(appDatabaseProvider);
        await _refresh();
        _snack('${result.message} اگر صفحه‌ها به‌روز نشدند، برنامه را دوباره باز کنید.');
      } else {
        _snack(result.message);
      }
    } catch (error) {
      _snack('بازیابی انجام نشد: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('پشتیبان‌گیری و تنظیمات'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // ── تنظیمات ارزش‌گذاری ──
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'روش ارزش‌گذاری موجودی',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'میانگین موزون متحرک (Moving Weighted Average)\n'
                  'با هر ورود جدید، میانگین بهای موجودی به‌روز می‌شود و بهای تمام‌شده فروش از همین میانگین محاسبه می‌گردد. '
                  'این روش از روی گردش‌های انبار قابل بازسازی است و تغییر روش فقط از طریق فرایند کنترل‌شده و با حفظ سابقه ممکن است.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    height: 1.7,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── پشتیبان‌گیری ──
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.backup_rounded, size: 20, color: AppColors.navy),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'نسخه پشتیبان پایگاه داده',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _lastBackup == null
                                ? 'هنوز پشتیبانی گرفته نشده است.'
                                : 'آخرین پشتیبان: ${formatJalaliDateTime(_lastBackup!)}',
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
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _busy ? null : _createBackup,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('تهیه نسخه پشتیبان جدید'),
                ),
                const SizedBox(height: 6),
                const Text(
                  'کل پایگاه داده (همه جداول) در پوشه اسناد برنامه ذخیره می‌شود؛ برای انتقال به جای دیگر، فایل را کپی کنید.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── فهرست پشتیبان‌ها ──
          if (_backups.isEmpty)
            const EmptyState(
              icon: Icons.folder_off_rounded,
              title: 'پشتیبانی وجود ندارد',
              subtitle: 'با دکمه بالا اولین نسخه پشتیبان را بسازید.',
            )
          else
            for (final file in _backups)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.description_rounded,
                        size: 20, color: AppColors.navy),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            file.uri.pathSegments.last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${formatJalaliShort(file.statSync().modified)} — ${formatQty(file.lengthSync() / 1024)} کیلوبایت',
                            style: const TextStyle(
                                fontSize: 10, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'بررسی سلامت',
                      onPressed: _busy ? null : () => _checkHealth(file),
                      icon: const Icon(Icons.fact_check_rounded, size: 20),
                      color: AppColors.navy,
                    ),
                    IconButton(
                      tooltip: 'بازیابی',
                      onPressed: _busy ? null : () => _restore(file),
                      icon: const Icon(Icons.restore_rounded, size: 20),
                      color: AppColors.warning,
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
