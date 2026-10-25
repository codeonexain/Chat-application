import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/avatar_chip.dart';
import '../auth/auth_screen.dart';
import '../chat/starred_screen.dart';
import 'about_screen.dart';
import 'account_screen.dart';
import 'accounts_screen.dart';
import 'blocked_screen.dart';
import 'data_screen.dart';
import 'devices_screen.dart';
import 'notifications_screen.dart';
import 'privacy_screen.dart';
import '../chat/scheduled_screen.dart';

/// WhatsApp-shaped settings hub (email identity; no phone).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Text(
                    'Settings',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _Panel(
                children: [
                  ListTile(
                    leading: AvatarChip(
                      label: user?.initials ?? '?',
                      hue: 18,
                      size: 48,
                    ),
                    title: Text(user?.name ?? 'Account'),
                    subtitle: Text(user?.email ?? ''),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _push(context, const AccountScreen()),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Panel(
                children: [
                  _nav(context, Icons.lock_outline, 'Privacy', const PrivacyScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.notifications_outlined, 'Notifications',
                      const NotificationsScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.devices_outlined, 'Linked devices',
                      const DevicesScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.switch_account_outlined, 'Accounts',
                      const AccountsScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.schedule_outlined, 'Scheduled',
                      const ScheduledScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.block, 'Blocked contacts',
                      const BlockedScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.star_outline, 'Starred messages',
                      const StarredScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.storage_outlined, 'Storage and data',
                      const DataScreen()),
                  const Divider(height: 1),
                  _nav(context, Icons.info_outline, 'About', const AboutScreen()),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton.tonal(
                style: _dangerStyle(),
                onPressed: () => _signOut(context, all: false),
                child: const Text('Sign out'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => _signOut(context, all: true),
                child: const Text(
                  'Sign out all devices',
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nav(BuildContext context, IconData icon, String title, Widget page) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _push(context, page),
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  ButtonStyle _dangerStyle() => FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.danger,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.line),
        ),
      );

  Future<void> _signOut(BuildContext context, {required bool all}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(all ? 'Sign out everywhere?' : 'Sign out?'),
        content: Text(
          all
              ? 'This ends sessions on all linked devices.'
              : 'You can sign back in anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(all ? 'Sign out all' : 'Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final auth = context.read<AuthController>();
    if (all) {
      await auth.logoutAll();
    } else {
      await auth.signOut();
    }
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (_) => false,
    );
  }
}

class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(children: children),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SettingsPanel(children: children);
}
