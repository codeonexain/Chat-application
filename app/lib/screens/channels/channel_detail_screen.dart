import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../widgets/atmosphere_background.dart';

class ChannelDetailScreen extends StatefulWidget {
  const ChannelDetailScreen({super.key, required this.channelId});

  final String channelId;

  @override
  State<ChannelDetailScreen> createState() => _ChannelDetailScreenState();
}

class _ChannelDetailScreenState extends State<ChannelDetailScreen> {
  Map<String, dynamic>? _channel;
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  final _postCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _postCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<ChatApi>();
    try {
      _channel = await api.getChannel(widget.channelId);
      _posts = await api.channelPosts(widget.channelId);
    } catch (_) {
      _channel = null;
      _posts = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggleFollow() async {
    final api = context.read<ChatApi>();
    final following = _channel?['following'] as bool? ?? false;
    if (following) {
      await api.unfollowChannel(widget.channelId);
    } else {
      await api.followChannel(widget.channelId);
    }
    await _load();
  }

  Future<void> _publish() async {
    final body = _postCtrl.text.trim();
    if (body.isEmpty) return;
    final api = context.read<ChatApi>();
    try {
      await api.createChannelPost(widget.channelId, body);
      _postCtrl.clear();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _channel?['name'] as String? ?? 'Channel';
    final handle = _channel?['handle'] as String? ?? '';
    final desc = _channel?['description'] as String? ?? '';
    final isOwner = _channel?['is_owner'] as bool? ?? false;
    final following = _channel?['following'] as bool? ?? false;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: Theme.of(context).textTheme.titleLarge),
                                Text('@$handle', style: const TextStyle(color: AppColors.mute)),
                              ],
                            ),
                          ),
                          if (!isOwner)
                            TextButton(
                              onPressed: _toggleFollow,
                              child: Text(following ? 'Unfollow' : 'Follow'),
                            ),
                        ],
                      ),
                    ),
                    if (desc.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(desc),
                        ),
                      ),
                    if (isOwner)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _postCtrl,
                                decoration: const InputDecoration(hintText: 'Broadcast to followers'),
                              ),
                            ),
                            IconButton(
                              onPressed: _publish,
                              icon: const Icon(Icons.send_rounded, color: AppColors.signal),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: _posts.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final p = _posts[i];
                          final created = DateTime.tryParse(p['created_at'] as String? ?? '');
                          final postId = p['id'] as String? ?? '';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(p['body'] as String? ?? ''),
                            subtitle: Text(
                              created == null
                                  ? ''
                                  : DateFormat.MMMd().add_jm().format(created.toLocal()),
                              style: const TextStyle(color: AppColors.mute),
                            ),
                            trailing: IconButton(
                              tooltip: 'React',
                              icon: const Icon(Icons.add_reaction_outlined),
                              onPressed: postId.isEmpty
                                  ? null
                                  : () async {
                                      try {
                                        await context
                                            .read<ChatApi>()
                                            .reactChannelPost(postId, '👍');
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text('Reacted 👍'),
                                          ),
                                        );
                                      } catch (e) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(content: Text('$e')),
                                        );
                                      }
                                    },
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
