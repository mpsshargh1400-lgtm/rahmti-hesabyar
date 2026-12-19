import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import 'database/app_database.dart';

// ─────────────────────────────────────────────────────────────
// انواع گردش انبار و برچسب‌های فارسی
// ─────────────────────────────────────────────────────────────
enum MovementType { entry, exit, adjustment, returned, waste }

extension MovementTypeX on MovementType {
  String get code => switch (this) {
        MovementType.entry => 'in',
        MovementType.exit => 'out',
        MovementType.adjustment => 'adjustment',
        MovementType.returned => 'return',
        MovementType.waste => 'waste',
      };

  String get label => switch (this) {
        MovementType.entry => 'ورود کالا',
        MovementType.exit => 'خروج کالا',
        MovementType.adjustment => 'اصلاح موجودی',
        MovementType.returned => 'برگشت کالا',
        MovementType.waste => 'ضایعات',
      };

  IconData get icon => switch (this) {
        MovementType.entry => Icons.call_received_rounded,
        MovementType.exit => Icons.call_made_rounded,
        MovementType.adjustment => Icons.tune_rounded,
        MovementType.returned => Icons.undo_rounded,
        MovementType.waste => Icons.delete_sweep_rounded,
      };

  Color get fgColor => switch (this) {
        MovementType.entry ||
        MovementType.returned => AppColors.emeraldDark,
        MovementType.exit || MovementType.waste => AppColors.warning,
        MovementType.adjustment => AppColors.navy,
      };

  Color get bgColor => switch (this) {
        MovementType.entry ||
        MovementType.returned => AppColors.successSoft,
        MovementType.exit || MovementType.waste => AppColors.warningSoft,
        MovementType.adjustment => AppColors.infoSoft,
      };

  static MovementType fromCode(String code) => switch (code) {
        'in' => MovementType.entry,
        'out' => MovementType.exit,
        'adjustment' => MovementType.adjustment,
        'return' => MovementType.returned,
        'waste' => MovementType.waste,
        _ => MovementType.exit,
      };
}

/// علت خروج کالا
enum ExitReason { internalUse, waste, manualExit, other }

extension ExitReasonX on ExitReason {
  String get label => switch (this) {
        ExitReason.internalUse => 'مصرف داخلی',
        ExitReason.waste => 'ضایعات',
        ExitReason.manualExit => 'خروج دستی',
        ExitReason.other => 'سایر موارد',
      };

  String get operationCode => switch (this) {
        ExitReason.internalUse => 'internalUse',
        ExitReason.waste => 'wasteExit',
        ExitReason.manualExit => 'manualExit',
        ExitReason.other => 'other',
      };

  MovementType get movementType =>
      this == ExitReason.waste ? MovementType.waste : MovementType.exit;
}

/// نوع ثبت در صفحه ورود کالا
enum EntryOperation { manual, returned }

extension EntryOperationX on EntryOperation {
  String get label => this == EntryOperation.manual ? 'ورود دستی' : 'برگشت کالا';
  String get operationCode =>
      this == EntryOperation.manual ? 'manualEntry' : 'returnIn';
  MovementType get movementType =>
      this == EntryOperation.manual ? MovementType.entry : MovementType.returned;
}

/// برچسب فارسی کدهای عملیات
const Map<String, String> operationLabels = {
  'initial': 'موجودی اولیه',
  'manualEntry': 'ورود دستی',
  'returnIn': 'برگشت کالا',
  'internalUse': 'مصرف داخلی',
  'manualExit': 'خروج دستی',
  'wasteExit': 'ضایعات',
  'other': 'سایر',
  'adjustment': 'اصلاح موجودی',
};

// ─────────────────────────────────────────────────────────────
// وضعیت موجودی کالا
// ─────────────────────────────────────────────────────────────
enum ProductStockStatus { ok, low, outOfStock, inactive }

extension ProductStockStatusX on ProductStockStatus {
  String get label => switch (this) {
        ProductStockStatus.ok => 'موجود',
        ProductStockStatus.low => 'کم‌موجودی',
        ProductStockStatus.outOfStock => 'ناموجود',
        ProductStockStatus.inactive => 'غیرفعال',
      };
  Color get fgColor => switch (this) {
        ProductStockStatus.ok => AppColors.emeraldDark,
        ProductStockStatus.low || ProductStockStatus.outOfStock => AppColors.warning,
        ProductStockStatus.inactive => AppColors.textSecondary,
      };
  Color get bgColor => switch (this) {
        ProductStockStatus.ok => AppColors.successSoft,
        ProductStockStatus.low || ProductStockStatus.outOfStock => AppColors.warningSoft,
        ProductStockStatus.inactive => AppColors.surface,
      };
}

// ─────────────────────────────────────────────────────────────
// مدل‌های نمایشی
// ─────────────────────────────────────────────────────────────
/// کالا به‌همراه موجودی محاسبه‌شده از گردش‌ها
class ProductWithStock {
  const ProductWithStock({
    required this.product,
    required this.categoryName,
    required this.unitName,
    required this.stock,
  });

  final Product product;
  final String? categoryName;
  final String unitName;
  final double stock;

  bool get isActive => product.isActive;

  /// هشدار کمبود موجودی: موجودی ≤ حداقل تعیین‌شده
  /// (اگر حداقل صفر باشد، فقط در «ناموجود شدن» هشدار می‌دهد)
  bool get isLow => isActive && stock <= product.minStock + 1e-9;

  ProductStockStatus get status {
    if (!product.isActive) return ProductStockStatus.inactive;
    if (stock <= 0) return ProductStockStatus.outOfStock;
    if (product.minStock > 0 && stock <= product.minStock + 1e-9) {
      return ProductStockStatus.low;
    }
    return ProductStockStatus.ok;
  }
}

/// یک گردش انبار برای نمایش
class MovementView {
  const MovementView({
    required this.movement,
    required this.productName,
    required this.unitName,
  });

  final InventoryMovement movement;
  final String productName;
  final String unitName;

  MovementType get type => MovementTypeX.fromCode(movement.movementType);
  String? get operationLabel => operationLabels[movement.operationType];
}

/// نتیجه حذف کالا
enum ProductRemovalResult { deleted, deactivated }

/// گزینه‌های مرتب‌سازی فهرست کالاها
enum ProductSort { name, stockAsc, stockDesc, priceAsc, priceDesc }

extension ProductSortX on ProductSort {
  String get label => switch (this) {
        ProductSort.name => 'نام',
        ProductSort.stockAsc => 'موجودی (کم به زیاد)',
        ProductSort.stockDesc => 'موجودی (زیاد به کم)',
        ProductSort.priceAsc => 'قیمت (کم به زیاد)',
        ProductSort.priceDesc => 'قیمت (زیاد به کم)',
      };
}

/// آمار کلی انبار برای داشبورد
class InventoryStats {
  const InventoryStats({
    required this.activeProductCount,
    required this.lowStockCount,
    required this.totalValue,
  });

  final int activeProductCount;
  final int lowStockCount;

  /// ارزش انبار = مجموع (موجودی فعلی × قیمت خرید) کالاها
  final int totalValue;
}

// ─────────────────────────────────────────────────────────────
// خطاها با پیام فارسی
// ─────────────────────────────────────────────────────────────
class DuplicateFieldException implements Exception {
  DuplicateFieldException(this.message);

  final String message;
}

class InsufficientStockException implements Exception {
  InsufficientStockException(this.available);

  final double available;

  String get userMessage =>
      'موجودی کافی نیست؛ موجودی فعلی: ${formatQty(available)}';
}

class ProductNotFoundException implements Exception {
  ProductNotFoundException(this.message);

  final String message;
}
