import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../widgets/atmosphere_background.dart';
import '../channels/channels_screen.dart';

class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  final _composer = TextEditingController();
  final _music = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _composer.dispose();
    _music.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<ChatApi>();
    try {
      _items = await api.statusFeed();
    } catch (_) {
      _items = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post() async {
    final text = _composer.text.trim();
    if (text.isEmpty) return;
    final api = context.read<ChatApi>();
    await api.postStatusRich(
      text,
      musicTitle: _music.text.trim(),
    );
    _composer.clear();
    _music.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      top: !widget.embedded,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(widget.embedded ? 20 : 8, 12, 16, 0),
            child: Row(
              children: [
                if (!widget.embedded)
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                Text(
                  widget.embedded ? 'Updates' : 'Status',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ],
            ),
          ),
          TabBar(
            controller: _tabs,
            labelColor: AppColors.signal,
            tabs: const [
              Tab(text: 'Status'),
              Tab(text: 'Channels'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _statusTab(),
                const ChannelsPanel(),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) return body;
    return Scaffold(body: AtmosphereBackground(child: body));
  }

  Widget _statusTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _composer,
                  decoration: const InputDecoration(hintText: 'Share a status…'),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _post, child: const Text('Post')),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _music,
            decoration: const InputDecoration(
              hintText: 'Music title (optional)',
              prefixIcon: Icon(Icons.music_note_outlined, size: 20),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.isEmpty ? 1 : _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      if (_items.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.only(top: 48),
                          child: Center(
                            child: Text(
                              'No updates yet',
                              style: TextStyle(color: AppColors.mute),
                            ),
                          ),
                        );
                      }
                      final s = _items[i];
                      return InkWell(
                        onTap: () async {
                          final id = s['id'] as String?;
                          if (id != null) {
                            await context.read<ChatApi>().viewStatus(id);
                            await _load();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s['body'] as String? ?? '',
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              if ((s['music_title'] as String?)?.isNotEmpty ==
                                  true) ...[
                                const SizedBox(height: 4),
                                Text(
                                  '♪ ${s['music_title']}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: AppColors.signal),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                'views ${s['view_count'] ?? 0} · tap to view',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: AppColors.mute),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
