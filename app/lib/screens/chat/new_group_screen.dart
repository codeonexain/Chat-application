import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/relay_text_field.dart';
import 'chat_screen.dart';

class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key});

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _title = TextEditingController();
  final _emails = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _emails.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    final emails = _emails.text
        .split(RegExp(r'[,;\s]+'))
        .map((e) => e.trim())
        .where((e) => e.contains('@'))
        .toList();
    if (_title.text.trim().isEmpty || emails.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Title and at least one email required')),
      );
      return;
    }
    setState(() => _busy = true);
    final conv = await chat.createGroup(_title.text.trim(), emails);
    if (!mounted) return;
    setState(() => _busy = false);
    if (conv == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(chat.error ?? 'Could not create group')),
      );
      return;
    }
    await chat.openConversation(conv.id, auth.user!.id);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => ChatScreen(conversation: conv)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    Text('New group',
                        style: Theme.of(context).textTheme.headlineSmall),
                  ],
                ),
                const SizedBox(height: 16),
                RelayTextField(
                  controller: _title,
                  label: 'Group name',
                  hint: 'Weekend crew',
                  prefixIcon: Icons.group_outlined,
                ),
                const SizedBox(height: 16),
                RelayTextField(
                  controller: _emails,
                  label: 'Member emails',
                  hint: 'a@x.com, b@y.com',
                  prefixIcon: Icons.mail_outline,
                ),
                const SizedBox(height: 8),
                Text(
                  'Comma-separated emails of existing Relay users.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.mute),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _create,
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Create group'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
