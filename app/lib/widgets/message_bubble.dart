import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/chat_message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
  });

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(
            color: mine ? AppColors.bubbleMine : AppColors.bubbleTheirs,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 6),
              bottomRight: Radius.circular(mine ? 6 : 18),
            ),
            border: Border.all(
              color: mine
                  ? AppColors.signal.withValues(alpha: 0.18)
                  : AppColors.line,
            ),
          ),
          child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(
                message.body.isEmpty ? 'Message deleted' : message.body,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: AppColors.ink,
                      height: 1.35,
                      fontStyle: message.body.isEmpty
                          ? FontStyle.italic
                          : FontStyle.normal,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                DateFormat('HH:mm').format(message.sentAt.toLocal()),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: AppColors.mute,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
