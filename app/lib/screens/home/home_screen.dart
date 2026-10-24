import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/avatar_chip.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/conversation_tile.dart';
import '../../widgets/empty_state.dart';
import '../chat/chat_screen.dart';
import '../chat/new_chat_screen.dart';
import '../chat/join_group_screen.dart';
import '../chat/new_group_screen.dart';
import '../chat/starred_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import '../status/status_screen.dart';
import '../../widgets/incoming_call_banner.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthController>();
      if (auth.user != null) {
        context.read<ChatController>().loadFor(auth.user!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final chat = context.watch<ChatController>();
    final user = auth.user;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Signed out')));
    }

    final filtered = chat.conversations.where((c) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return c.title.toLowerCase().contains(q) ||
          c.lastMessage.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      body: AtmosphereBackground(
        child: Column(
          children: [
            const IncomingCallBanner(),
            Expanded(
              child: SafeArea(
                top: false,
                child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                child: Row(
                  children: [
                    const BrandMark(size: 40, compact: true),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Starred',
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const StarredScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.star_outline_rounded),
                    ),
                    IconButton(
                      tooltip: 'Status',
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const StatusScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.amp_stories_outlined),
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.tune_rounded),
                    ),
                    GestureDetector(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ProfileScreen(),
                          ),
                        );
                      },
                      child: AvatarChip(
                        label: user.initials,
                        hue: 18,
                        size: 42,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Text(
                  'Inbox',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'API ${AppConfig.apiBase}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.mute,
                      ),
                ),
              ),
              if (chat.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    chat.error!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search conversations',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: AppColors.surface.withValues(alpha: 0.9),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => chat.loadFor(user),
                  child: filtered.isEmpty
                      ? ListView(
                          children: [
                            SizedBox(
                              height: MediaQuery.sizeOf(context).height * 0.5,
                              child: EmptyState(
                                title: _query.isEmpty
                                    ? 'No conversations yet'
                                    : 'Nothing matches',
                                body: _query.isEmpty
                                    ? 'Start a chat by email of another Relay user.'
                                    : 'Try a different name or phrase.',
                                actionLabel: _query.isEmpty ? 'New chat' : null,
                                onAction: _query.isEmpty ? _openNewChat : null,
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 2),
                          itemBuilder: (context, index) {
                            final conversation = filtered[index];
                            return ConversationTile(
                              conversation: conversation,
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
                            );
                          },
                        ),
                ),
              ),
            ],
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'join',
            tooltip: 'Join group',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const JoinGroupScreen()),
              );
              if (!context.mounted) return;
              final u = context.read<AuthController>().user;
              if (u != null) await context.read<ChatController>().loadFor(u);
            },
            backgroundColor: AppColors.paper,
            child: const Icon(Icons.link),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.small(
            heroTag: 'group',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NewGroupScreen()),
              );
              if (!context.mounted) return;
              final u = context.read<AuthController>().user;
              if (u != null) await context.read<ChatController>().loadFor(u);
            },
            backgroundColor: AppColors.signal,
            child: const Icon(Icons.group_add_outlined),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'chat',
            onPressed: _openNewChat,
            backgroundColor: AppColors.ink,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('New chat'),
          ),
        ],
      ),
    );
  }

  Future<void> _openNewChat() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NewChatScreen()),
    );
    if (!mounted) return;
    final user = context.read<AuthController>().user;
    if (user != null) {
      await context.read<ChatController>().loadFor(user);
    }
  }
}
