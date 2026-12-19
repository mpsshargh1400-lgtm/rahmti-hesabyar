import 'package:flutter_riverpod/flutter_riverpod.dart';

/// ساعت زنده دستگاه؛ هر ثانیه یک نمونه تازه از زمان محلی می‌دهد.
/// تبدیل تاریخ شمسی و ارقام فارسی در لایه نمایش انجام می‌شود.
final nowProvider = StreamProvider<DateTime>((ref) {
  return Stream<DateTime>.periodic(
    const Duration(seconds: 1),
    (_) => DateTime.now(),
  );
});
