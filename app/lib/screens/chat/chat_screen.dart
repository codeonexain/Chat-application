import 'dart:async';
import 'dart:io';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

import '../../core/theme/app_colors.dart';
import '../../models/chat_message.dart';
import '../../models/conversation.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/avatar_chip.dart';
import '../../widgets/incoming_call_banner.dart';
import '../../widgets/message_bubble.dart';
import '../../widgets/sticker_gif_picker.dart';
import '../calls/active_call_screen.dart';
import 'album_viewer_screen.dart';
import 'chat_info_screen.dart';
import 'scheduled_screen.dart';
import 'sticker_maker_screen.dart';
import 'view_once_viewer_screen.dart';
import 'voice_room_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversation});

  final Conversation conversation;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  final _search = TextEditingController();
  bool _showEmoji = false;
  bool _searching = false;
  Timer? _typingTimer;
  Timer? _onlineTimer;
  List<Map<String, dynamic>> _highlights = [];
  String? _onlineLabel;
  Color? _bubbleMine;
  Color? _bubbleTheirs;
  bool _blockExport = false;
  bool _disableAi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPolish());
    if (widget.conversation.isGroup) {
      _onlineTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _refreshOnline(),
      );
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _onlineTimer?.cancel();
    context.read<ChatController>().sendTyping(false);
    _composer.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadPolish() async {
    final api = context.read<ChatController>().api;
    final id = widget.conversation.id;
    try {
      final hl = await api.listHighlights(id);
      final theme = await api.getTheme(id);
      final priv = await api.getConversationPrivacy(id);
      Color? mine;
      Color? theirs;
      final bm = theme['bubble_mine'] as String? ?? '';
      final bt = theme['bubble_theirs'] as String? ?? '';
      if (bm.startsWith('#') && bm.length >= 7) {
        mine = Color(int.parse('FF${bm.substring(1)}', radix: 16));
      }
      if (bt.startsWith('#') && bt.length >= 7) {
        theirs = Color(int.parse('FF${bt.substring(1)}', radix: 16));
      }
      if (!mounted) return;
      setState(() {
        _highlights = hl;
        _bubbleMine = mine;
        _bubbleTheirs = theirs;
        _blockExport = priv['block_export'] == true || priv['restricted'] == true;
        _disableAi = priv['disable_ai'] == true || priv['restricted'] == true;
      });
    } catch (_) {}
    await _refreshOnline();
  }

  Future<void> _refreshOnline() async {
    if (!widget.conversation.isGroup || !mounted) return;
    try {
      final o = await context.read<ChatController>().api.groupOnline(
            widget.conversation.id,
          );
      if (!mounted) return;
      setState(() {
        _onlineLabel =
            '${o['online_count'] ?? 0} online · ${o['member_count'] ?? 0} members';
      });
    } catch (_) {}
  }

  void _onComposerChanged(String _) {
    final chat = context.read<ChatController>();
    chat.sendTyping(true);
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      chat.sendTyping(false);
    });
  }

  Future<void> _send() async {
    final text = _composer.text;
    if (text.trim().isEmpty) return;
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    List<String>? mentions;
    if (widget.conversation.isGroup) {
      try {
        final members = await chat.api.listMembers(widget.conversation.id);
        mentions = members
            .where((m) => text.contains('@${m.userId}'))
            .map((m) => m.userId)
            .toList();
        if (mentions.isEmpty) mentions = null;
      } catch (_) {}
    }
    _composer.clear();
    setState(() => _showEmoji = false);
    chat.sendTyping(false);
    await chat.send(auth.user!.id, text, mentionedUserIds: mentions);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _pickMention() async {
    if (!widget.conversation.isGroup) return;
    final chat = context.read<ChatController>();
    final members = await chat.api.listMembers(widget.conversation.id);
    if (!mounted) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => ListView(
        children: members
            .map(
              (m) => ListTile(
                title: Text(m.userId),
                subtitle: Text(m.role),
                onTap: () => Navigator.pop(ctx, m.userId),
              ),
            )
            .toList(),
      ),
    );
    if (picked == null) return;
    final cur = _composer.text;
    final insert = '@$picked ';
    _composer.text = cur.isEmpty ? insert : '$cur$insert';
    _composer.selection = TextSelection.collapsed(offset: _composer.text.length);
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
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.reply_rounded),
                title: const Text('Reply'),
                onTap: () => Navigator.pop(context, 'reply'),
              ),
              ListTile(
                leading: const Icon(Icons.add_reaction_outlined),
                title: const Text('React'),
                onTap: () => Navigator.pop(context, 'react'),
              ),
              ListTile(
                leading: Icon(message.starred
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded),
                title: Text(message.starred ? 'Unstar' : 'Star'),
                onTap: () => Navigator.pop(context, 'star'),
              ),
              ListTile(
                leading: const Icon(Icons.shortcut_rounded),
                title: const Text('Forward'),
                onTap: () => Navigator.pop(context, 'forward'),
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy'),
                onTap: () => Navigator.pop(context, 'copy'),
              ),
              if (message.body.isNotEmpty &&
                  !message.deletedForEveryone &&
                  !_disableAi)
                ListTile(
                  leading: const Icon(Icons.translate_rounded),
                  title: const Text('Translate'),
                  onTap: () => Navigator.pop(context, 'translate'),
                ),
              ListTile(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: const Text('Highlight'),
                onTap: () => Navigator.pop(context, 'highlight'),
              ),
              if (message.messageType == 'poll')
                ListTile(
                  leading: const Icon(Icons.group_add_outlined),
                  title: const Text('Poll → create group'),
                  onTap: () => Navigator.pop(context, 'poll_group'),
                ),
              if (message.mine)
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('Message info'),
                  onTap: () => Navigator.pop(context, 'info'),
                ),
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
                  leading:
                      Icon(Icons.delete_outline, color: Colors.red.shade700),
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
      case 'reply':
        chat.setReplyTo(message);
      case 'react':
        await chat.react(message.id, '👍');
      case 'star':
        await chat.toggleStar(message.id, !message.starred);
      case 'forward':
        await _forward(message);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.body));
      case 'translate':
        if (_disableAi) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('AI disabled in restricted chat')),
          );
        } else {
          await _translateMessage(message);
        }
      case 'highlight':
        await _addHighlight(message);
      case 'poll_group':
        await _pollCreateGroup(message);
      case 'info':
        await _showMessageInfo(message);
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

  Future<void> _showMessageInfo(ChatMessage message) async {
    final api = context.read<ChatController>().api;
    try {
      final info = await api.messageInfo(message.id);
      final recipients =
          (info['recipients'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      final edits =
          (info['edits'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text('Message info', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              if (recipients.isEmpty)
                const Text('No delivery details')
              else
                ...recipients.map(
                  (r) => ListTile(
                    dense: true,
                    title: Text(r['name'] as String? ?? r['user_id'] as String? ?? ''),
                    subtitle: Text('${r['state']}'),
                  ),
                ),
              if (edits.isNotEmpty) ...[
                const Divider(),
                Text('Edit history', style: Theme.of(ctx).textTheme.titleMedium),
                ...edits.map(
                  (e) => ListTile(
                    dense: true,
                    title: Text(e['previous_body'] as String? ?? ''),
                    subtitle: Text('${e['edited_at']}'),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _translateMessage(ChatMessage message) async {
    final api = context.read<ChatController>().api;
    try {
      final res = await api.translateText(message.body);
      // On-device stub: apply a tiny local dictionary over the pass-through.
      final translated = _onDeviceTranslate(
        res['translated_text'] as String? ?? message.body,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Translation'),
          content: Text(translated),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  String _onDeviceTranslate(String text) {
    // Product-lite dictionary; replace with ML Kit / package later.
    const map = {
      'hola': 'hello',
      'gracias': 'thank you',
      'oui': 'yes',
      'non': 'no',
      'bonjour': 'hello',
    };
    var out = text;
    for (final e in map.entries) {
      out = out.replaceAllMapped(
        RegExp('\\b${e.key}\\b', caseSensitive: false),
        (_) => e.value,
      );
    }
    return out;
  }

  Future<void> _forward(ChatMessage message) async {
    final chat = context.read<ChatController>();
    final targets = chat.conversations
        .where((c) => c.id != chat.activeConversationId)
        .toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No other chats to forward to')),
      );
      return;
    }
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Forward to'),
        children: targets
            .map(
              (c) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, c.id),
                child: Text(c.title),
              ),
            )
            .toList(),
      ),
    );
    if (picked != null) await chat.forwardTo(message.id, picked);
  }

  Future<void> _attach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: const Text('Photo / video'),
              onTap: () => Navigator.pop(context, 'image'),
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: const Text('Document'),
              onTap: () => Navigator.pop(context, 'file'),
            ),
            ListTile(
              leading: const Icon(Icons.mic_rounded),
              title: const Text('Record voice note'),
              onTap: () => Navigator.pop(context, 'record'),
            ),
            ListTile(
              leading: const Icon(Icons.mic_none_rounded),
              title: const Text('Voice note (file)'),
              onTap: () => Navigator.pop(context, 'voice'),
            ),
            ListTile(
              leading: const Icon(Icons.emoji_emotions_outlined),
              title: const Text('Sticker / GIF'),
              onTap: () => Navigator.pop(context, 'sticker'),
            ),
            ListTile(
              leading: const Icon(Icons.brush_outlined),
              title: const Text('Sticker maker'),
              onTap: () => Navigator.pop(context, 'sticker_maker'),
            ),
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: const Text('Location'),
              onTap: () => Navigator.pop(context, 'location'),
            ),
            ListTile(
              leading: const Icon(Icons.contact_page_outlined),
              title: const Text('Contact card'),
              onTap: () => Navigator.pop(context, 'contact'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_outlined),
              title: const Text('View-once photo'),
              onTap: () => Navigator.pop(context, 'view_once'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Album (multi)'),
              onTap: () => Navigator.pop(context, 'album'),
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Scan document'),
              onTap: () => Navigator.pop(context, 'scan'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    final api = chat.api;
    if (choice == 'location') {
      try {
        await api.sendLocation(
          conversationId: widget.conversation.id,
          myUserId: auth.user!.id,
          lat: 24.8607,
          lng: 67.0011,
          label: 'Shared location',
        );
        await chat.refreshActive(auth.user!.id);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
        }
      }
      return;
    }
    if (choice == 'contact') {
      try {
        await api.sendContactCard(
          conversationId: widget.conversation.id,
          myUserId: auth.user!.id,
          name: auth.user!.name,
          email: auth.user!.email,
          userId: auth.user!.id,
        );
        await chat.refreshActive(auth.user!.id);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
        }
      }
      return;
    }
    if (choice == 'sticker') {
      final pick = await showStickerGifPicker(context);
      if (pick == null || !mounted) return;
      if (pick.kind == 'sticker') {
        await chat.sendSticker(
          userId: auth.user!.id,
          emoji: pick.emoji ?? '',
          stickerId: pick.stickerId ?? '',
          imageUrl: pick.imageUrl,
        );
      } else if (pick.url != null) {
        await chat.sendGif(
          userId: auth.user!.id,
          url: pick.url!,
          title: pick.title,
        );
      }
      return;
    }
    if (choice == 'sticker_maker') {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const StickerMakerScreen()),
      );
      return;
    }
    if (choice == 'record') {
      await _recordVoice(auth.user!.id);
      return;
    }
    if (choice == 'album') {
      final xs = await ImagePicker().pickMultiImage();
      if (xs.isEmpty || !mounted) return;
      final captionCtrl = TextEditingController(text: 'Album');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Album · ${xs.length} photos'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Preview: ${xs.length} selected (max 10 sent).',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: captionCtrl,
                decoration: const InputDecoration(labelText: 'Caption'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Send album'),
            ),
          ],
        ),
      );
      final caption = captionCtrl.text.trim();
      captionCtrl.dispose();
      if (ok != true || !mounted) return;
      final ids = <String>[];
      for (final x in xs.take(10)) {
        final mid = await api.uploadLocalFile(File(x.path), 'image/jpeg');
        ids.add(mid);
      }
      await api.sendAlbum(
        conversationId: widget.conversation.id,
        myUserId: auth.user!.id,
        mediaIds: ids,
        caption: caption.isEmpty ? 'Album' : caption,
      );
      await chat.refreshActive(auth.user!.id);
      return;
    }
    if (choice == 'image' || choice == 'view_once' || choice == 'scan') {
      final x = await ImagePicker().pickImage(
        source: choice == 'scan' ? ImageSource.camera : ImageSource.gallery,
      );
      if (x == null || !mounted) return;
      if (choice == 'scan') {
        final keep = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Scan preview'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(x.path),
                    height: 220,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Crop is lite: send as document or retake. '
                  'No edge detection in this build.',
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Retake'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Send scan'),
              ),
            ],
          ),
        );
        if (keep != true) return;
      }
      await chat.sendFile(
        userId: auth.user!.id,
        file: File(x.path),
        contentType: 'image/jpeg',
        viewOnce: choice == 'view_once',
        messageType: choice == 'scan' ? 'document' : null,
      );
    } else {
      final res = await FilePicker.platform.pickFiles(
        type: choice == 'voice' ? FileType.audio : FileType.any,
      );
      if (res == null || res.files.single.path == null) return;
      final path = res.files.single.path!;
      final name = res.files.single.name.toLowerCase();
      var ctype = 'application/octet-stream';
      if (name.endsWith('.pdf')) ctype = 'application/pdf';
      if (name.endsWith('.png')) ctype = 'image/png';
      if (name.endsWith('.jpg') || name.endsWith('.jpeg')) ctype = 'image/jpeg';
      if (choice == 'voice') ctype = 'audio/mpeg';
      await chat.sendFile(
        userId: auth.user!.id,
        file: File(path),
        contentType: ctype,
        voice: choice == 'voice',
      );
    }
    if (chat.error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(chat.error!)));
    }
  }

  Future<void> _recordVoice(String userId) async {
    final recorder = AudioRecorder();
    if (!await recorder.hasPermission()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone permission required')),
      );
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/relay-voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    if (!mounted) {
      await recorder.cancel();
      return;
    }
    final keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Recording…'),
        content: const Text('Tap stop when finished.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Stop & send'),
          ),
        ],
      ),
    );
    final out = await recorder.stop();
    await recorder.dispose();
    if (keep != true || out == null) {
      try {
        await File(path).delete();
      } catch (_) {}
      return;
    }
    if (!mounted) return;
    final chat = context.read<ChatController>();
    await chat.sendFile(
      userId: userId,
      file: File(out),
      contentType: 'audio/mp4',
      voice: true,
    );
    if (chat.error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(chat.error!)),
      );
    }
  }

  Future<void> _createPoll() async {
    final q = TextEditingController();
    final o1 = TextEditingController();
    final o2 = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create poll'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: q, decoration: const InputDecoration(hintText: 'Question')),
            TextField(controller: o1, decoration: const InputDecoration(hintText: 'Option 1')),
            TextField(controller: o2, decoration: const InputDecoration(hintText: 'Option 2')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Send')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final auth = context.read<AuthController>();
    await context.read<ChatController>().sendPoll(
          auth.user!.id,
          q.text.trim(),
          [o1.text.trim(), o2.text.trim()].where((e) => e.isNotEmpty).toList(),
        );
    q.dispose();
    o1.dispose();
    o2.dispose();
  }

  Future<void> _addHighlight(ChatMessage message) async {
    try {
      await context.read<ChatController>().api.addHighlight(
            widget.conversation.id,
            message.id,
            note: message.body.length > 40
                ? '${message.body.substring(0, 40)}…'
                : message.body,
          );
      await _loadPolish();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Added to highlights')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _pollCreateGroup(ChatMessage message) async {
    final api = context.read<ChatController>().api;
    try {
      final voters = await api.pollVoters(message.id);
      final options =
          (voters['options'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      if (!mounted) return;
      if (options.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No poll options / votes')),
        );
        return;
      }
      final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text('Create group from option voters'),
              ),
              ...options.map(
                (o) => ListTile(
                  title: Text(o['label'] as String? ?? 'Option'),
                  subtitle: Text('${o['votes'] ?? 0} votes'),
                  onTap: () => Navigator.pop(ctx, o),
                ),
              ),
            ],
          ),
        ),
      );
      if (picked == null || !mounted) return;
      final conv = await api.createGroupFromPoll(
        messageId: message.id,
        optionId: picked['option_id'] as String,
        title: 'Poll: ${picked['label'] ?? ''}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Group created: ${conv['title'] ?? conv['id']}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _onMessageTap(ChatMessage message) async {
    if (message.viewOnce && !message.deletedForEveryone) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ViewOnceViewerScreen(message: message),
        ),
      );
      if (!mounted) return;
      final user = context.read<AuthController>().user;
      if (user != null) {
        await context.read<ChatController>().refreshActive(user.id);
      }
      return;
    }
    if (message.messageType == 'album') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AlbumViewerScreen(message: message),
        ),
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
    await context
        .read<ChatController>()
        .editMessage(auth.user!.id, message.id, next);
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
    final subtitle = chat.typingUserId != null
        ? 'typing…'
        : (widget.conversation.isGroup
            ? (_onlineLabel ?? chat.peerPresenceLabel ?? '')
            : (chat.peerPresenceLabel ?? ''));

    return Scaffold(
      body: AtmosphereBackground(
        child: Column(
          children: [
            const IncomingCallBanner(),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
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
                      child: _searching
                          ? TextField(
                              controller: _search,
                              autofocus: true,
                              decoration: const InputDecoration(
                                hintText: 'Search in chat',
                                isDense: true,
                              ),
                              onChanged: (q) => chat.searchInChat(q),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.conversation.title,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                if (subtitle.isNotEmpty || _blockExport)
                                  Text(
                                    [
                                      if (subtitle.isNotEmpty) subtitle,
                                      if (_blockExport) 'restricted',
                                    ].join(' · '),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.signal),
                                  ),
                              ],
                            ),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() {
                          _searching = !_searching;
                          if (!_searching) {
                            _search.clear();
                            final user = context.read<AuthController>().user;
                            if (user != null) chat.refreshActive(user.id);
                          }
                        });
                      },
                      icon: Icon(
                        _searching ? Icons.close_rounded : Icons.search_rounded,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Chat info',
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChatInfoScreen(
                              conversation: widget.conversation,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.info_outline_rounded),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        final messenger = ScaffoldMessenger.of(context);
                        switch (v) {
                          case 'mute':
                            await chat.patchActive(mutedMinutes: 60 * 8);
                          case 'unmute':
                            await chat.patchActive(unmute: true);
                          case 'pin':
                            await chat.patchActive(pinned: true);
                          case 'unpin':
                            await chat.patchActive(pinned: false);
                          case 'archive':
                            final nav = Navigator.of(context);
                            await chat.patchActive(archived: true);
                            nav.pop();
                          case 'clear':
                            await chat.patchActive(clear: true);
                          case 'voice':
                          case 'video':
                            final session = await chat.startCall(v);
                            if (session != null && context.mounted) {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ActiveCallScreen(
                                    session: session,
                                    title: widget.conversation.title,
                                  ),
                                ),
                              );
                            } else if (chat.error != null) {
                              messenger.showSnackBar(
                                SnackBar(content: Text(chat.error!)),
                              );
                            }
                          case 'group_call':
                            try {
                              final call = await chat.api.startGroupCall(
                                conversationId: widget.conversation.id,
                                kind: 'voice',
                              );
                              if (!context.mounted) return;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Group call ${call['id'] ?? ''} ringing',
                                  ),
                                ),
                              );
                            } catch (e) {
                              messenger.showSnackBar(
                                SnackBar(content: Text('$e')),
                              );
                            }
                          case 'call_link':
                            try {
                              final link = await chat.api.createCallLink(
                                conversationId: widget.conversation.id,
                              );
                              final url = link['link_url'] as String? ?? '';
                              await Clipboard.setData(ClipboardData(text: url));
                              messenger.showSnackBar(
                                SnackBar(content: Text('Link copied: $url')),
                              );
                            } catch (e) {
                              messenger.showSnackBar(
                                SnackBar(content: Text('$e')),
                              );
                            }
                          case 'voice_room':
                            if (!context.mounted) return;
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => VoiceRoomScreen(
                                  conversationId: widget.conversation.id,
                                ),
                              ),
                            );
                          case 'scheduled':
                            if (!context.mounted) return;
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ScheduledScreen(
                                  conversationId: widget.conversation.id,
                                ),
                              ),
                            );
                          case 'poll':
                            await _createPoll();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'voice',
                          child: Text('Voice call'),
                        ),
                        const PopupMenuItem(
                          value: 'video',
                          child: Text('Video call'),
                        ),
                        if (widget.conversation.isGroup)
                          const PopupMenuItem(
                            value: 'group_call',
                            child: Text('Group call'),
                          ),
                        const PopupMenuItem(
                          value: 'call_link',
                          child: Text('Create call link'),
                        ),
                        const PopupMenuItem(
                          value: 'voice_room',
                          child: Text('Voice room'),
                        ),
                        const PopupMenuItem(
                          value: 'scheduled',
                          child: Text('Scheduled'),
                        ),
                        const PopupMenuItem(
                          value: 'poll',
                          child: Text('Create poll'),
                        ),
                        const PopupMenuItem(value: 'mute', child: Text('Mute 8h')),
                        const PopupMenuItem(
                          value: 'unmute',
                          child: Text('Unmute'),
                        ),
                        const PopupMenuItem(value: 'pin', child: Text('Pin')),
                        const PopupMenuItem(
                          value: 'unpin',
                          child: Text('Unpin'),
                        ),
                        const PopupMenuItem(
                          value: 'archive',
                          child: Text('Archive'),
                        ),
                        const PopupMenuItem(
                          value: 'clear',
                          child: Text('Clear chat'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_highlights.isNotEmpty)
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  itemCount: _highlights.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final h = _highlights[i];
                    return InputChip(
                      avatar: const Icon(Icons.auto_awesome, size: 16),
                      label: Text(
                        (h['note'] as String?)?.isNotEmpty == true
                            ? h['note'] as String
                            : (h['body_preview'] as String? ?? 'Highlight'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Highlight · ${h['message_id']}',
                            ),
                          ),
                        );
                      },
                      onDeleted: () async {
                        try {
                          await context.read<ChatController>().api.removeHighlight(
                                widget.conversation.id,
                                h['id'] as String,
                              );
                          await _loadPolish();
                        } catch (_) {}
                      },
                    );
                  },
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
                  await _loadPolish();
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
                      bubbleMineColor: _bubbleMine,
                      bubbleTheirsColor: _bubbleTheirs,
                      onLongPress: () => _onMessageLongPress(message),
                      onTap: () => _onMessageTap(message),
                    );
                  },
                ),
              ),
            ),
            if (chat.replyTo != null)
              Container(
                color: AppColors.surface,
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Replying: ${chat.replyTo!.body}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      onPressed: () => chat.setReplyTo(null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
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
                      padding: const EdgeInsets.fromLTRB(4, 10, 12, 10),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: _attach,
                            icon: const Icon(Icons.attach_file_rounded,
                                color: AppColors.mute),
                          ),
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
                          if (widget.conversation.isGroup)
                            IconButton(
                              tooltip: 'Mention',
                              onPressed: _pickMention,
                              icon: const Icon(
                                Icons.alternate_email,
                                color: AppColors.mute,
                              ),
                            ),
                          Expanded(
                            child: TextField(
                              controller: _composer,
                              minLines: 1,
                              maxLines: 4,
                              textInputAction: TextInputAction.send,
                              onChanged: _onComposerChanged,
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
