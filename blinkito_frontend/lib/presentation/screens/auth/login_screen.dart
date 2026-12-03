import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../providers/auth_provider.dart';
import '../../widgets/common_widgets.dart';

/// Phone + OTP login. The router redirects away automatically once logged in
/// (to `redirectTo`, Home, or /admin for admins).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.redirectTo, this.adminMode = false});

  final String? redirectTo;
  final bool adminMode;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      auth.clearError();
      if (auth.consumeSessionExpired()) {
        showSnack(context, 'Your session expired. Please log in again.');
      }
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _otp.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    FocusScope.of(context).unfocus();
    await context.read<AuthProvider>().sendOtp(_phone.text);
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await auth.verifyOtp(_otp.text, name: _name.text);
    if (ok) {
      final name = auth.user?.name;
      messenger.showSnackBar(SnackBar(content: Text('Welcome${name != null ? ', $name' : ''}!')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.isWide(context);
    final form = _buildForm(context);

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            Expanded(child: _BrandPanel(adminMode: widget.adminMode)),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: form),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: AppColors.splashGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
              ),
              padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 8, 20, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconButton(
                    color: Colors.white,
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home),
                  ),
                  const SizedBox(height: 12),
                  const BlinkitoLogo(size: 28, onDark: true),
                  const SizedBox(height: 10),
                  Text(
                    widget.adminMode ? 'Admin Panel' : 'Your 10-minute grocery store',
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.adminMode ? 'Manage products, stock and orders' : AppConstants.tagline,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            Padding(padding: const EdgeInsets.all(20), child: form),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final notAdmin = widget.adminMode && auth.isLoggedIn && !auth.isAdmin;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (notAdmin) ...[
          const Icon(Icons.lock_outline_rounded, size: 48, color: AppColors.primary),
          const SizedBox(height: 12),
          Text(
            '${Fmt.maskPhone(auth.user!.phone)} is a customer account.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          const Text(
            'Log out and sign in with an admin number to open the admin panel.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          ElevatedButton(onPressed: auth.logout, child: const Text('Log out & switch account')),
          TextButton(onPressed: () => context.go(Routes.home), child: const Text('Back to shopping')),
        ] else if (!auth.otpSent)
          ..._phoneStep(auth)
        else
          ..._otpStep(auth),
        if (auth.error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.errorBg, borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: Text(auth.error!, style: const TextStyle(color: AppColors.error)),
          ),
        ],
      ],
    );
  }

  List<Widget> _phoneStep(AuthProvider auth) => [
        Text(
          widget.adminMode ? 'Admin login' : 'Log in or sign up',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          widget.adminMode ? 'Use your admin mobile number' : 'Enter your mobile number to get an OTP',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _phone,
          autofocus: true,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: 1),
          decoration: const InputDecoration(
            hintText: '10-digit mobile number',
            counterText: '',
            prefixIcon: Padding(
              padding: EdgeInsets.only(left: 14, right: 8),
              child: Text('+91', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
          ),
          onSubmitted: (_) => _sendOtp(),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: auth.isLoading ? null : _sendOtp,
          child: auth.isLoading ? const _ButtonSpinner() : const Text('Continue'),
        ),
        const SizedBox(height: 14),
        Text(
          widget.adminMode
              ? 'Demo admin: 9999999999 · OTP 123456'
              : 'By continuing you agree to our Terms of Service & Privacy Policy',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        if (!widget.adminMode) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: () => context.go(Routes.home), child: const Text('Skip for now')),
        ],
      ];

  List<Widget> _otpStep(AuthProvider auth) => [
        const Text('OTP verification', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Row(
          children: [
            Flexible(
              child: Text(
                'Sent to ${Fmt.maskPhone(auth.pendingPhone ?? '')}',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            TextButton(onPressed: auth.changePhone, child: const Text('Change')),
          ],
        ),
        if (auth.devOtp != null)
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: const Icon(Icons.key_rounded, size: 16, color: AppColors.action),
              label: Text('Demo OTP: ${auth.devOtp}  ·  tap to fill'),
              onPressed: () => setState(() => _otp.text = auth.devOtp!),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _otp,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 12),
          decoration: const InputDecoration(hintText: '••••••', counterText: ''),
          onSubmitted: (_) => _verify(),
        ),
        if (!widget.adminMode) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'Your name (optional)',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
        ],
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: auth.isLoading ? null : _verify,
          child: auth.isLoading ? const _ButtonSpinner() : const Text('Verify & continue'),
        ),
        TextButton(
          onPressed: auth.isLoading ? null : () => auth.sendOtp(auth.pendingPhone ?? ''),
          child: const Text('Resend OTP'),
        ),
      ];
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
      );
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.adminMode});
  final bool adminMode;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.splashGradient),
      padding: const EdgeInsets.all(48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BlinkitoLogo(size: 36, onDark: true),
          const SizedBox(height: 24),
          Text(
            adminMode ? 'Run your dark store\nfrom one dashboard' : 'Groceries delivered\nin 10 minutes',
            style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800, height: 1.2),
          ),
          const SizedBox(height: 16),
          Text(
            adminMode
                ? 'Products, stock, categories and live orders.'
                : 'Fresh fruits, dairy, snacks and daily essentials at your door.',
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
          const SizedBox(height: 32),
          for (final f in adminMode
              ? const ['Live order feed', 'Low-stock alerts', 'One-click status updates']
              : const ['10 minute delivery', 'Best prices & offers', 'Pay online or cash on delivery'])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Text(f, style: const TextStyle(color: Colors.white, fontSize: 15)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
