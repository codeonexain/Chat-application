import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/conversation.dart';
import '../../services/chat_api.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../chat/chat_screen.dart';

class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  List<Map<String, dynamic>> _lists = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _lists = await context.read<ChatApi>().listChatLists();
    } catch (_) {
      _lists = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _create() async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final nameCtrl = TextEditingController();
    final chat = context.read<ChatController>();
    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New list'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 220,
                  child: ListView(
                    children: chat.conversations
                        .map(
                          (c) => CheckboxListTile(
                            dense: true,
                            title: Text(c.title),
                            value: selected.contains(c.id),
                            onChanged: (v) => setLocal(() {
                              if (v == true) {
                                selected.add(c.id);
                              } else {
                                selected.remove(c.id);
                              }
                            }),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      await api.createChatList(nameCtrl.text.trim(), selected.toList());
      await _load();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _openList(Map<String, dynamic> list) async {
    final id = list['id'] as String;
    final api = context.read<ChatApi>();
    final chat = context.read<ChatController>();
    final auth = context.read<AuthController>();
    List<String> ids;
    try {
      ids = await api.listChatListMembers(id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    final convs = chat.conversations.where((c) => ids.contains(c.id)).toList();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ListDetailScreen(
          title: list['name'] as String? ?? 'List',
          conversations: convs,
          listId: id,
          onDeleted: _load,
        ),
      ),
    );
    if (auth.user != null) await chat.loadFor(auth.user!);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Text('Lists', style: Theme.of(context).textTheme.titleLarge),
                    const Spacer(),
                    IconButton(
                      onPressed: _create,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _lists.isEmpty
                        ? const Center(
                            child: Text(
                              'No lists yet',
                              style: TextStyle(color: AppColors.mute),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _lists.length,
                            itemBuilder: (_, i) {
                              final l = _lists[i];
                              return ListTile(
                                leading: const Icon(Icons.filter_list_rounded),
                                title: Text(l['name'] as String? ?? 'List'),
                                subtitle: Text(
                                  '${l['count'] ?? 0} chats',
                                  style: const TextStyle(color: AppColors.mute),
                                ),
                                onTap: () => _openList(l),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    await context
                                        .read<ChatApi>()
                                        .deleteChatList(l['id'] as String);
                                    await _load();
                                  },
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListDetailScreen extends StatelessWidget {
  const _ListDetailScreen({
    required this.title,
    required this.conversations,
    required this.listId,
    required this.onDeleted,
  });

  final String title;
  final List<Conversation> conversations;
  final String listId;
  final Future<void> Function() onDeleted;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: conversations.isEmpty
                    ? const Center(child: Text('No chats in this list'))
                    : ListView.builder(
                        itemCount: conversations.length,
                        itemBuilder: (_, i) {
                          final c = conversations[i];
                          return ListTile(
                            title: Text(c.title),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(conversation: c),
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
