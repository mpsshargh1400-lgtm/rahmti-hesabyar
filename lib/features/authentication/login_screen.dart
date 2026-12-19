import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/widgets/app_logo.dart';
import '../../data/providers.dart';
import '../../shared/services/auth_service.dart';

/// صفحه ورود واقعی (مرحله ۵): رمز عددی با هش نمک‌دار در پایگاه داده.
/// مدیر اصلی با رمز پیش‌فرض «۱۲۳۴» ساخته می‌شود و برنامه پس از اولین
/// ورود، تغییر رمز را پیشنهاد می‌دهد.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pinController = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final user = await ref.read(authServiceProvider).login(_pinController.text);
      if (user == null) {
        _snack('رمز ورود درست نیست.');
        return;
      }
      SessionService.signIn(user);
      ref.read(sessionProvider.notifier).state = user;

      // پیشنهاد تغییر رمز پیش‌فرض — فقط تا زمانی که نادیده گرفته یا تغییر شود
      final auth = ref.read(authServiceProvider);
      if (auth.defaultPinInUse(user)) {
        final prefs = await SharedPreferences.getInstance();
        final acknowledged = prefs.getBool('default_pin_ack') ?? false;
        if (!acknowledged && mounted) {
          await _suggestPinChange(user.id, _pinController.text);
        }
      }
      if (mounted) context.go('/home');
    } catch (_) {
      _snack('ورود انجام نشد؛ دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _suggestPinChange(String userId, String currentPin) async {
    final newController = TextEditingController();
    final repeatController = TextEditingController();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغییر رمز پیش‌فرض'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'رمز پیش‌فرض ۱۲۳۴ فعال است. برای امنیت بیشتر آن را عوض کنید (۴ تا ۶ رقم).',
              style: TextStyle(fontSize: 12.5, height: 1.7),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: newController,
              keyboardType: TextInputType.number,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'رمز جدید'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: repeatController,
              keyboardType: TextInputType.number,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'تکرار رمز جدید'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('default_pin_ack', true);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('بعداً'),
          ),
          FilledButton(
            onPressed: () async {
              if (newController.text != repeatController.text) {
                _snack('تکرار رمز یکسان نیست.');
                return;
              }
              try {
                await ref.read(authServiceProvider).changePin(
                      userId: userId,
                      oldPin: currentPin,
                      newPin: newController.text.trim(),
                    );
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('default_pin_ack', true);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                _snack('رمز تغییر کرد.');
              } catch (error) {
                _snack('$error');
              }
            },
            child: const Text('تغییر رمز'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppLogo(size: 84),
                    const SizedBox(height: 22),
                    const Text(
                      'خوش آمدید!',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'برای ورود، رمز عددی خود را وارد کنید',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.7,
                      ),
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _pinController,
                      keyboardType: TextInputType.number,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'رمز ورود',
                        counterText: '',
                        prefixIcon: const Icon(
                          Icons.lock_outline_rounded,
                          color: AppColors.textSecondary,
                        ),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      validator: (value) {
                        final digits =
                            enDigits(value ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                        if (digits.isEmpty) return 'رمز ورود را وارد کنید.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(_busy ? '...' : 'ورود'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'رمزها به‌صورت هش نمک‌دار ذخیره می‌شوند و هیچ رمزی در کد قرار ندارد.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        height: 1.7,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
