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
  final _signName = TextEditingController();
  final _signEmail = TextEditingController();
  final _signPassword = TextEditingController();
  final _signConfirm = TextEditingController();

  bool _loginObscure = true;
  bool _signObscure = true;
  bool _confirmObscure = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      context.read<AuthController>().clearError();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _loginEmail.dispose();
    _loginPassword.dispose();
    _signName.dispose();
    _signEmail.dispose();
    _signPassword.dispose();
    _signConfirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    final isSignUp = _tabs.index == 1;

    bool ok;
    if (isSignUp) {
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

    await chat.loadFor(auth.user!);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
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
                          ? 'Email and password. No phone maze.'
                          : 'Sign in to pick up your threads.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: AppColors.mute,
                          ),
                    ),
                    const SizedBox(height: 28),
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
                          : Text(isSignUp ? 'Create account' : 'Continue'),
                    ),
                    if (!isSignUp) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: busy ? null : _linkDevice,
                        child: const Text('Link with code'),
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
      ],
    );
  }
}
