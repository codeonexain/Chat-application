import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../auth/auth_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic>? _privacy;
  List<dynamic> _devices = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthController>().service;
    try {
      final privacy = await auth.getPrivacy();
      final devices = await auth.listDevices();
      if (!mounted) return;
      setState(() {
        _privacy = privacy;
        _devices = devices;
      });
    } catch (_) {}
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You can sign back in anytime.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AuthController>().signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (_) => false,
    );
  }

  Future<void> _toggleReceipts(bool value) async {
    final auth = context.read<AuthController>().service;
    final next = {...?_privacy, 'read_receipts_enabled': value};
    final updated = await auth.updatePrivacy(next);
    setState(() => _privacy = updated);
  }

  Future<void> _toggleQuietHours(bool value) async {
    final auth = context.read<AuthController>().service;
    final next = {...?_privacy, 'quiet_hours_enabled': value};
    final updated = await auth.updatePrivacy(next);
    setState(() => _privacy = updated);
  }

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
              const SizedBox(height: 16),
              _Panel(
                children: [
                  ListTile(
                    leading: const Icon(Icons.cloud_outlined),
                    title: const Text('API'),
                    subtitle: Text(AppConfig.apiBase),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: const Text('Signed in as'),
                    subtitle: Text(user?.email ?? '—'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Privacy', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _Panel(
                children: [
                  SwitchListTile(
                    title: const Text('Read receipts'),
                    value: _privacy?['read_receipts_enabled'] as bool? ?? true,
                    onChanged: _privacy == null ? null : _toggleReceipts,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('Quiet hours'),
                    subtitle: const Text('Silence push notifications overnight (22:00–08:00 UTC default)'),
                    value: _privacy?['quiet_hours_enabled'] as bool? ?? false,
                    onChanged: _privacy == null ? null : _toggleQuietHours,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Devices', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _Panel(
                children: _devices.isEmpty
                    ? const [ListTile(title: Text('Loading devices…'))]
                    : _devices.map((d) {
                        final m = d as Map<String, dynamic>;
                        return ListTile(
                          leading: const Icon(Icons.devices_outlined),
                          title: Text(m['device_name'] as String? ?? 'Device'),
                          subtitle: Text(
                            '${m['platform'] ?? ''} · ${m['status'] ?? ''}',
                          ),
                        );
                      }).toList(),
              ),
              const SizedBox(height: 20),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: AppColors.surface,
                  foregroundColor: AppColors.danger,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: AppColors.line),
                  ),
                ),
                onPressed: _signOut,
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});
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
