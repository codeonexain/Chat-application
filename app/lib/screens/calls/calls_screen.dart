import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/empty_state.dart';
import '../chat/chat_screen.dart';

class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ChatController>().loadCalls();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final chat = context.watch<ChatController>();
    final me = auth.user?.id;

    return SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Text('Calls', style: Theme.of(context).textTheme.headlineMedium),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => chat.loadCalls(),
              child: chat.callLog.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        EmptyState(
                          title: 'No calls yet',
                          body: 'Voice and video calls you place or receive show up here.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                      itemCount: chat.callLog.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 2),
                      itemBuilder: (context, i) {
                        final c = chat.callLog[i];
                        final outgoing = c.callerId == me;
                        final peerId = outgoing ? c.calleeId : c.callerId;
                        final title = _titleFor(chat, peerId, c.conversationId);
                        final time = c.createdAt == null
                            ? ''
                            : DateFormat('MMM d · HH:mm').format(c.createdAt!);
                        final icon = c.kind == 'video'
                            ? Icons.videocam_outlined
                            : Icons.call_outlined;
                        final color = c.status == 'missed' || c.status == 'rejected'
                            ? AppColors.danger
                            : AppColors.inkSoft;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.paperDeep,
                            child: Icon(icon, color: color),
                          ),
                          title: Text(title),
                          subtitle: Text(
                            '${outgoing ? 'Outgoing' : 'Incoming'} · ${c.status} · $time',
                            style: TextStyle(color: color),
                          ),
                          onTap: () async {
                            final user = auth.user;
                            if (user == null) return;
                            await chat.openConversation(c.conversationId, user.id);
                            if (!context.mounted) return;
                            final conv = chat.conversations
                                .where((x) => x.id == c.conversationId);
                            if (conv.isEmpty) return;
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ChatScreen(conversation: conv.first),
                              ),
                            );
                          },
                          onLongPress: () async {
                            if (c.status != 'missed' && c.status != 'rejected') {
                              return;
                            }
                            final api = context.read<ChatApi>();
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              await api.leaveMissedCallNote(
                                callId: c.id,
                                kind: c.kind == 'video' ? 'video' : 'voice',
                                body: 'Missed you — leave a note',
                              );
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Missed-call note left'),
                                ),
                              );
                            } catch (e) {
                              messenger.showSnackBar(
                                SnackBar(content: Text('$e')),
                              );
                            }
                          },
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  String _titleFor(ChatController chat, String peerId, String conversationId) {
    final match = [
      ...chat.conversations,
      ...chat.archivedConversations,
    ].where((c) => c.id == conversationId);
    if (match.isNotEmpty) return match.first.title;
    if (peerId.isNotEmpty) return peerId.substring(0, 8);
    return 'Call';
  }
}
