import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/chat_message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    this.onLongPress,
  });

  final ChatMessage message;
  final bool mine;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final deleted = message.deletedForEveryone;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: GestureDetector(
          onLongPress: onLongPress,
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
                if (message.forwarded)
                  Text(
                    'Forwarded',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: AppColors.mute,
                          fontStyle: FontStyle.italic,
                        ),
                  ),
                if (message.replyPreview != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: AppColors.signal, width: 3),
                      ),
                      color: AppColors.paper.withValues(alpha: 0.6),
                    ),
                    child: Text(
                      message.replyPreview!.deleted
                          ? 'Deleted message'
                          : message.replyPreview!.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
                Text(
                  deleted ? 'This message was deleted' : message.body,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.ink,
                        height: 1.35,
                        fontStyle:
                            deleted ? FontStyle.italic : FontStyle.normal,
                      ),
                ),
                if (message.reactions.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    children: _groupReactions(message.reactions)
                        .entries
                        .map(
                          (e) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.paper,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.line),
                            ),
                            child: Text('${e.key} ${e.value}'),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.starred)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(Icons.star_rounded,
                            size: 12, color: AppColors.signal),
                      ),
                    if (message.editedAt != null && !deleted) ...[
                      Text(
                        'edited',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 10,
                              color: AppColors.mute,
                              fontStyle: FontStyle.italic,
                            ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      DateFormat('HH:mm').format(message.sentAt.toLocal()),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: AppColors.mute,
                          ),
                    ),
                    if (mine && !deleted) ...[
                      const SizedBox(width: 4),
                      _DeliveryTicks(state: message.deliveryState),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Map<String, int> _groupReactions(List<MessageReaction> list) {
    final map = <String, int>{};
    for (final r in list) {
      map[r.emoji] = (map[r.emoji] ?? 0) + 1;
    }
    return map;
  }
}

class _DeliveryTicks extends StatelessWidget {
  const _DeliveryTicks({required this.state});

  final String state;

  @override
  Widget build(BuildContext context) {
    final read = state == 'read';
    final delivered = state == 'delivered' || read;
    final color = read ? AppColors.signal : AppColors.mute;
    return Icon(
      delivered ? Icons.done_all_rounded : Icons.done_rounded,
      size: 14,
      color: color,
    );
  }
}
