/// ابزارهای نمایش اعداد فارسی و مبالغ

const List<String> _faDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

/// تبدیل ارقام لاتین به فارسی
String toFa(String input) {
  return input.replaceAllMapped(
    RegExp(r'[0-9]'),
    (match) => _faDigits[int.parse(match.group(0)!)],
  );
}

/// تبدیل ارقام فارسی/عربی به لاتین (برای اعتبارسنجی ورودی)
String enDigits(String input) {
  return input
      .replaceAll('۰', '0')
      .replaceAll('۱', '1')
      .replaceAll('۲', '2')
      .replaceAll('۳', '3')
      .replaceAll('۴', '4')
      .replaceAll('۵', '5')
      .replaceAll('۶', '6')
      .replaceAll('۷', '7')
      .replaceAll('۸', '8')
      .replaceAll('۹', '9')
      .replaceAll('٠', '0')
      .replaceAll('١', '1')
      .replaceAll('٢', '2')
      .replaceAll('٣', '3')
      .replaceAll('٤', '4')
      .replaceAll('٥', '5')
      .replaceAll('٦', '6')
      .replaceAll('٧', '7')
      .replaceAll('٨', '8')
      .replaceAll('٩', '9');
}

String _withThousands(String digits) {
  return digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => '٬',
  );
}

/// نمایش مبلغ با جداکننده هزارگان و ارقام فارسی
/// مثال: 1540000 → ۱٬۵۴۰٬۰۰۰ تومان
String formatMoney(num amount, {bool withUnit = true}) {
  final negative = amount < 0;
  final grouped = _withThousands(amount.round().abs().toString());
  final sign = negative ? '−' : '';
  return '$sign${toFa(grouped)}${withUnit ? ' تومان' : ''}';
}

/// نمایش تعداد با جداکننده هزارگان و ارقام فارسی
String formatCount(num count) => toFa(_withThousands(count.round().toString()));

/// نمایش خلاصه مبلغ برای نمودار و کارت‌ها
/// مثال: 15400000 → ۱۵٫۴ م
String formatCompactToman(num amount) {
  final millions = amount / 1000000;
  String text;
  if (millions.abs() >= 100) {
    text = millions.round().toString();
  } else if (millions.abs() >= 10) {
    text = millions.toStringAsFixed(0);
  } else {
    text = millions.toStringAsFixed(1);
  }
  return '${toFa(text.replaceAll('.', '٫'))} م';
}

/// نمایش تعداد: اگر صحیح باشد بدون اعشار، در غیر این صورت حداکثر سه رقم اعشار
/// مثال: 5 → ۵ — 2.5 → ۲٫۵
String formatQty(num qty) {
  final value = qty.toDouble();
  if (value == value.roundToDouble()) {
    return toFa(value.round().toString());
  }
  var text = value.toStringAsFixed(3);
  text = text.replaceAll(RegExp(r'0+$'), '');
  text = text.replaceAll(RegExp(r'\.$'), '');
  return toFa(text.replaceAll('.', '٫'));
}

/// خواندن عدد اعشاری از ورودی کاربر (ارقام فارسی و جداکننده‌های فارسی)
double? faToDouble(String? raw) {
  if (raw == null) return null;
  var text = enDigits(raw).trim();
  text = text.replaceAll('٬', '').replaceAll(',', '').replaceAll('٫', '.').replaceAll('،', '.');
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

/// خواندن عدد صحیح از ورودی کاربر (برای مبالغ بر حسب تومان)
int? faToInt(String? raw) {
  final value = faToDouble(raw);
  if (value == null) return null;
  return value.round();
}
