import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';

import '../core/theme/app_colors.dart';
import '../models/chat_message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    this.onLongPress,
    this.onTap,
    this.bubbleMineColor,
    this.bubbleTheirsColor,
  });

  final ChatMessage message;
  final bool mine;
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;
  final Color? bubbleMineColor;
  final Color? bubbleTheirsColor;

  bool get _isImage {
    final ct = message.mediaContentType ?? '';
    return ct.startsWith('image/');
  }

  bool get _hasMedia =>
      message.localMediaPath != null &&
      (message.messageType == 'media' || message.messageType == 'voice');

  static String systemLabel(String body) {
    try {
      final map = jsonDecode(body) as Map<String, dynamic>;
      final kind = map['kind'] as String? ?? '';
      final userId = map['user_id'] as String? ?? '';
      switch (kind) {
        case 'group_created':
          return 'Group created';
        case 'member_joined':
        case 'join_approved':
          return '$userId joined';
        case 'member_left':
          return '$userId left';
        case 'member_removed':
          return '$userId was removed';
        case 'member_role':
          return '$userId is now ${map['role']}';
        case 'owner_transferred':
          return 'Ownership transferred';
        case 'group_renamed':
          return 'Group renamed to ${map['title']}';
        case 'group_description':
          return 'Description updated';
        case 'join_approval_changed':
          return map['join_approval_required'] == true
              ? 'Join approval enabled'
              : 'Join approval disabled';
        case 'invite_revoked':
          return 'Invite link revoked';
        default:
          return kind.isEmpty ? body : kind.replaceAll('_', ' ');
      }
    } catch (_) {
      return body;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (message.isSystem) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
        child: Center(
          child: Text(
            systemLabel(message.body),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.mute,
                  fontStyle: FontStyle.italic,
                ),
          ),
        ),
      );
    }
    final deleted = message.deletedForEveryone;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: GestureDetector(
          onLongPress: onLongPress,
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(
              color: mine
                  ? (bubbleMineColor ?? AppColors.bubbleMine)
                  : (bubbleTheirsColor ?? AppColors.bubbleTheirs),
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
                if (message.viewOnce && !deleted)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.visibility_outlined,
                          size: 16,
                          color: AppColors.signal,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          mine ? 'View once · sent' : 'View once · tap to open',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.signal,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                if (!deleted && message.messageType == 'album')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.photo_library_outlined, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          'Album · tap to browse',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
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
                if (!deleted && _hasMedia) ...[
                  if (_isImage)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(message.localMediaPath!),
                        fit: BoxFit.cover,
                        width: double.infinity,
                        errorBuilder: (_, __, ___) => const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    )
                  else if (message.messageType == 'voice')
                    _VoicePlayButton(path: message.localMediaPath!)
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.insert_drive_file_outlined,
                          size: 18,
                          color: AppColors.signal,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Attachment',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  if (message.body.isNotEmpty) const SizedBox(height: 8),
                ],
                if (!deleted && message.linkPreview != null) ...[
                  _LinkPreviewCard(preview: message.linkPreview!),
                  const SizedBox(height: 8),
                ],
                if (!deleted && message.messageType == 'sticker')
                  message.body.startsWith('http')
                      ? Image.network(
                          message.body,
                          width: 120,
                          height: 120,
                          errorBuilder: (_, __, ___) => Text(
                            message.body,
                            style: const TextStyle(fontSize: 56, height: 1.1),
                          ),
                        )
                      : Text(
                          message.body,
                          style: const TextStyle(fontSize: 56, height: 1.1),
                        )
                else if (!deleted && message.messageType == 'gif')
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      message.body.contains('\n')
                          ? message.body.split('\n').last
                          : message.body,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (_, __, ___) => Text(
                        message.body,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  )
                else if (deleted || message.body.isNotEmpty)
                  deleted
                      ? Text(
                          'This message was deleted',
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    color: AppColors.ink,
                                    height: 1.35,
                                    fontStyle: FontStyle.italic,
                                  ),
                        )
                      : _MentionBody(
                          text: message.body,
                          mentionedIds: message.mentionedUserIds,
                        )
                else if (!_hasMedia)
                  Text(
                    message.mediaId != null
                        ? 'Media unavailable'
                        : message.body,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: AppColors.ink,
                          height: 1.35,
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

class _VoicePlayButton extends StatefulWidget {
  const _VoicePlayButton({required this.path});
  final String path;

  @override
  State<_VoicePlayButton> createState() => _VoicePlayButtonState();
}

class _VoicePlayButtonState extends State<_VoicePlayButton> {
  final _player = AudioPlayer();
  bool _playing = false;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.stop();
      setState(() => _playing = false);
      return;
    }
    await _player.setFilePath(widget.path);
    setState(() => _playing = true);
    await _player.play();
    if (mounted) setState(() => _playing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: _toggle,
          icon: Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
          color: AppColors.signal,
        ),
        Text(
          _playing ? 'Playing…' : 'Voice note',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _LinkPreviewCard extends StatelessWidget {
  const _LinkPreviewCard({required this.preview});
  final LinkPreview preview;

  @override
  Widget build(BuildContext context) {
    if (preview.status != 'ok') return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.paper.withValues(alpha: 0.7),
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (preview.title.isNotEmpty)
            Text(
              preview.title,
              style: Theme.of(context).textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          if (preview.description.isNotEmpty)
            Text(
              preview.description,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          Text(
            preview.canonicalUrl,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.signal,
                ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _MentionBody extends StatelessWidget {
  const _MentionBody({required this.text, required this.mentionedIds});

  final String text;
  final List<String> mentionedIds;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: AppColors.ink,
          height: 1.35,
        );
    if (mentionedIds.isEmpty || !text.contains('@')) {
      return Text(text, style: base);
    }
    final spans = <TextSpan>[];
    final re = RegExp(r'(@\S+)');
    var start = 0;
    for (final m in re.allMatches(text)) {
      if (m.start > start) {
        spans.add(TextSpan(text: text.substring(start, m.start)));
      }
      spans.add(
        TextSpan(
          text: m.group(0),
          style: base?.copyWith(
            color: AppColors.signal,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      start = m.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }
    return RichText(text: TextSpan(style: base, children: spans));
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
