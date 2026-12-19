import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../data/database/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// مقدار ویژه برای گزینه «همه دسته‌ها» در فیلتر
const String allCategoriesKey = '__all__';

/// نمایش/انتخاب دسته‌بندی‌ها (برای فیلتر و فرم کالا)
Future<String?> showCategoryPickerSheet(
  BuildContext context, {
  bool allowAll = false,
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (_) => _CategoryPickerSheet(allowAll: allowAll),
  );
}

/// مدیریت کامل دسته‌بندی‌ها (افزودن، ویرایش، حذف)
Future<void> showCategoryManagerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _CategoryManagerSheet(),
  );
}

class _CategoryPickerSheet extends ConsumerWidget {
  const _CategoryPickerSheet({required this.allowAll});

  final bool allowAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'انتخاب دسته‌بندی',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (allowAll)
                    ListTile(
                      dense: true,
                      title: const Text('همه دسته‌ها',
                          style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                      onTap: () => Navigator.pop(context, allCategoriesKey),
                    ),
                  for (final category in categories)
                    ListTile(
                      dense: true,
                      title: Text(category.name,
                          style: const TextStyle(fontSize: 13)),
                      onTap: () => Navigator.pop(context, category.id),
                    ),
                ],
              ),
            ),
            const Divider(height: 16),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                showCategoryManagerSheet(context);
              },
              icon: const Icon(Icons.settings_rounded, size: 18),
              label: const Text('مدیریت دسته‌بندی‌ها'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryManagerSheet extends ConsumerStatefulWidget {
  const _CategoryManagerSheet();

  @override
  ConsumerState<_CategoryManagerSheet> createState() => _CategoryManagerSheetState();
}

class _CategoryManagerSheetState extends ConsumerState<_CategoryManagerSheet> {
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _snack('نام دسته‌بندی را وارد کنید.');
      return;
    }
    try {
      await ref.read(categoryRepositoryProvider).add(name);
      _nameController.clear();
      _snack('دسته‌بندی اضافه شد.');
    } on DuplicateFieldException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ثبت دسته‌بندی انجام نشد.');
    }
  }

  Future<void> _rename(Category category) async {
    final controller = TextEditingController(text: category.name);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('ویرایش دسته‌بندی'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'نام دسته‌بندی'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('لغو'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('ذخیره'),
            ),
          ],
        );
      },
    );
    if (saved != true) return;
    try {
      await ref
          .read(categoryRepositoryProvider)
          .update(category.id, controller.text);
      _snack('دسته‌بندی به‌روزرسانی شد.');
    } on DuplicateFieldException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('ذخیره انجام نشد.');
    }
  }

  Future<void> _delete(Category category) async {
    final ok = await ref.read(categoryRepositoryProvider).delete(category.id);
    if (!ok) {
      _snack('این دسته‌بندی به کالاها متصل است و حذف نشد.');
    } else {
      _snack('دسته‌بندی حذف شد.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'دسته‌بندی‌ها',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        hintText: 'نام دسته‌بندی جدید',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _add,
                    child: const Text('افزودن'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (categories.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'دسته‌بندی ثبت نشده است.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: categories.length,
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      return ListTile(
                        dense: true,
                        title: Text(category.name,
                            style: const TextStyle(fontSize: 13)),
                        subtitle: category.description == null
                            ? null
                            : Text(category.description!,
                                style: const TextStyle(fontSize: 10.5)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_rounded,
                                  size: 18, color: AppColors.navy),
                              tooltip: 'ویرایش',
                              onPressed: () => _rename(category),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 18, color: AppColors.warning),
                              tooltip: 'حذف',
                              onPressed: () => _delete(category),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
