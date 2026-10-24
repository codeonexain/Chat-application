import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/chat_api.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/relay_text_field.dart';
import 'settings_screen.dart';

class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  List<dynamic> _blocks = [];
  bool _loading = true;
  final _email = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _blocks = await context.read<AuthController>().service.listBlocks();
    } catch (_) {
      _blocks = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _unblock(String userId) async {
    await context.read<AuthController>().service.unblockUser(userId);
    await _load();
  }

  Future<void> _blockByEmail() async {
    final email = _email.text.trim();
    if (email.isEmpty) return;
    try {
      final matches =
          await context.read<ChatApi>().discoverEmails([email]);
      if (matches.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No Relay user with that email')),
        );
        return;
      }
      final id = matches.first['user_id'] as String;
      if (!mounted) return;
      await context.read<AuthController>().service.blockUser(id);
      _email.clear();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  Text(
                    'Blocked contacts',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SettingsPanel(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        RelayTextField(
                          controller: _email,
                          label: 'Block by email',
                          prefixIcon: Icons.email_outlined,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _blockByEmail,
                          child: const Text('Block'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else
                SettingsPanel(
                  children: _blocks.isEmpty
                      ? const [
                          ListTile(title: Text('No blocked contacts')),
                        ]
                      : _blocks.map((b) {
                          final m = b as Map<String, dynamic>;
                          final id = (m['blocked_id'] as String?) ??
                              (m['blocked_user_id'] as String?) ??
                              '';
                          return ListTile(
                            title: Text(id.isEmpty ? 'User' : id),
                            trailing: TextButton(
                              onPressed: () => _unblock(id),
                              child: const Text('Unblock'),
                            ),
                          );
                        }).toList(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
