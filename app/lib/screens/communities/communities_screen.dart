import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../widgets/atmosphere_background.dart';
import 'community_detail_screen.dart';

class CommunitiesScreen extends StatefulWidget {
  const CommunitiesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

class _CommunitiesScreenState extends State<CommunitiesScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _items = await context.read<ChatApi>().listCommunities();
    } catch (e) {
      _error = e.toString();
      _items = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _create() async {
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New community'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
              autofocus: true,
            ),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      await api.createCommunity(
        nameCtrl.text.trim(),
        description: descCtrl.text.trim(),
      );
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = AtmosphereBackground(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Communities',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: _create,
                    icon: const Icon(Icons.add_rounded),
                    tooltip: 'New community',
                  ),
                ],
              ),
            ),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Expanded(
                child: Center(
                  child: TextButton(onPressed: _load, child: Text('Retry: $_error')),
                ),
              )
            else if (_items.isEmpty)
              const Expanded(
                child: Center(
                  child: Text(
                    'No communities yet.\nCreate one to group related chats.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (context, i) {
                      final c = _items[i];
                      final name = c['name'] as String? ?? 'Community';
                      final desc = c['description'] as String? ?? '';
                      final members = c['member_count'] ?? 0;
                      final groups = c['group_count'] ?? 0;
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        tileColor: AppColors.surface.withValues(alpha: 0.7),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.signal.withValues(alpha: 0.2),
                          child: const Icon(Icons.groups_rounded, color: AppColors.signal),
                        ),
                        title: Text(name),
                        subtitle: Text(
                          [
                            if (desc.isNotEmpty) desc,
                            '$members members · $groups groups',
                          ].join('\n'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () async {
                          final id = c['id'] as String?;
                          if (id == null) return;
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CommunityDetailScreen(communityId: id),
                            ),
                          );
                          await _load();
                        },
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (widget.embedded) return body;
    return Scaffold(body: body);
  }
}
