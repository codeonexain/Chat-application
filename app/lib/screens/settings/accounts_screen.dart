import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/avatar_chip.dart';
import '../auth/auth_screen.dart';

/// Dual local accounts: keep up to two signed-in sessions on device.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  List<Map<String, dynamic>> _slots = [];
  int _active = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final auth = context.read<AuthController>();
    _slots = await auth.listAccountSlots();
    _active = await auth.activeAccountSlot();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _switchTo(int index) async {
    final auth = context.read<AuthController>();
    final ok = await auth.switchAccountSlot(index);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error ?? 'Switch failed')),
      );
      return;
    }
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Switched account')),
    );
  }

  Future<void> _addAccount() async {
    final auth = context.read<AuthController>();
    final ok = await auth.parkCurrentAndSignInAnother();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error ?? 'Could not park account')),
      );
      return;
    }
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = context.watch<AuthController>().user;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        Text(
                          'Accounts',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Keep up to two accounts on this device.',
                      style: TextStyle(
                        color: AppColors.ink.withValues(alpha: 0.65),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (current != null)
                      ListTile(
                        leading: AvatarChip(
                          label: current.initials,
                          hue: 18,
                          size: 44,
                        ),
                        title: Text(current.name),
                        subtitle: Text(current.email),
                        trailing: const Chip(label: Text('Active')),
                      ),
                    const Divider(),
                    ...List.generate(_slots.length, (i) {
                      final s = _slots[i];
                      final user =
                          s['user'] as Map<String, dynamic>? ?? {};
                      final name = user['name'] as String? ?? 'Account ${i + 1}';
                      final email = user['email'] as String? ?? '';
                      final isActive = i == _active;
                      return ListTile(
                        leading: AvatarChip(
                          label: name.isNotEmpty ? name[0].toUpperCase() : '?',
                          hue: 40.0 + i * 40,
                          size: 40,
                        ),
                        title: Text(name),
                        subtitle: Text(email),
                        trailing: isActive
                            ? const Icon(Icons.check_circle, color: AppColors.signal)
                            : TextButton(
                                onPressed: () => _switchTo(i),
                                child: const Text('Switch'),
                              ),
                      );
                    }),
                    const SizedBox(height: 16),
                    if (_slots.length < 2)
                      FilledButton.tonal(
                        onPressed: _addAccount,
                        child: const Text('Add another account'),
                      )
                    else
                      const Text(
                        'Both slots filled. Sign out one to add another.',
                        style: TextStyle(color: AppColors.mute),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
