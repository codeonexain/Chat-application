import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/conversation.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../chat/chat_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  List<MessageSearchHit> _hits = [];
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(String q) async {
    setState(() => _busy = true);
    final hits = await context.read<ChatController>().searchMessages(q);
    if (!mounted) return;
    setState(() {
      _hits = hits;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatController>();
    final user = context.watch<AuthController>().user;
    final q = _controller.text.trim().toLowerCase();
    final local = q.isEmpty
        ? <Conversation>[]
        : chat.conversations
            .where(
              (c) =>
                  c.title.toLowerCase().contains(q) ||
                  c.lastMessage.toLowerCase().contains(q),
            )
            .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.paper,
        title: TextField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Search chats and messages',
            border: InputBorder.none,
          ),
          onChanged: (v) {
            setState(() {});
            if (v.trim().length >= 2) {
              _run(v.trim());
            } else {
              setState(() => _hits = []);
            }
          },
          onSubmitted: (v) => _run(v.trim()),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          if (local.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Text(
                'Chats',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.mute,
                    ),
              ),
            ),
            ...local.map(
              (c) => ListTile(
                title: Text(c.title),
                subtitle: Text(c.lastMessage, maxLines: 1),
                onTap: () async {
                  if (user == null) return;
                  await chat.openConversation(c.id, user.id);
                  if (!context.mounted) return;
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(conversation: c),
                    ),
                  );
                },
              ),
            ),
          ],
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_hits.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
              child: Text(
                'Messages',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.mute,
                    ),
              ),
            ),
            ..._hits.map(
              (h) => ListTile(
                title: Text(h.conversationTitle),
                subtitle: Text(h.body, maxLines: 2),
                onTap: () async {
                  if (user == null) return;
                  await chat.openConversation(h.conversationId, user.id);
                  if (!context.mounted) return;
                  final conv = [
                    ...chat.conversations,
                    ...chat.archivedConversations,
                  ].where((c) => c.id == h.conversationId);
                  if (conv.isEmpty) return;
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(conversation: conv.first),
                    ),
                  );
                },
              ),
            ),
          ] else if (q.length >= 2 && !_busy)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'No message matches',
                  style: TextStyle(color: AppColors.mute),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
