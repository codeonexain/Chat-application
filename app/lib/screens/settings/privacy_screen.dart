import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import 'settings_screen.dart';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  Map<String, dynamic>? _privacy;

  static const _vis = ['everyone', 'contacts', 'nobody'];
  static const _add = ['everyone', 'contacts'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await context.read<AuthController>().service.getPrivacy();
    if (mounted) setState(() => _privacy = p);
  }

  Future<void> _patch(Map<String, dynamic> patch) async {
    final updated =
        await context.read<AuthController>().service.updatePrivacy(patch);
    if (mounted) setState(() => _privacy = updated);
  }

  String _label(String v) {
    switch (v) {
      case 'everyone':
        return 'Everyone';
      case 'contacts':
        return 'My contacts';
      case 'nobody':
        return 'Nobody';
      default:
        return v;
    }
  }

  Future<void> _pickEnum({
    required String title,
    required String field,
    required List<String> options,
  }) async {
    final current = _privacy?[field] as String? ?? options.first;
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(title)),
            ...options.map(
              (o) => RadioListTile<String>(
                title: Text(_label(o)),
                value: o,
                groupValue: current,
                onChanged: (v) => Navigator.pop(ctx, v),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null) await _patch({field: picked});
  }

  @override
  Widget build(BuildContext context) {
    final p = _privacy;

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
                  Text('Privacy', style: Theme.of(context).textTheme.headlineSmall),
                ],
              ),
              const SizedBox(height: 12),
              if (p == null)
                const Center(child: CircularProgressIndicator())
              else
                SettingsPanel(
                  children: [
                    ListTile(
                      title: const Text('Last seen'),
                      subtitle: Text(_label(p['last_seen_visibility'] as String? ?? 'everyone')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _pickEnum(
                        title: 'Who can see my last seen',
                        field: 'last_seen_visibility',
                        options: _vis,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      title: const Text('Profile photo'),
                      subtitle: Text(_label(p['profile_photo_visibility'] as String? ?? 'everyone')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _pickEnum(
                        title: 'Who can see my profile photo',
                        field: 'profile_photo_visibility',
                        options: _vis,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      title: const Text('Groups'),
                      subtitle: Text(
                        'Who can add me: ${_label(p['add_permission'] as String? ?? 'everyone')}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _pickEnum(
                        title: 'Who can add me to groups',
                        field: 'add_permission',
                        options: _add,
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Read receipts'),
                      subtitle: const Text('If off, you won’t send or receive read ticks'),
                      value: p['read_receipts_enabled'] as bool? ?? true,
                      onChanged: (v) => _patch({'read_receipts_enabled': v}),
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
