import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/relay_text_field.dart';
import '../home/main_shell.dart';
import 'forgot_password_screen.dart';
import 'link_device_scan_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _loginEmail = TextEditingController();
  final _loginPassword = TextEditingController();
  final _loginCode = TextEditingController();
  final _signName = TextEditingController();
  final _signEmail = TextEditingController();
  final _signPassword = TextEditingController();
  final _signConfirm = TextEditingController();
  final _signCode = TextEditingController();

  bool _loginObscure = true;
  bool _signObscure = true;
  bool _confirmObscure = true;
  bool _useEmailOtp = true;
  bool _otpSent = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      context.read<AuthController>().clearError();
      setState(() => _otpSent = false);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _loginEmail.dispose();
    _loginPassword.dispose();
    _loginCode.dispose();
    _signName.dispose();
    _signEmail.dispose();
    _signPassword.dispose();
    _signConfirm.dispose();
    _signCode.dispose();
    super.dispose();
  }

  Future<void> _goHome(AuthController auth) async {
    final chat = context.read<ChatController>();
    await chat.loadFor(auth.user!);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
  }

  Future<void> _sendOtp() async {
    final auth = context.read<AuthController>();
    final isSignUp = _tabs.index == 1;
    final email = isSignUp ? _signEmail.text : _loginEmail.text;
    final ok = await auth.requestEmailOtp(
      email: email,
      purpose: isSignUp ? 'signup' : 'signin',
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error ?? 'Could not send code.')),
      );
      return;
    }
    setState(() => _otpSent = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Code sent. Check email (or API logs in dev).')),
    );
  }

  Future<void> _submit() async {
    final auth = context.read<AuthController>();
    final isSignUp = _tabs.index == 1;

    bool ok;
    if (_useEmailOtp) {
      if (isSignUp) {
        if (_signPassword.text != _signConfirm.text) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Passwords do not match.')),
          );
          return;
        }
        if (!_otpSent) {
          await _sendOtp();
          return;
        }
        ok = await auth.signUpWithOtp(
          name: _signName.text,
          email: _signEmail.text,
          password: _signPassword.text,
          code: _signCode.text,
        );
      } else {
        if (!_otpSent) {
          await _sendOtp();
          return;
        }
        ok = await auth.signInWithOtp(
          email: _loginEmail.text,
          code: _loginCode.text,
        );
      }
    } else if (isSignUp) {
      if (_signPassword.text != _signConfirm.text) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Passwords do not match.')),
        );
        return;
      }
      ok = await auth.signUp(
        _signName.text,
        _signEmail.text,
        _signPassword.text,
      );
    } else {
      ok = await auth.signIn(_loginEmail.text, _loginPassword.text);
    }

    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error ?? 'Could not continue.')),
      );
      return;
    }
    await _goHome(auth);
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
    final busy = context.watch<AuthController>().busy;
    final isSignUp = _tabs.index == 1;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const BrandMark(size: 58),
                    const SizedBox(height: 28),
                    Text(
                      isSignUp ? 'Create your space' : 'Welcome back',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSignUp
                          ? 'Email OTP + password. No phone.'
                          : _useEmailOtp
                              ? 'Sign in with an email code.'
                              : 'Sign in with password.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: AppColors.mute,
                          ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use email OTP'),
                      value: _useEmailOtp,
                      onChanged: (v) => setState(() {
                        _useEmailOtp = v;
                        _otpSent = false;
                      }),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: TabBar(
                        controller: _tabs,
                        indicatorSize: TabBarIndicatorSize.tab,
                        dividerColor: Colors.transparent,
                        indicator: BoxDecoration(
                          color: AppColors.ink,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        labelColor: Colors.white,
                        unselectedLabelColor: AppColors.mute,
                        labelStyle: Theme.of(context).textTheme.labelLarge,
                        tabs: const [
                          Tab(text: 'Sign in'),
                          Tab(text: 'Create'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: isSignUp ? _buildSignUp() : _buildSignIn(),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: busy ? null : _submit,
                      child: busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              _useEmailOtp && !_otpSent
                                  ? 'Send email code'
                                  : isSignUp
                                      ? 'Create account'
                                      : 'Continue',
                            ),
                    ),
                    if (_useEmailOtp && _otpSent) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: busy ? null : _sendOtp,
                        child: const Text('Resend code'),
                      ),
                    ],
                    if (!isSignUp) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const LinkDeviceScanScreen(),
                                  ),
                                );
                              },
                        child: const Text('Scan link QR'),
                      ),
                      TextButton(
                        onPressed: busy ? null : _linkDevice,
                        child: const Text('Enter link code'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _linkDevice() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link with code'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Code from your other device',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Link'),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    final ok = await auth.linkWithCode(code);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error ?? 'Link failed')),
      );
      return;
    }
    await chat.loadFor(auth.user!);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
  }

  Widget _buildSignIn() {
    return Column(
      children: [
        RelayTextField(
          controller: _loginEmail,
          label: 'Email',
          hint: 'you@studio.com',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          prefixIcon: Icons.mail_outline,
        ),
        if (!_useEmailOtp) ...[
          const SizedBox(height: 16),
          RelayTextField(
            controller: _loginPassword,
            label: 'Password',
            hint: 'At least 8 characters',
            obscure: _loginObscure,
            textInputAction: TextInputAction.done,
            prefixIcon: Icons.lock_outline,
            onToggleObscure: () => setState(() => _loginObscure = !_loginObscure),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                );
              },
              child: const Text('Forgot password?'),
            ),
          ),
        ] else if (_otpSent) ...[
          const SizedBox(height: 16),
          RelayTextField(
            controller: _loginCode,
            label: 'Email code',
            hint: '6-digit code',
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            prefixIcon: Icons.pin_outlined,
          ),
        ],
      ],
    );
  }

  Widget _buildSignUp() {
    return Column(
      children: [
        RelayTextField(
          controller: _signName,
          label: 'Name',
          hint: 'Your name',
          textInputAction: TextInputAction.next,
          prefixIcon: Icons.person_outline,
        ),
        const SizedBox(height: 16),
        RelayTextField(
          controller: _signEmail,
          label: 'Email',
          hint: 'you@studio.com',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          prefixIcon: Icons.mail_outline,
        ),
        const SizedBox(height: 16),
        RelayTextField(
          controller: _signPassword,
          label: 'Password',
          hint: 'At least 8 characters',
          obscure: _signObscure,
          textInputAction: TextInputAction.next,
          prefixIcon: Icons.lock_outline,
          onToggleObscure: () => setState(() => _signObscure = !_signObscure),
        ),
        const SizedBox(height: 16),
        RelayTextField(
          controller: _signConfirm,
          label: 'Confirm password',
          hint: 'Repeat password',
          obscure: _confirmObscure,
          textInputAction: TextInputAction.done,
          prefixIcon: Icons.lock_outline,
          onToggleObscure: () =>
              setState(() => _confirmObscure = !_confirmObscure),
        ),
        if (_useEmailOtp && _otpSent) ...[
          const SizedBox(height: 16),
          RelayTextField(
            controller: _signCode,
            label: 'Email code',
            hint: '6-digit code',
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            prefixIcon: Icons.pin_outlined,
          ),
        ],
      ],
    );
  }
}
