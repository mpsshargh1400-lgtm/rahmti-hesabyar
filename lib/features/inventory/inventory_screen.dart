import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'category_picker_sheet.dart';

/// صفحه انبار (مرحله دوم): مدیریت واقعی کالاها روی پایگاه داده —
/// جست‌وجو، فیلتر دسته‌بندی، مرتب‌سازی، کم‌موجودی و غیرفعال‌ها
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  String _query = '';
  String? _categoryId;
  ProductSort _sort = ProductSort.name;
  bool _lowOnly = false;
  bool _showInactive = false;

  bool _matches(ProductWithStock p) {
    final query = _query.trim();
    if (query.isNotEmpty) {
      final queryEn = enDigits(query);
      final code = p.product.code;
      final barcode = p.product.barcode;
      final match = p.product.name.contains(query) ||
          (code?.contains(query) ?? false) ||
          (code != null && enDigits(code).contains(queryEn)) ||
          (barcode?.contains(query) ?? false) ||
          (barcode != null && enDigits(barcode).contains(queryEn));
      if (!match) return false;
    }
    if (_categoryId != null && p.product.categoryId != _categoryId) return false;
    if (!_showInactive && !p.isActive) return false;
    if (_lowOnly && !p.isLow) return false;
    return true;
  }

  List<ProductWithStock> _applyFilters(List<ProductWithStock> products) {
    final list = products.where(_matches).toList();
    switch (_sort) {
      case ProductSort.name:
        list.sort((a, b) => a.product.name.compareTo(b.product.name));
      case ProductSort.stockAsc:
        list.sort((a, b) => a.stock.compareTo(b.stock));
      case ProductSort.stockDesc:
        list.sort((a, b) => b.stock.compareTo(a.stock));
      case ProductSort.priceAsc:
        list.sort((a, b) => a.product.salePrice.compareTo(b.product.salePrice));
      case ProductSort.priceDesc:
        list.sort((a, b) => b.product.salePrice.compareTo(a.product.salePrice));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsWithStockProvider);
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
    final products = productsAsync.valueOrNull ?? const <ProductWithStock>[];
    final filtered = _applyFilters(products);

    String categoryLabel = 'همه دسته‌ها';
    if (_categoryId != null) {
      final matches = categories.where((c) => c.id == _categoryId).toList();
      categoryLabel = matches.isEmpty ? 'همه دسته‌ها' : matches.first.name;
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('انبار'),
        actions: [
          IconButton(
            tooltip: 'مدیریت دسته‌بندی‌ها',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => showCategoryManagerSheet(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/inventory/new-product'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('کالای جدید'),
      ),
      body: productsAsync.isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      hintText: 'جست‌وجوی نام، کد یا بارکد کالا',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    children: [
                      FilterChip(
                        label: const Text('کم‌موجودی'),
                        selected: _lowOnly,
                        showCheckmark: false,
                        selectedColor: AppColors.warningSoft,
                        checkmarkColor: AppColors.warning,
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _lowOnly ? AppColors.warning : AppColors.textSecondary,
                        ),
                        onSelected: (value) => setState(() => _lowOnly = value),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('غیرفعال‌ها'),
                        selected: _showInactive,
                        showCheckmark: false,
                        selectedColor: AppColors.infoSoft,
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _showInactive ? AppColors.navy : AppColors.textSecondary,
                        ),
                        onSelected: (value) => setState(() => _showInactive = value),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        label: Text('دسته: $categoryLabel'),
                        labelStyle: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                        onPressed: () async {
                          final selected = await showCategoryPickerSheet(
                            context,
                            allowAll: true,
                          );
                          if (selected == null) return; // کاربر شیت را بست
                          if (!mounted) return;
                          setState(() => _categoryId =
                              selected == allCategoriesKey ? null : selected);
                        },
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        label: Text('مرتب‌سازی: ${_sort.label}'),
                        labelStyle: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                        onPressed: () => _pickSort(),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => context.push('/inventory/stock-in'),
                          icon: const Icon(Icons.call_received_rounded, size: 17),
                          label: const Text('ثبت ورود کالا',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => context.push('/inventory/stock-out'),
                          icon: const Icon(Icons.call_made_rounded, size: 17),
                          label: const Text('ثبت خروج کالا',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _buildList(filtered, products.isEmpty),
                ),
              ],
            ),
    );
  }

  Widget _buildList(List<ProductWithStock> filtered, bool noProductsAtAll) {
    if (noProductsAtAll) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'هنوز کالایی ثبت نشده است',
              subtitle: 'اولین کالای خود را ثبت کنید تا مدیریت انبار شروع شود.',
            ),
            const SizedBox(height: 4),
            ElevatedButton.icon(
              onPressed: () => context.push('/inventory/new-product'),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('افزودن کالای جدید'),
            ),
          ],
        ),
      );
    }
    if (filtered.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: 'موردی یافت نشد',
        subtitle: 'عبارت جست‌وجو یا فیلترها را تغییر دهید.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = filtered[index];
        return _ProductRow(
          item: item,
          onTap: () => context.push('/inventory/product/${item.product.id}'),
        );
      },
    );
  }

  Future<void> _pickSort() async {
    final selected = await showModalBottomSheet<ProductSort>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('مرتب‌سازی بر اساس',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              ),
              for (final sort in ProductSort.values)
                ListTile(
                  dense: true,
                  title: Text(sort.label, style: const TextStyle(fontSize: 13)),
                  trailing: sort == _sort
                      ? const Icon(Icons.check_rounded, color: AppColors.navy)
                      : null,
                  onTap: () => Navigator.pop(sheetContext, sort),
                ),
            ],
          ),
        );
      },
    );
    if (selected != null) setState(() => _sort = selected);
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.item, required this.onTap});

  final ProductWithStock item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final product = item.product;
    final status = item.status;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (product.code != null) 'کد: ${toFa(product.code!)}',
                      if (item.categoryName != null) item.categoryName!,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'خرید: ${formatMoney(product.purchasePrice, withUnit: false)} — فروش: ${formatMoney(product.salePrice, withUnit: false)}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${formatQty(item.stock)} ${item.unitName}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: status.bgColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    status.label,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: status.fgColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
