import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/conversation.dart';
import '../../services/chat_api.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';

class ChatInfoScreen extends StatefulWidget {
  const ChatInfoScreen({super.key, required this.conversation});

  final Conversation conversation;

  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> {
  List<String> _members = [];
  final _email = TextEditingController();
  bool _loading = true;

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
      _members =
          await context.read<ChatApi>().listMembers(widget.conversation.id);
    } catch (_) {
      _members = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    final chat = context.read<ChatController>();
    final matches = await chat.api.discoverEmails([_email.text.trim()]);
    if (matches.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No user with that email')),
      );
      return;
    }
    await chat.api.addMember(
      widget.conversation.id,
      matches.first['user_id'] as String,
    );
    _email.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthController>().user?.id;
    final chat = context.read<ChatController>();
    final isGroup = widget.conversation.type == 'group';

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        widget.conversation.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
              ListTile(
                title: const Text('Disappearing messages'),
                subtitle: const Text('Auto-delete after a timer'),
                trailing: PopupMenuButton<int>(
                  onSelected: (s) => chat.setDisappearing(s),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 0, child: Text('Off')),
                    PopupMenuItem(value: 86400, child: Text('24 hours')),
                    PopupMenuItem(value: 604800, child: Text('7 days')),
                    PopupMenuItem(value: 7776000, child: Text('90 days')),
                  ],
                  child: const Icon(Icons.timer_outlined),
                ),
              ),
              if (!isGroup && widget.conversation.peerUserId.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.block_outlined),
                  title: const Text('Block contact'),
                  onTap: () async {
                    await chat.api.blockUser(widget.conversation.peerUserId);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Blocked')),
                      );
                    }
                  },
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  isGroup ? 'Members' : 'Participants',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (_loading)
                const Expanded(child: Center(child: CircularProgressIndicator()))
              else
                Expanded(
                  child: ListView.builder(
                    itemCount: _members.length,
                    itemBuilder: (context, i) {
                      final id = _members[i];
                      return ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(id == me ? 'You' : id),
                        trailing: isGroup && id != me
                            ? IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () async {
                                  await chat.api.removeMember(
                                    widget.conversation.id,
                                    id,
                                  );
                                  await _load();
                                },
                              )
                            : null,
                      );
                    },
                  ),
                ),
              if (isGroup)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _email,
                          decoration: const InputDecoration(
                            hintText: 'Add by email',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(onPressed: _add, child: const Text('Add')),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
