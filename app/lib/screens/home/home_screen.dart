import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/conversation.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/avatar_chip.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/conversation_tile.dart';
import '../../widgets/empty_state.dart';
import '../chat/chat_screen.dart';
import '../chat/broadcasts_screen.dart';
import '../chat/join_group_screen.dart';
import '../chat/new_chat_screen.dart';
import '../chat/new_group_screen.dart';
import '../chat/starred_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import 'archived_screen.dart';
import 'lists_screen.dart';
import 'search_screen.dart';

enum _HomeFilter { all, unread, groups }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _HomeFilter _filter = _HomeFilter.all;
  final Set<String> _selected = {};
  bool get _selecting => _selected.isNotEmpty;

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

  List<Conversation> _filtered(ChatController chat) {
    return chat.conversations.where((c) {
      switch (_filter) {
        case _HomeFilter.all:
          return true;
        case _HomeFilter.unread:
          return c.unreadCount > 0;
        case _HomeFilter.groups:
          return c.isGroup;
      }
    }).toList();
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  void _clearSelection() => setState(() => _selected.clear());

  Future<void> _bulk(ChatController chat, Future<void> Function() action) async {
    await action();
    _clearSelection();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final chat = context.watch<ChatController>();
    final user = auth.user;

    if (user == null) {
      return const Center(child: Text('Signed out'));
    }

    final filtered = _filtered(chat);
    final archivedCount = chat.archivedConversations.length;

    return SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
            child: _selecting
                ? Row(
                    children: [
                      IconButton(
                        onPressed: _clearSelection,
                        icon: const Icon(Icons.close),
                      ),
                      Text(
                        '${_selected.length} selected',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Mark read',
                        onPressed: () => _bulk(
                          chat,
                          () => chat.bulkPatch(_selected, markRead: true),
                        ),
                        icon: const Icon(Icons.mark_chat_read_outlined),
                      ),
                      IconButton(
                        tooltip: 'Mute',
                        onPressed: () => _bulk(
                          chat,
                          () => chat.bulkPatch(_selected, mutedMinutes: 60 * 24 * 365),
                        ),
                        icon: const Icon(Icons.volume_off_outlined),
                      ),
                      IconButton(
                        tooltip: 'Archive',
                        onPressed: () => _bulk(
                          chat,
                          () => chat.bulkPatch(_selected, archived: true),
                        ),
                        icon: const Icon(Icons.archive_outlined),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) async {
                          switch (v) {
                            case 'pin':
                              await _bulk(
                                chat,
                                () => chat.bulkPatch(_selected, pinned: true),
                              );
                            case 'unpin':
                              await _bulk(
                                chat,
                                () => chat.bulkPatch(_selected, pinned: false),
                              );
                            case 'unread':
                              await _bulk(
                                chat,
                                () => chat.bulkPatch(_selected, markUnread: true),
                              );
                            case 'delete':
                              await _bulk(
                                chat,
                                () => chat.bulkPatch(_selected, clear: true, archived: true),
                              );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'pin', child: Text('Pin')),
                          PopupMenuItem(value: 'unpin', child: Text('Unpin')),
                          PopupMenuItem(value: 'unread', child: Text('Mark unread')),
                          PopupMenuItem(value: 'delete', child: Text('Clear & archive')),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      const BrandMark(size: 40, compact: true),
                      const SizedBox(width: 10),
                      Text('Chats', style: Theme.of(context).textTheme.headlineMedium),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Search',
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const SearchScreen()),
                          );
                        },
                        icon: const Icon(Icons.search_rounded),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Menu',
                        onSelected: (v) async {
                          switch (v) {
                            case 'new_group':
                              await Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const NewGroupScreen()),
                              );
                              if (context.mounted) await chat.loadFor(user);
                            case 'join':
                              await Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const JoinGroupScreen()),
                              );
                              if (context.mounted) await chat.loadFor(user);
                            case 'starred':
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const StarredScreen()),
                              );
                            case 'lists':
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const ListsScreen()),
                              );
                            case 'broadcasts':
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const BroadcastsScreen(),
                                ),
                              );
                            case 'archived':
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const ArchivedScreen()),
                              );
                            case 'settings':
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const SettingsScreen()),
                              );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'new_group', child: Text('New group')),
                          PopupMenuItem(value: 'join', child: Text('Join group')),
                          PopupMenuItem(value: 'lists', child: Text('Lists')),
                          PopupMenuItem(
                            value: 'broadcasts',
                            child: Text('Broadcast lists'),
                          ),
                          PopupMenuItem(value: 'starred', child: Text('Starred messages')),
                          PopupMenuItem(value: 'archived', child: Text('Archived')),
                          PopupMenuItem(value: 'settings', child: Text('Settings')),
                        ],
                      ),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const ProfileScreen()),
                          );
                        },
                        child: AvatarChip(
                          label: user.initials,
                          hue: 18,
                          size: 42,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
          ),
          if (chat.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(chat.error!, style: const TextStyle(color: AppColors.danger)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Wrap(
              spacing: 8,
              children: [
                _FilterChip(
                  label: 'All',
                  selected: _filter == _HomeFilter.all,
                  onTap: () => setState(() => _filter = _HomeFilter.all),
                ),
                _FilterChip(
                  label: 'Unread',
                  selected: _filter == _HomeFilter.unread,
                  onTap: () => setState(() => _filter = _HomeFilter.unread),
                ),
                _FilterChip(
                  label: 'Groups',
                  selected: _filter == _HomeFilter.groups,
                  onTap: () => setState(() => _filter = _HomeFilter.groups),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => chat.loadFor(user),
              child: filtered.isEmpty && archivedCount == 0
                  ? ListView(
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.45,
                          child: EmptyState(
                            title: _filter == _HomeFilter.all
                                ? 'No conversations yet'
                                : 'Nothing here',
                            body: _filter == _HomeFilter.all
                                ? 'Start a chat by email of another Relay user.'
                                : 'Try a different filter.',
                            actionLabel:
                                _filter == _HomeFilter.all ? 'New chat' : null,
                            onAction:
                                _filter == _HomeFilter.all ? _openNewChat : null,
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
                      itemCount: filtered.length + (archivedCount > 0 ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 2),
                      itemBuilder: (context, index) {
                        if (archivedCount > 0 && index == 0) {
                          return ListTile(
                            leading: const Icon(Icons.archive_outlined),
                            title: const Text('Archived'),
                            trailing: Text(
                              '$archivedCount',
                              style: const TextStyle(color: AppColors.mute),
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ArchivedScreen(),
                                ),
                              );
                            },
                          );
                        }
                        final i = archivedCount > 0 ? index - 1 : index;
                        final conversation = filtered[i];
                        final selected = _selected.contains(conversation.id);
                        return Dismissible(
                          key: ValueKey(conversation.id),
                          background: _swipeBg(
                            alignEnd: false,
                            color: AppColors.mist,
                            icon: conversation.muted
                                ? Icons.volume_up_outlined
                                : Icons.volume_off_outlined,
                            label: conversation.muted ? 'Unmute' : 'Mute',
                          ),
                          secondaryBackground: _swipeBg(
                            alignEnd: true,
                            color: AppColors.signalDeep,
                            icon: Icons.archive_outlined,
                            label: 'Archive',
                          ),
                          confirmDismiss: (dir) async {
                            if (dir == DismissDirection.startToEnd) {
                              if (conversation.muted) {
                                await chat.patchConversation(
                                  conversation.id,
                                  unmute: true,
                                );
                              } else {
                                await chat.patchConversation(
                                  conversation.id,
                                  mutedMinutes: 60 * 24 * 365,
                                );
                              }
                            } else {
                              await chat.patchConversation(
                                conversation.id,
                                archived: true,
                              );
                            }
                            return false;
                          },
                          child: ConversationTile(
                            conversation: conversation,
                            myUserId: user.id,
                            selected: selected,
                            typing: chat.isTyping(conversation.id),
                            onLongPress: () => _toggleSelect(conversation.id),
                            onTap: () async {
                              if (_selecting) {
                                _toggleSelect(conversation.id);
                                return;
                              }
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
          ),
        ],
      ),
    );
  }

  Widget _swipeBg({
    required bool alignEnd,
    required Color color,
    required IconData icon,
    required String label,
  }) {
    return Container(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      color: color,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!alignEnd) ...[
            Icon(icon, color: Colors.white),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ] else ...[
            Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Icon(icon, color: Colors.white),
          ],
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

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.signal.withValues(alpha: 0.2),
      checkmarkColor: AppColors.signalDeep,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? AppColors.signal : AppColors.line),
    );
  }
}

/// FAB stack lives on the shell's chats tab via [HomeFab].
class HomeFab extends StatelessWidget {
  const HomeFab({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: 'chat',
      onPressed: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NewChatScreen()),
        );
        if (!context.mounted) return;
        final user = context.read<AuthController>().user;
        if (user != null) {
          await context.read<ChatController>().loadFor(user);
        }
      },
      backgroundColor: AppColors.ink,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.edit_outlined),
      label: const Text('New chat'),
    );
  }
}
