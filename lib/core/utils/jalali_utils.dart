import 'package:shamsi_date/shamsi_date.dart';

import 'persian_utils.dart';

const List<String> _months = [
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

// DateTime.weekday: دوشنبه=1 ... یکشنبه=7
const Map<int, String> _weekdayNames = {
  1: 'دوشنبه',
  2: 'سه‌شنبه',
  3: 'چهارشنبه',
  4: 'پنجشنبه',
  5: 'جمعه',
  6: 'شنبه',
  7: 'یکشنبه',
};

/// تاریخ شمسی کامل از ساعت دستگاه
/// مثال: «شنبه ۲۲ آذر ۱۴۰۵»
String formatJalaliFull(DateTime dt) {
  final j = Jalali.fromDateTime(dt);
  final weekdayName = _weekdayNames[dt.weekday] ?? '';
  return '$weekdayName ${toFa(j.day.toString())} ${_months[j.month - 1]} ${toFa(j.year.toString())}';
}

/// تاریخ شمسی کوتاه — مثال: «۲۰ آذر»
String formatJalaliShort(DateTime dt) {
  final j = Jalali.fromDateTime(dt);
  return '${toFa(j.day.toString())} ${_months[j.month - 1]}';
}

/// تاریخ و ساعت شمسی — مثال: «۲۰ آذر ۱۴۰۵، ۱۰:۳۰»
String formatJalaliDateTime(DateTime dt) {
  final j = Jalali.fromDateTime(dt);
  String two(int value) => value.toString().padLeft(2, '0');
  final time = toFa('${two(dt.hour)}:${two(dt.minute)}');
  return '${toFa(j.day.toString())} ${_months[j.month - 1]} ${toFa(j.year.toString())}، $time';
}

/// برچسب ماه شمسی برای گزارش‌ها — مثال: «آذر ۱۴۰۵»
String jalaliMonthLabel(DateTime dt) {
  final j = Jalali.fromDateTime(dt);
  return '${_months[j.month - 1]} ${toFa(j.year.toString())}';
}

/// ساعت زنده ۲۴ ساعته با ارقام فارسی — مثال: «۱۰:۳۰:۴۵»
String formatClock24(DateTime dt) {
  String two(int value) => value.toString().padLeft(2, '0');
  return toFa('${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}');
}

/// برچسب ماه‌های شمسی برای نمودار ماهانه (قدیمی‌ترین تا جدیدترین)
List<String> lastMonthLabels(int count, {DateTime? reference}) {
  final base = Jalali.fromDateTime(reference ?? DateTime.now());
  final labels = <String>[];
  for (var i = count - 1; i >= 0; i--) {
    final total = base.year * 12 + (base.month - 1) - i;
    final month = (total % 12) + 1;
    labels.add(_months[month - 1]);
  }
  return labels;
}
