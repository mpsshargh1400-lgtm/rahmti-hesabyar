import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'category_picker_sheet.dart' show allCategoriesKey;

/// صفحه جزئیات کالا: مشخصات، موجودی، عملیات و تاریخچه گردش
class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

enum _DateRange { all, today, week, month }

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  MovementType? _typeFilter;
  _DateRange _dateRange = _DateRange.all;

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showAdjustSheet(ProductWithStock item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AdjustSheet(product: item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final productAsync = ref.watch(productWithStockFamily(widget.productId));
    final movementsAsync = ref.watch(productMovementsFamily(widget.productId));
    final item = productAsync.valueOrNull;

    if (item == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('جزئیات کالا')),
        body: productAsync.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'کالا یافت نشد',
                subtitle: 'ممکن است این کالا حذف شده باشد.',
              ),
      );
    }

    final movements = movementsAsync.valueOrNull ?? const <MovementView>[];
    final filtered = _filterMovements(movements);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text(item.product.name),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('ویرایش کالا')),
              PopupMenuItem(
                value: 'toggle',
                child: Text(item.isActive ? 'غیرفعال کردن کالا' : 'فعال‌سازی کالا'),
              ),
            ],
            onSelected: (value) async {
              if (value == 'edit') {
                context.push('/inventory/product/${widget.productId}/edit');
              } else if (value == 'toggle') {
                await ref
                    .read(productRepositoryProvider)
                    .setActive(widget.productId, !item.isActive);
                if (mounted) {
                  _snack(item.isActive ? 'کالا غیرفعال شد.' : 'کالا فعال شد.');
                }
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _SummaryCard(item: item),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/inventory/stock-in?product=${widget.productId}'),
                  icon: const Icon(Icons.call_received_rounded, size: 17),
                  label: const Text('ورود کالا',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/inventory/stock-out?product=${widget.productId}'),
                  icon: const Icon(Icons.call_made_rounded, size: 17),
                  label: const Text('خروج کالا',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showAdjustSheet(item),
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: const Text('اصلاح موجودی',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'تاریخچه گردش',
            subtitle: 'موجودی فعلی از مجموع همین گردش‌ها محاسبه می‌شود.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in MovementType.values)
                      ChoiceChip(
                        label: Text(type.label),
                        selected: _typeFilter == type,
                        showCheckmark: false,
                        selectedColor: type.bgColor,
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _typeFilter == type ? type.fgColor : AppColors.textSecondary,
                        ),
                        onSelected: (selected) =>
                            setState(() => _typeFilter = selected ? type : null),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final range in _DateRange.values)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(_dateLabel(range)),
                            selected: _dateRange == range,
                            showCheckmark: false,
                            selectedColor: AppColors.infoSoft,
                            labelStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _dateRange == range
                                  ? AppColors.navy
                                  : AppColors.textSecondary,
                            ),
                            onSelected: (_) => setState(() => _dateRange = range),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'گردشی در این بازه ثبت نشده است.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  )
                else
                  Column(
                    children: [
                      for (var i = 0; i < filtered.length; i++) ...[
                        if (i > 0) const Divider(height: 16),
                        _MovementTile(view: filtered[i]),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<MovementView> _filterMovements(List<MovementView> movements) {
    final now = DateTime.now();
    DateTime? since;
    switch (_dateRange) {
      case _DateRange.all:
        since = null;
      case _DateRange.today:
        since = DateTime(now.year, now.month, now.day);
      case _DateRange.week:
        since = now.subtract(const Duration(days: 7));
      case _DateRange.month:
        since = now.subtract(const Duration(days: 30));
    }
    return movements
        .where((m) =>
            (_typeFilter == null || m.type == _typeFilter) &&
            (since == null || m.movement.createdAt.isAfter(since)))
        .toList();
  }

  String _dateLabel(_DateRange range) => switch (range) {
        _DateRange.all => 'همه تاریخ‌ها',
        _DateRange.today => 'امروز',
        _DateRange.week => '۷ روز',
        _DateRange.month => '۳۰ روز',
      };
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.item});

  final ProductWithStock item;

  @override
  Widget build(BuildContext context) {
    final product = item.product;
    final status = item.status;
    final rows = <(String, String)>[
      ('کد کالا', product.code == null ? '—' : toFa(product.code!)),
      ('بارکد', product.barcode == null ? '—' : toFa(product.barcode!)),
      ('دسته‌بندی', item.categoryName ?? '—'),
      ('واحد اندازه‌گیری', item.unitName),
      ('قیمت خرید', formatMoney(product.purchasePrice)),
      ('قیمت فروش', formatMoney(product.salePrice)),
      ('حداقل موجودی', formatQty(product.minStock)),
      ('تاریخ ایجاد', formatJalaliDateTime(product.createdAt)),
      ('آخرین ویرایش', formatJalaliDateTime(product.updatedAt)),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'موجودی فعلی',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatQty(item.stock)} ${item.unitName}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: status.bgColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  status.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: status.fgColor,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Text(row.$1,
                      style: const TextStyle(
                          fontSize: 11.5, color: AppColors.textSecondary)),
                  const Spacer(),
                  Text(row.$2,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary)),
                ],
              ),
            ),
          if (product.description != null && product.description!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                product.description!,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                  height: 1.7,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MovementTile extends StatelessWidget {
  const _MovementTile({required this.view});

  final MovementView view;

  @override
  Widget build(BuildContext context) {
    final m = view.movement;
    final type = view.type;
    final qtyText = m.quantity >= 0
        ? '+${formatQty(m.quantity)}'
        : '−${formatQty(m.quantity.abs())}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: type.bgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(type.icon, size: 16, color: type.fgColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type.label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (view.operationLabel != null) view.operationLabel!,
                    if (m.note != null && m.note!.isNotEmpty) m.note!,
                    formatJalaliDateTime(m.createdAt),
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$qtyText ${view.unitName}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: m.quantity >= 0 ? AppColors.emeraldDark : AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdjustSheet extends ConsumerStatefulWidget {
  const _AdjustSheet({required this.product});

  final ProductWithStock product;

  @override
  ConsumerState<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends ConsumerState<_AdjustSheet> {
  final _countedController = TextEditingController();
  final _reasonController = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _countedController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    final counted = faToDouble(_countedController.text);
    if (counted == null || counted < 0) {
      _snack('موجودی واقعی را درست وارد کنید.');
      return;
    }
    if (_reasonController.text.trim().isEmpty) {
      _snack('دلیل اصلاح موجودی اجباری است.');
      return;
    }
    setState(() => _saving = true);
    try {
      final changed = await ref.read(inventoryRepositoryProvider).adjustStock(
            productId: widget.product.product.id,
            countedQty: counted,
            reason: _reasonController.text,
            date: DateTime.now(),
          );
      if (!mounted) return;
      _snack(changed ? 'موجودی اصلاح شد.' : 'موجودی تغییر نکرد.');
      Navigator.pop(context);
    } on ArgumentError catch (e) {
      _snack(e.message?.toString() ?? 'ورودی نامعتبر است.');
    } catch (_) {
      _snack('اصلاح موجودی انجام نشد.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اصلاح موجودی',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.product.product.name} — موجودی ثبت‌شده: ${formatQty(widget.product.stock)} ${widget.product.unitName}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _countedController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'موجودی واقعی (شمارش دقیق)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonController,
                decoration: const InputDecoration(
                  labelText: 'دلیل اصلاح *',
                  hintText: 'مثلاً شمارش فیزیکی انبار',
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? '...' : 'ثبت اصلاح'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
