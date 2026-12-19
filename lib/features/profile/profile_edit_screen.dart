import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/app_colors.dart';
import '../../core/widgets/app_avatar.dart';
import 'avatar_provider.dart';
import 'profile_provider.dart';

/// صفحه ویرایش پروفایل: عکس، نام، شماره موبایل و نام کسب‌وکار
class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _businessController = TextEditingController();
  bool _filled = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _businessController.dispose();
    super.dispose();
  }

  void _fillFromProfile(ProfileData profile) {
    if (_filled) return;
    _filled = true;
    _nameController.text = profile.name;
    _phoneController.text = profile.phone;
    _businessController.text = profile.business;
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _changePhoto() async {
    final hasPhoto = ref.read(avatarProvider).valueOrNull != null;
    int action = 0; // ۱: گالری — ۲: دوربین — ۳: حذف
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'تغییر عکس پروفایل',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: AppColors.navy),
                title: const Text('انتخاب از گالری'),
                onTap: () {
                  action = 1;
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: AppColors.navy),
                title: const Text('گرفتن عکس با دوربین'),
                onTap: () {
                  action = 2;
                  Navigator.pop(sheetContext);
                },
              ),
              if (hasPhoto)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: AppColors.warning),
                  title: const Text('حذف عکس فعلی'),
                  onTap: () {
                    action = 3;
                    Navigator.pop(sheetContext);
                  },
                ),
            ],
          ),
        );
      },
    );

    if (action == 0 || !mounted) return;

    if (action == 3) {
      await ref.read(avatarProvider.notifier).remove();
      if (mounted) _snack('عکس پروفایل حذف شد.');
      return;
    }

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: action == 1 ? ImageSource.gallery : ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 90,
    );
    if (picked == null || !mounted) return;

    final croppedPath = await _crop(picked.path);
    if (croppedPath == null || !mounted) return;

    final confirmed = await _confirmPreview(croppedPath);
    if (confirmed != true || !mounted) return;

    await ref.read(avatarProvider.notifier).save(croppedPath);
    if (mounted) _snack('تصویر پروفایل به‌روزرسانی شد.');
  }

  /// برش مربعی؛ در صورت خطا همان تصویر اصلی برمی‌گردد.
  Future<String?> _crop(String sourcePath) async {
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: sourcePath,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 90,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'برش تصویر',
            toolbarColor: AppColors.navy,
            statusBarColor: AppColors.navyDark,
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: AppColors.emerald,
            lockAspectRatio: true,
          ),
          IOSUiSettings(
            title: 'برش تصویر',
            aspectRatioLockEnabled: true,
            aspectRatioPickerButtonHidden: true,
          ),
        ],
      );
      return cropped?.path;
    } catch (_) {
      if (mounted) _snack('برش تصویر انجام نشد؛ تصویر اصلی ذخیره می‌شود.');
      return sourcePath;
    }
  }

  Future<bool?> _confirmPreview(String path) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('پیش‌نمایش تصویر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipOval(
                child: Image.file(
                  File(path),
                  width: 150,
                  height: 150,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'تصویر به‌صورت دایره‌ای نمایش داده می‌شود.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('لغو'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('تأیید'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final business = _businessController.text.trim();
    if (name.isEmpty || phone.isEmpty || business.isEmpty) {
      _snack('همه فیلدها را پر کنید.');
      return;
    }
    await ref
        .read(profileProvider.notifier)
        .saveProfile(name: name, phone: phone, business: business);
    if (mounted) _snack('تغییرات ذخیره شد.');
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).valueOrNull;
    if (profile != null) _fillFromProfile(profile);
    final hasPhoto = ref.watch(avatarProvider).valueOrNull != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('ویرایش پروفایل')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const AppAvatar(radius: 52),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: AppColors.navy,
                        shape: BoxShape.circle,
                      ),
                      padding: const EdgeInsets.all(6),
                      child: const Icon(
                        Icons.edit_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _changePhoto,
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('تغییر عکس'),
                  ),
                ),
                if (hasPhoto) ...[
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    onPressed: () async {
                      await ref.read(avatarProvider.notifier).remove();
                      if (mounted) _snack('عکس پروفایل حذف شد.');
                    },
                    tooltip: 'حذف عکس',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.warning,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'نام و نام خانوادگی',
                hintText: 'مثلاً علی محمدی',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'شماره موبایل',
                hintText: '۰۹۱۲۳۴۵۶۷۸۹',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _businessController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'نام کسب‌وکار',
                hintText: 'مثلاً فروشگاه نمونه',
              ),
            ),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: _save,
              child: const Text('ذخیره تغییرات'),
            ),
          ],
        ),
      ),
    );
  }
}
