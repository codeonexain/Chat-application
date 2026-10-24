import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/relay_text_field.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _token = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _requested = false;

  @override
  void dispose() {
    _email.dispose();
    _token.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    final auth = context.read<AuthController>();
    final ok = await auth.forgotPassword(_email.text);
    if (!mounted) return;
    setState(() => _requested = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'If that email exists, a reset token was issued (check server logs in dev).'
              : (auth.error ?? 'Request failed'),
        ),
      ),
    );
  }

  Future<void> _reset() async {
    if (_password.text != _confirm.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Passwords do not match')),
      );
      return;
    }
    final auth = context.read<AuthController>();
    final ok = await auth.resetPassword(
      token: _token.text,
      newPassword: _password.text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Password reset. Sign in with the new password.' : (auth.error ?? 'Failed')),
      ),
    );
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<AuthController>().busy;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Text(
                    'Reset password',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Email identity only — no phone OTP in this release.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.mute,
                    ),
              ),
              const SizedBox(height: 24),
              RelayTextField(
                controller: _email,
                label: 'Email',
                keyboardType: TextInputType.emailAddress,
                prefixIcon: Icons.mail_outline,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: busy ? null : _request,
                child: const Text('Send reset link'),
              ),
              if (_requested) ...[
                const SizedBox(height: 28),
                Text(
                  'Paste the reset token from the server log (dev mailer), then choose a new password.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.mute,
                      ),
                ),
                const SizedBox(height: 12),
                RelayTextField(
                  controller: _token,
                  label: 'Reset token',
                  prefixIcon: Icons.vpn_key_outlined,
                ),
                const SizedBox(height: 12),
                RelayTextField(
                  controller: _password,
                  label: 'New password',
                  obscure: true,
                  prefixIcon: Icons.lock_outline,
                ),
                const SizedBox(height: 12),
                RelayTextField(
                  controller: _confirm,
                  label: 'Confirm password',
                  obscure: true,
                  prefixIcon: Icons.lock_outline,
                ),
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: busy ? null : _reset,
                  child: const Text('Set new password'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
