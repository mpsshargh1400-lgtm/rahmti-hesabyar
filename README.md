# رحمتی حساب‌یار — نسخه نهایی ۱.۰.۰

اپلیکیشن حسابداری و مدیریت کسب‌وکار برای مغازه‌داران و کسب‌وکارهای کوچک؛ کاملاً فارسی و راست‌چین، Material 3، کاملاً آفلاین.

- **مرحله ۱:** رابط کاربری (اسپلش، ورود، داشبورد، پروفایل با عکس، ساعت و تاریخ شمسی)
- **مرحله ۲:** پایگاه داده محلی (Drift/SQLite)، کالا، دسته‌بندی، انبار و گردش کالا
- **مرحله ۳:** حسابداری دوطرفه، اشخاص، صندوق/بانک، دریافت/پرداخت، درآمد/هزینه، بدهکاران/بستانکاران، چک‌ها و گزارش‌ها
- **مرحله ۴:** خرید و فروش واقعی متصل به انبار و حسابداری، برگشت‌ها، میانگین موزون، اعتبار مشتری، سفارش‌ها، ۱۸ گزارش تجاری، PDF و پشتیبان‌گیری
- **مرحله ۵:** حسابرسی خودکار، مغایرت‌گیری، نقش‌ها و دسترسی‌ها، ایندکس‌های عملکردی، امنیت رمز و آماده‌سازی انتشار

## اجرا (Android)

```bash
cd rahmati_hesabyar
flutter create . --org ir.rahmati --project-name rahmati_hesabyar --platforms android
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter run
```

⚠️ `build_runner` پس از هر تغییر در `app_database.dart` الزامی است (فایل تولیدی `app_database.g.dart`).

## ساخت نسخه Release

```bash
flutter build apk --release        # → build/app/outputs/flutter-apk/app-release.apk
flutter build appbundle --release  # → build/app/outputs/bundle/release/app-release.aab
```

- نام نمایشی: «رحمتی حساب‌یار» — شناسه بسته: `ir.rahmati.hesabyar` — نسخه: `1.0.0+5`
- امضا: keystore و `key.properties` خارج از مخزن (الگوی استاندارد Flutter)؛ هیچ کلیدی در گیت نباشد.
- آیکون: تصویر ۱۰۲۴×۱۰۲۴ در `assets/icon/` + بسته `flutter_launcher_icons`.
- مجوزها: دوربین و گالری طبق بخش مجوزهای پایین؛ اینترنت فقط برای دانلود اختیاری فونت.

## مجوز دوربین و گالری (Android)

در `android/app/src/main/AndroidManifest.xml` داخل `<manifest>` و قبل از `<application>`:

```xml
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"
    android:maxSdkVersion="32" />
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
```

## پایگاه داده

- SQLite با **Drift** — نسخه اسکیما **۵**؛ ارتقای خودکار ۱→۵ بدون از دست رفتن داده.
- **۲۵ جدول** شامل: کالا/انبار/تاریخچه قیمت، حسابداری دوطرفه، اشخاص، صندوق/بانک، تراکنش‌ها، چک‌ها، فاکتور فروش/خرید و ردیف‌ها، برگشت‌ها، سفارش‌ها، کاربران و **حسابرسی**.
- قواعد ثابت: هیچ مانده‌ای عدد مستقل نیست (همه از `journal_lines`)؛ موجودی فقط با گردش تغییر می‌کند؛ هر عملیات تجاری سند متوازن اتمیک می‌سازد؛ اسناد قطعی حذف نمی‌شوند؛ حسابرسی فقط درج و در سطح پایگاه داده قفل است.
- بهای تمام‌شده: **میانگین موزون متحرک** بازسازی‌پذیر از گردش‌ها؛ حمل/مالیات خرید به‌صورت شفاف به بهای کالا تخصیص می‌یابد.

## ساختار پروژه

```
lib/
  app/            → app.dart، router.dart، theme.dart
  core/           → رنگ‌ها، متن‌ها، ارقام فارسی، تاریخ شمسی، ویجت‌های مشترک
  data/
    database/     → جداول و پایگاه داده Drift (نسخه ۵) + ایندکس‌ها و تریگرهای حسابرسی
    repositories/ → انبار، کالا، دسته‌بندی، حسابداری، اشخاص، حساب‌های مالی، تراکنش‌ها،
                    چک‌ها، فروش، خرید، سفارش‌ها، گزارش‌های تجاری، مغایرت‌گیری، حسابرسی
    providers.dart → نقطهٔ ورود یکتای ارائه‌دهنده‌ها
  features/       → splash, authentication, dashboard, profile, sales, inventory, finance, more
  shared/
    auth/         → نقش‌ها، مجوزها و کنترل دسترسی لایه منطق
    services/     → auth، backup، pdf، settings، avatar
docs/USER_GUIDE.md → راهنمای کامل فارسی کاربر
test/             → ۱۰ فایل تست (انبار، کالا، حسابداری، فروش، خرید، سفارش/پشتیبان،
                    یکپارچه ۲۱گامی، حسابرسی/مغایرت‌گیری، ویجت)
```

## کتابخانه‌ها
flutter_riverpod، go_router، google_fonts (وزیرمتن)، shamsi_date، image_picker، image_cropper، image، path_provider، shared_preferences، drift، sqlite3_flutter_libs، uuid، pdf، printing، crypto (+ drift_dev و build_runner برای توسعه)

## تست‌ها

```bash
flutter test
```

فایل‌های تست: انبار، کالا، حسابداری (۱۰)، فروش مرحله ۳ (۹)، خرید (۱۱)، فروش مرحله ۴ (۸)، سفارش/پشتیبان (۵)، **یکپارچه ۲۱گامی (۱)**، **حسابرسی و مغایرت‌گیری (۷)** و ویجت اسپلش. جمع کل بیش از ۶۰ تست — نتیجه دقیق پس از اجرای `flutter test` قابل مشاهده است.

## امنیت

- رمز کاربران فقط به‌صورت هش (sha256 + salt) — رمز پیش‌فرض مدیر اصلی: `1234` (الزام تغییر پس از اولین ورود).
- حسابرسی خودکار و قفل‌شده؛ کنترل مجوز عملیات حساس در لایه منطق.
- محدودیت‌های مستند: صفحه ورود نمایشی، رمزگذاری فایل دیتابیس (SQLCipher) پیاده نشده. جزئیات: `docs/USER_GUIDE.md` بخش امنیت.

## کلید API
برنامه به هیچ سرویس ابری متصل نیست و کلید OpenRouter لازم ندارد. اگر ابزار توسعه به OpenRouter متصل می‌کنید، کلید فقط در تنظیمات امن همان ابزار ذخیره شود — هرگز در کد یا گیت.
