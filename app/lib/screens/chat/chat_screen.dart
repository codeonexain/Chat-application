import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/chat_message.dart';
import '../../models/conversation.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/avatar_chip.dart';
import '../../widgets/message_bubble.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversation});

  final Conversation conversation;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  bool _showEmoji = false;

  @override
  void dispose() {
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _composer.text;
    if (text.trim().isEmpty) return;
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    _composer.clear();
    setState(() => _showEmoji = false);
    await chat.send(auth.user!.id, text);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _onMessageLongPress(ChatMessage message) async {
    final chat = context.read<ChatController>();
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 8),
              if (message.mine &&
                  !message.deletedForEveryone &&
                  message.body.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Edit'),
                  onTap: () => Navigator.pop(context, 'edit'),
                ),
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: const Text('Delete for me'),
                onTap: () => Navigator.pop(context, 'me'),
              ),
              if (message.canDeleteForEveryone)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: Colors.red.shade700),
                  title: Text(
                    'Delete for everyone',
                    style: TextStyle(color: Colors.red.shade700),
                  ),
                  onTap: () => Navigator.pop(context, 'everyone'),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'me':
        await chat.deleteForMe(message.id);
      case 'everyone':
        await chat.deleteForEveryone(message.id);
      case 'edit':
        await _editMessage(message);
    }
    if (chat.error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(chat.error!)),
      );
    }
  }

  Future<void> _editMessage(ChatMessage message) async {
    final controller = TextEditingController(text: message.body);
    final next = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Edit message'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 4,
            decoration: const InputDecoration(hintText: 'Message'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (next == null || next.isEmpty || !mounted) return;
    final auth = context.read<AuthController>();
    await context.read<ChatController>().editMessage(
          auth.user!.id,
          message.id,
          next,
        );
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatController>();
    final initials = widget.conversation.title
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    return Scaffold(
      body: AtmosphereBackground(
        child: Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    AvatarChip(
                      label: initials.isEmpty ? '?' : initials,
                      hue: widget.conversation.accentHue,
                      size: 42,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.conversation.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: () {
                        final user = context.read<AuthController>().user;
                        if (user != null) {
                          context.read<ChatController>().refreshActive(user.id);
                        }
                      },
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.signal,
                onRefresh: () async {
                  final user = context.read<AuthController>().user;
                  if (user != null) {
                    await context.read<ChatController>().refreshActive(user.id);
                  }
                },
                child: ListView.builder(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: chat.activeMessages.length,
                  itemBuilder: (context, index) {
                    final message = chat.activeMessages[index];
                    return MessageBubble(
                      message: message,
                      mine: message.mine,
                      onLongPress: () => _onMessageLongPress(message),
                    );
                  },
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.92),
                border: const Border(
                  top: BorderSide(color: AppColors.line),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () =>
                                setState(() => _showEmoji = !_showEmoji),
                            icon: Icon(
                              _showEmoji
                                  ? Icons.keyboard_alt_outlined
                                  : Icons.emoji_emotions_outlined,
                              color: AppColors.mute,
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _composer,
                              minLines: 1,
                              maxLines: 4,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(),
                              decoration: const InputDecoration(
                                hintText: 'Write a message',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: chat.busy ? null : _send,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(52, 52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Icon(Icons.arrow_upward_rounded),
                          ),
                        ],
                      ),
                    ),
                    Offstage(
                      offstage: !_showEmoji,
                      child: SizedBox(
                        height: 280,
                        child: EmojiPicker(
                          textEditingController: _composer,
                          config: Config(
                            height: 280,
                            checkPlatformCompatibility: true,
                            emojiViewConfig: EmojiViewConfig(
                              backgroundColor: AppColors.paper,
                              columns: 8,
                              emojiSizeMax: 28,
                            ),
                            categoryViewConfig: const CategoryViewConfig(
                              indicatorColor: AppColors.signal,
                              iconColorSelected: AppColors.signal,
                            ),
                            bottomActionBarConfig:
                                const BottomActionBarConfig(enabled: false),
                          ),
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
    );
  }
}
