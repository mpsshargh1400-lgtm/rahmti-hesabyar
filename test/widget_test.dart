import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rahmati_hesabyar/app/app.dart';
import 'package:rahmati_hesabyar/app/theme.dart';
import 'package:rahmati_hesabyar/core/constants/app_strings.dart';

void main() {
  setUpAll(() {
    // در تست به اینترنت دسترسی نداریم؛ فونت پیش‌فرض استفاده می‌شود.
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('صفحه شروع نام برند را نشان می‌دهد و به صفحه ورود می‌رود',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: RahmatiApp()));

    // صفحه شروع
    expect(find.text(AppStrings.appName), findsWidgets);

    // گذشتن از تایمر اسپلش و رسیدن به صفحه ورود
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    expect(find.text('خوش آمدید!'), findsOneWidget);
    expect(AppTheme.light.useMaterial3, isTrue);
  });
}
