import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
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

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final chat = context.watch<ChatController>();
    final me = auth.user!;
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.conversation.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            widget.conversation.subtitle.isEmpty
                                ? 'Direct message'
                                : widget.conversation.subtitle,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                itemCount: chat.activeMessages.length,
                itemBuilder: (context, index) {
                  final message = chat.activeMessages[index];
                  return MessageBubble(
                    message: message,
                    mine: message.senderId == me.id,
                  );
                },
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
                              onTap: () {
                                if (_showEmoji) {
                                  setState(() => _showEmoji = false);
                                }
                              },
                              decoration: const InputDecoration(
                                hintText: 'Write a message',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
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
