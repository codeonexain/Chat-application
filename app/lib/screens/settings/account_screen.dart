import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/avatar_chip.dart';
import '../../widgets/relay_text_field.dart';
import 'settings_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late final TextEditingController _name;
  late final TextEditingController _bio;
  late final TextEditingController _avatar;
  final _currentPass = TextEditingController();
  final _newPass = TextEditingController();
  final _confirmPass = TextEditingController();

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthController>().user!;
    _name = TextEditingController(text: user.name);
    _bio = TextEditingController(text: user.bio);
    _avatar = TextEditingController(text: user.avatarUrl ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _avatar.dispose();
    _currentPass.dispose();
    _newPass.dispose();
    _confirmPass.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final auth = context.read<AuthController>();
    final ok = await auth.updateProfile(
      name: _name.text.trim(),
      bio: _bio.text.trim(),
      avatarUrl: _avatar.text.trim().isEmpty ? '' : _avatar.text.trim(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Profile saved' : (auth.error ?? 'Failed'))),
    );
  }

  Future<void> _changePassword() async {
    if (_newPass.text != _confirmPass.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New passwords do not match')),
      );
      return;
    }
    if (_newPass.text.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Use at least 8 characters')),
      );
      return;
    }
    final auth = context.read<AuthController>();
    final ok = await auth.changePassword(
      currentPassword: _currentPass.text,
      newPassword: _newPass.text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Password updated. Other sessions were signed out.'
              : (auth.error ?? 'Failed'),
        ),
      ),
    );
    if (ok) {
      _currentPass.clear();
      _newPass.clear();
      _confirmPass.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user!;
    final busy = context.watch<AuthController>().busy;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Text('Account', style: Theme.of(context).textTheme.headlineSmall),
                ],
              ),
              const SizedBox(height: 16),
              Center(child: AvatarChip(label: user.initials, hue: 18, size: 88)),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  user.email,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.mute,
                      ),
                ),
              ),
              const SizedBox(height: 24),
              SettingsPanel(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        RelayTextField(
                          controller: _name,
                          label: 'Display name',
                          prefixIcon: Icons.badge_outlined,
                        ),
                        const SizedBox(height: 12),
                        RelayTextField(
                          controller: _bio,
                          label: 'About',
                          maxLines: 3,
                          prefixIcon: Icons.notes_rounded,
                        ),
                        const SizedBox(height: 12),
                        RelayTextField(
                          controller: _avatar,
                          label: 'Avatar URL (optional)',
                          prefixIcon: Icons.image_outlined,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: busy ? null : _saveProfile,
                          child: const Text('Save profile'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Change password', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SettingsPanel(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        RelayTextField(
                          controller: _currentPass,
                          label: 'Current password',
                          obscure: true,
                          prefixIcon: Icons.lock_outline,
                        ),
                        const SizedBox(height: 12),
                        RelayTextField(
                          controller: _newPass,
                          label: 'New password',
                          obscure: true,
                          prefixIcon: Icons.lock_outline,
                        ),
                        const SizedBox(height: 12),
                        RelayTextField(
                          controller: _confirmPass,
                          label: 'Confirm new password',
                          obscure: true,
                          prefixIcon: Icons.lock_outline,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: busy ? null : _changePassword,
                          child: const Text('Update password'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
