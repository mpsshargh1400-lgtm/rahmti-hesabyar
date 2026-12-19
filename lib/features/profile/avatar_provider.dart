import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/services/avatar_storage.dart';

/// وضعیت عکس پروفایل: مسیر فایل محلی یا null (آواتار پیش‌فرض)
class AvatarNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() => AvatarStorage.instance.current();

  Future<void> save(String sourcePath) async {
    final savedPath = await AvatarStorage.instance.saveFrom(sourcePath);
    state = AsyncData(savedPath);
  }

  Future<void> remove() async {
    await AvatarStorage.instance.clear();
    state = const AsyncData<String?>(null);
  }
}

final avatarProvider =
    AsyncNotifierProvider<AvatarNotifier, String?>(AvatarNotifier.new);
