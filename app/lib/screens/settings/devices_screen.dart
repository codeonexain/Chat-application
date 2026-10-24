import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../auth/auth_screen.dart';
import 'settings_screen.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<dynamic> _devices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _devices = await context.read<AuthController>().service.listDevices();
    } catch (_) {
      _devices = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _showLinkCode() async {
    try {
      final res = await context.read<ChatApi>().createDeviceLinkCode();
      final code = res['code'] as String? ?? '';
      final payload = res['qr_payload'] as String? ?? code;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Link a device'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImageView(
                data: payload,
                size: 200,
                backgroundColor: Colors.white,
              ),
              const SizedBox(height: 12),
              Text(
                code,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      letterSpacing: 2,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              const Text(
                'On the other device: Sign in → Scan link QR (or enter the code). Expires in 2 minutes.',
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _revoke(String id) async {
    final auth = context.read<AuthController>();
    final mine = auth.deviceId == id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(mine ? 'Sign out this device?' : 'Revoke device?'),
        content: Text(
          mine
              ? 'You will need to sign in again on this device.'
              : 'That device will lose access immediately.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Revoke')),
        ],
      ),
    );
    if (ok != true) return;
    await auth.service.revokeDevice(id);
    if (mine && mounted) {
      await auth.signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthScreen()),
        (_) => false,
      );
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final mine = context.watch<AuthController>().deviceId;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Expanded(
                      child: Text(
                        'Linked devices',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _showLinkCode,
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: const Text('Link'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          children: [
                            SettingsPanel(
                              children: _devices.isEmpty
                                  ? const [
                                      ListTile(title: Text('No active devices')),
                                    ]
                                  : _devices.map((d) {
                                      final m = d as Map<String, dynamic>;
                                      final id = m['id'] as String? ?? '';
                                      final isMine = id == mine;
                                      return ListTile(
                                        leading: Icon(
                                          Icons.devices_outlined,
                                          color: isMine
                                              ? AppColors.signal
                                              : AppColors.inkSoft,
                                        ),
                                        title: Text(
                                          m['device_name'] as String? ?? 'Device',
                                        ),
                                        subtitle: Text(
                                          '${m['platform'] ?? ''} · ${m['status'] ?? ''}${isMine ? ' · this device' : ''}',
                                        ),
                                        trailing: IconButton(
                                          icon: const Icon(Icons.logout),
                                          onPressed: () => _revoke(id),
                                        ),
                                      );
                                    }).toList(),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
