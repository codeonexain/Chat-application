import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import 'channel_detail_screen.dart';

class ChannelsPanel extends StatefulWidget {
  const ChannelsPanel({super.key});

  @override
  State<ChannelsPanel> createState() => _ChannelsPanelState();
}

class _ChannelsPanelState extends State<ChannelsPanel> {
  List<Map<String, dynamic>> _following = [];
  List<Map<String, dynamic>> _discover = [];
  bool _loading = true;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<ChatApi>();
    try {
      _following = await api.followingChannels();
      _discover = await api.discoverChannels(q: _search.text.trim());
    } catch (_) {
      _following = [];
      _discover = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _create() async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final nameCtrl = TextEditingController();
    final handleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New channel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name'), autofocus: true),
            TextField(controller: handleCtrl, decoration: const InputDecoration(labelText: 'Handle', hintText: 'relay_news')),
            TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final c = await api.createChannel(
        name: nameCtrl.text.trim(),
        handle: handleCtrl.text.trim().toLowerCase(),
        description: descCtrl.text.trim(),
      );
      await _load();
      if (!mounted) return;
      final id = c['id'] as String?;
      if (id != null) {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ChannelDetailScreen(channelId: id)),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    hintText: 'Search channels',
                    isDense: true,
                  ),
                  onSubmitted: (_) => _load(),
                ),
              ),
              IconButton(onPressed: _load, icon: const Icon(Icons.search)),
              IconButton(onPressed: _create, icon: const Icon(Icons.add_rounded)),
            ],
          ),
          const SizedBox(height: 12),
          Text('Following', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          if (_following.isEmpty)
            const Text('No channels yet.', style: TextStyle(color: AppColors.mute))
          else
            ..._following.map(_tile),
          const SizedBox(height: 16),
          Text('Discover', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          if (_discover.isEmpty)
            const Text('Nothing found.', style: TextStyle(color: AppColors.mute))
          else
            ..._discover.map(_tile),
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> c) {
    final name = c['name'] as String? ?? 'Channel';
    final handle = c['handle'] as String? ?? '';
    final followers = c['follower_count'] ?? 0;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: AppColors.signal.withValues(alpha: 0.15),
        child: const Icon(Icons.campaign_outlined, color: AppColors.signal),
      ),
      title: Text(name),
      subtitle: Text('@$handle · $followers followers'),
      onTap: () async {
        final id = c['id'] as String?;
        if (id == null) return;
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ChannelDetailScreen(channelId: id)),
        );
        await _load();
      },
    );
  }
}
