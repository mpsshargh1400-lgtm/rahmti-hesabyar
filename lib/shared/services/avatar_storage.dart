import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ذخیره و بازیابی محلی عکس پروفایل در پوشه اسناد برنامه.
/// عکس به ۶۴۰ پیکسل کوچک و با کیفیت مناسب فشرده می‌شود تا حجم کم بماند.
class AvatarStorage {
  AvatarStorage._();

  static final AvatarStorage instance = AvatarStorage._();

  static const String _prefKey = 'profile_avatar_file';

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}profile_avatar.jpg');
  }

  Future<String?> current() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(_prefKey);
      if (name == null) return null;
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}$name');
      if (await file.exists()) return file.path;
      await prefs.remove(_prefKey);
      return null;
    } catch (_) {
      // در محیط بدون سرویس‌های پلتفرم (مثل تست)، بدون عکس ادامه می‌دهیم.
      return null;
    }
  }

  Future<String> saveFrom(String sourcePath) async {
    final file = await _file();
    Uint8List bytes = await File(sourcePath).readAsBytes();
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        final resized = img.copyResize(
          decoded,
          width: decoded.width > 640 ? 640 : decoded.width,
        );
        bytes = Uint8List.fromList(img.encodeJpg(resized, quality: 88));
      }
    } catch (_) {
      // در صورت خطا در پردازش، فایل اصلی ذخیره می‌شود.
    }
    await file.writeAsBytes(bytes, flush: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, file.uri.pathSegments.last);
    return file.path;
  }

  Future<void> clear() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // حذف فایل حیاتی نیست؛ فقط مرجع پاک می‌شود.
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKey);
  }
}
