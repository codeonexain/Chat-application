import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';

class CommunityDetailScreen extends StatefulWidget {
  const CommunityDetailScreen({super.key, required this.communityId});

  final String communityId;

  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen> {
  Map<String, dynamic>? _detail;
  List<Map<String, dynamic>> _events = [];
  List<Map<String, dynamic>> _announcements = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<ChatApi>();
    try {
      _detail = await api.getCommunity(widget.communityId);
      _events = await api.listCommunityEvents(widget.communityId);
      _announcements = await api.listAnnouncements(widget.communityId);
    } catch (_) {
      _detail = null;
      _events = [];
      _announcements = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _createEvent() async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final title = TextEditingController();
    final desc = TextEditingController();
    var starts = DateTime.now().add(const Duration(days: 1));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New event'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            TextField(
              controller: desc,
              decoration: const InputDecoration(labelText: 'Description'),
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
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok != true || title.text.trim().isEmpty) return;
    try {
      await api.createCommunityEvent(
        communityId: widget.communityId,
        title: title.text.trim(),
        description: desc.text.trim(),
        startsAt: starts.toUtc(),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _announce() async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final body = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Announcement'),
        content: TextField(
          controller: body,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Message to community'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Post'),
          ),
        ],
      ),
    );
    if (ok != true || body.text.trim().isEmpty) return;
    try {
      await api.createAnnouncement(widget.communityId, body.text.trim());
      await _load();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _linkGroup() async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final chats = context.read<ChatController>().conversations
        .where((c) => c.isGroup)
        .toList();
    if (chats.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No groups to link')),
      );
      return;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: chats
              .map(
                (c) => ListTile(
                  title: Text(c.title),
                  onTap: () => Navigator.pop(ctx, c.id),
                ),
              )
              .toList(),
        ),
      ),
    );
    if (picked == null) return;
    try {
      await api.linkCommunityGroup(widget.communityId, picked);
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _detail?['name'] as String? ?? 'Community';
    final desc = _detail?['description'] as String? ?? '';
    final members = (_detail?['members'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final groups = (_detail?['groups'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        Expanded(
                          child: Text(
                            name,
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        IconButton(
                          onPressed: _announce,
                          icon: const Icon(Icons.campaign_outlined),
                          tooltip: 'Announce',
                        ),
                        IconButton(
                          onPressed: _createEvent,
                          icon: const Icon(Icons.event_outlined),
                          tooltip: 'Event',
                        ),
                        IconButton(
                          onPressed: _linkGroup,
                          icon: const Icon(Icons.link_rounded),
                          tooltip: 'Link group',
                        ),
                      ],
                    ),
                    if (desc.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 16),
                        child: Text(desc, style: TextStyle(color: AppColors.ink.withValues(alpha: 0.7))),
                      ),
                    Text('Announcements', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (_announcements.isEmpty)
                      const Text('No announcements yet.')
                    else
                      ..._announcements.map(
                        (a) => ListTile(
                          leading: const Icon(Icons.campaign_outlined),
                          title: Text(a['body'] as String? ?? ''),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text('Events', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (_events.isEmpty)
                      const Text('No events yet.')
                    else
                      ..._events.map(
                        (e) => ListTile(
                          leading: const Icon(Icons.event_outlined),
                          title: Text(e['title'] as String? ?? ''),
                          subtitle: Text(
                            '${e['going_count'] ?? 0} going · ${e['maybe_count'] ?? 0} maybe',
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (r) async {
                              await context.read<ChatApi>().rsvpCommunityEvent(
                                    widget.communityId,
                                    e['id'] as String,
                                    r,
                                  );
                              await _load();
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'going', child: Text('Going')),
                              PopupMenuItem(value: 'maybe', child: Text('Maybe')),
                              PopupMenuItem(value: 'cant', child: Text("Can't")),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text('Groups', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (groups.isEmpty)
                      const Text('No linked groups yet.')
                    else
                      ...groups.map(
                        (g) => ListTile(
                          leading: const Icon(Icons.forum_outlined),
                          title: Text(g['title'] as String? ?? 'Group'),
                          trailing: IconButton(
                            icon: const Icon(Icons.link_off_rounded),
                            onPressed: () async {
                              final cid = g['conversation_id'] as String?;
                              if (cid == null) return;
                              await context.read<ChatApi>().unlinkCommunityGroup(
                                    widget.communityId,
                                    cid,
                                  );
                              await _load();
                            },
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text('Members', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    ...members.map(
                      (m) => ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                        title: Text(m['name'] as String? ?? m['user_id'] as String? ?? ''),
                        subtitle: Text(m['role'] as String? ?? 'member'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
