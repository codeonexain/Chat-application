import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';

class BroadcastsScreen extends StatefulWidget {
  const BroadcastsScreen({super.key});

  @override
  State<BroadcastsScreen> createState() => _BroadcastsScreenState();
}

class _BroadcastsScreenState extends State<BroadcastsScreen> {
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
      _lists = await context.read<ChatApi>().listBroadcasts();
    } catch (_) {
      _lists = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _create() async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final chat = context.read<ChatController>();
    final nameCtrl = TextEditingController();
    final selected = <String>{};
    final peers = chat.conversations
        .where((c) => !c.isGroup && c.peerUserId.isNotEmpty)
        .toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New broadcast list'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                SizedBox(
                  height: 220,
                  child: ListView(
                    children: peers
                        .map(
                          (c) => CheckboxListTile(
                            dense: true,
                            title: Text(c.title),
                            value: selected.contains(c.peerUserId),
                            onChanged: (v) => setLocal(() {
                              if (v == true) {
                                selected.add(c.peerUserId);
                              } else {
                                selected.remove(c.peerUserId);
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
    if (ok != true || nameCtrl.text.trim().isEmpty || selected.isEmpty) return;
    try {
      await api.createBroadcast(nameCtrl.text.trim(), selected.toList());
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _send(String id) async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final body = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Broadcast message'),
        content: TextField(
          controller: body,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Message'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok != true || body.text.trim().isEmpty) return;
    try {
      final n = await api.sendBroadcast(id, body.text.trim());
      messenger.showSnackBar(SnackBar(content: Text('Sent to $n chats')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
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
                    Text(
                      'Broadcast lists',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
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
                              'No broadcast lists',
                              style: TextStyle(color: AppColors.mute),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _lists.length,
                            itemBuilder: (_, i) {
                              final l = _lists[i];
                              return ListTile(
                                leading: const Icon(Icons.campaign_outlined),
                                title: Text(l['name'] as String? ?? ''),
                                subtitle: Text('${l['count'] ?? 0} recipients'),
                                onTap: () => _send(l['id'] as String),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    await context
                                        .read<ChatApi>()
                                        .deleteBroadcast(l['id'] as String);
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
