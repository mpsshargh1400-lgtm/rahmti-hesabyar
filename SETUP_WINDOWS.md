# راه‌اندازی در ویندوز

این پروژه Flutter است. پس از نصب Flutter و Android SDK، در ترمینال VS Code در ریشه پروژه اجرا کنید:

```powershell
flutter doctor -v
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter build apk --debug
```

اگر `flutter pub get` یا build به علت SSL شکست خورد، ابتدا اتصال شبکه و گواهی‌های سیستم را اصلاح کنید؛ اعتبارسنجی SSL را غیرفعال نکنید.

`android/local.properties` در ZIP وجود ندارد، چون مسیرهای آن مخصوص هر رایانه است و Flutter باید آن را در سیستم مقصد تولید کند.
