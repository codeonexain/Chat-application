import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/conversation.dart';
import 'avatar_chip.dart';

class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
    this.typing = false,
    this.myUserId,
  });

  final Conversation conversation;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool typing;
  final String? myUserId;

  @override
  Widget build(BuildContext context) {
    final time = conversation.updatedAt;
    final timeLabel = time == null
        ? ''
        : DateFormat(DateUtils.isSameDay(time, DateTime.now()) ? 'HH:mm' : 'MMM d')
            .format(time);

    final initials = conversation.title
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    final preview = conversation.previewLabel(
      myUserId: myUserId,
      typing: typing,
    );
    final unread = conversation.unreadCount > 0;
    final badgeColor =
        conversation.muted ? AppColors.mute : AppColors.signal;
    final mine = myUserId != null && conversation.lastSenderId == myUserId;

    return Material(
      color: selected
          ? AppColors.signal.withValues(alpha: 0.12)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              Stack(
                children: [
                  AvatarChip(
                    label: initials.isEmpty ? '?' : initials,
                    hue: conversation.accentHue,
                  ),
                  if (selected)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: const BoxDecoration(
                          color: AppColors.signal,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check, size: 12, color: Colors.white),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (conversation.pinned) ...[
                          Icon(Icons.push_pin, size: 14, color: AppColors.mute),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            conversation.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          timeLabel,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: unread ? badgeColor : AppColors.mute,
                                fontWeight:
                                    unread ? FontWeight.w600 : FontWeight.w400,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (mine && !typing) ...[
                          Icon(
                            conversation.lastDeliveryState == 'read'
                                ? Icons.done_all
                                : Icons.done,
                            size: 16,
                            color: conversation.lastDeliveryState == 'read'
                                ? AppColors.signal
                                : AppColors.mute,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: typing
                                      ? AppColors.signal
                                      : unread
                                          ? AppColors.inkSoft
                                          : AppColors.mute,
                                  fontWeight: unread || typing
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  fontStyle:
                                      typing ? FontStyle.italic : FontStyle.normal,
                                ),
                          ),
                        ),
                        if (conversation.muted) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.volume_off_outlined,
                              size: 16, color: AppColors.mute),
                        ],
                        if (unread) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${conversation.unreadCount}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
