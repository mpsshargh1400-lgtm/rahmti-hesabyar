import 'package:flutter/material.dart';

enum AlertLevel { lowStock, overdue, unpaidInvoice }

class AlertModel {
  const AlertModel(this.title, this.detail, this.level);

  final String title;
  final String detail;
  final AlertLevel level;
}

class ActivityModel {
  const ActivityModel({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.isIncome,
    required this.icon,
    this.amount,
  });

  final String title;
  final String subtitle;
  final String time;
  final int? amount;
  final bool isIncome;
  final IconData icon;
}

class ProductModel {
  const ProductModel({
    required this.name,
    required this.unit,
    required this.count,
    required this.minCount,
    required this.price,
  });

  final String name;
  final String unit;
  final int count;
  final int minCount;
  final int price;

  bool get isLow => count <= minCount;
}

enum InvoiceStatus { paid, pending, partial }

extension InvoiceStatusX on InvoiceStatus {
  String get label => switch (this) {
        InvoiceStatus.paid => 'پرداخت‌شده',
        InvoiceStatus.pending => 'در انتظار پرداخت',
        InvoiceStatus.partial => 'نیمه‌پرداخت',
      };
}

class InvoiceModel {
  const InvoiceModel({
    required this.id,
    required this.customer,
    required this.date,
    required this.total,
    required this.status,
  });

  final String id;
  final String customer;
  final DateTime date;
  final int total;
  final InvoiceStatus status;
}
