import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/conversation_tile.dart';
import '../../widgets/empty_state.dart';
import '../chat/chat_screen.dart';

class ArchivedScreen extends StatelessWidget {
  const ArchivedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final chat = context.watch<ChatController>();
    final user = auth.user;
    final list = chat.archivedConversations;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Archived'),
        backgroundColor: AppColors.paper,
      ),
      body: user == null
          ? const Center(child: Text('Signed out'))
          : RefreshIndicator(
              onRefresh: () => chat.loadFor(user),
              child: list.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        EmptyState(
                          title: 'No archived chats',
                          body: 'Swipe a chat left and archive to move it here.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 2),
                      itemBuilder: (context, index) {
                        final conversation = list[index];
                        return Dismissible(
                          key: ValueKey('arch-${conversation.id}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            color: AppColors.signal,
                            child: const Text(
                              'Unarchive',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          confirmDismiss: (_) async {
                            await chat.patchConversation(
                              conversation.id,
                              archived: false,
                            );
                            return false;
                          },
                          child: ConversationTile(
                            conversation: conversation,
                            myUserId: user.id,
                            typing: chat.isTyping(conversation.id),
                            onTap: () async {
                              await chat.openConversation(
                                conversation.id,
                                user.id,
                              );
                              if (!context.mounted) return;
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    conversation: conversation,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
