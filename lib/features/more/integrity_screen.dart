import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/reconciliation_repository.dart';

/// بررسی مغایرت‌ها — فقط شناسایی و پیشنهاد؛ هیچ اصلاح خودکاری (بند ۴)
final reconciliationIssuesProvider =
    FutureProvider.autoDispose<List<ReconciliationIssue>>((ref) {
  return ref.watch(reconciliationRepositoryProvider).runAllChecks();
});

class IntegrityScreen extends ConsumerWidget {
  const IntegrityScreen({super.key});

  Color _bg(ReconciliationSeverity severity) => switch (severity) {
        ReconciliationSeverity.error => AppColors.warningSoft,
        ReconciliationSeverity.warning => AppColors.infoSoft,
        ReconciliationSeverity.info => AppColors.surface,
      };

  Color _fg(ReconciliationSeverity severity) => switch (severity) {
        ReconciliationSeverity.error => AppColors.warning,
        ReconciliationSeverity.warning => AppColors.navy,
        ReconciliationSeverity.info => AppColors.textSecondary,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final issuesAsync = ref.watch(reconciliationIssuesProvider);
    final auditAsync = ref.watch(recentAuditProvider);
    final auditLogs = auditAsync.valueOrNull ?? const <AuditLog>[];

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('کنترل صحت و مغایرت‌گیری'),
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
              'این بررسی، اسناد حسابداری، انبار و فاکتورها را با هم مقایسه می‌کند. '
              'هیچ اصلاح خودکاری انجام نمی‌شود؛ فقط نوع و محل مغایرت، مبلغ اختلاف و '
              'راهکار پیشنهادی نمایش داده می‌شود.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary, height: 1.7),
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => ref.invalidate(reconciliationIssuesProvider),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('بررسی مجدد'),
          ),
          const SizedBox(height: 14),
          issuesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'اجرای بررسی انجام نشد؛ دوباره تلاش کنید.',
                style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
              ),
            ),
            data: (issues) => issues.isEmpty
                ? Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.successSoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_rounded,
                            size: 20, color: AppColors.emeraldDark),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'هیچ مغایرتی یافت نشد؛ اسناد، انبار و فاکتورها هم‌خوان‌اند.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emeraldDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'مغایرت‌های یافت‌شده (${issues.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final issue in issues)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _bg(issue.severity),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      issue.severity.label,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: _fg(issue.severity),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      issue.title,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                issue.detail,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                  height: 1.6,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'راهکار پیشنهادی: ${issue.suggestion}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textPrimary,
                                  height: 1.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 18),

          // ── تاریخچه فعالیت (حسابرسی) ──
          Row(
            children: [
              const Expanded(
                child: Text(
                  'تاریخچه فعالیت (حسابرسی)',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                'فقط درج — قابل حذف نیست',
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (auditLogs.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'هنوز رخدادی ثبت نشده است.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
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
                  for (var i = 0; i < auditLogs.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 16),
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.history_rounded,
                        size: 18,
                        color: AppColors.navy,
                      ),
                      title: Text(
                        auditLogs[i].action,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (auditLogs[i].description != null &&
                              auditLogs[i].description!.isNotEmpty)
                            auditLogs[i].description!,
                          if (auditLogs[i].afterValue != null)
                            auditLogs[i].afterValue!,
                          formatJalaliDateTime(auditLogs[i].createdAt),
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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
          const Center(
            child: EmptyState(
              icon: Icons.verified_user_rounded,
              title: '',
              subtitle: 'رخدادهای مهم (کالا، انبار، فروش، خرید، اسناد و مالی) '
                  'به‌طور خودکار در سطح پایگاه داده ثبت می‌شوند.',
            ),
          ),
        ],
      ),
    );
  }
}
