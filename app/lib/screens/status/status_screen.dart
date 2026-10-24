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
    await api.postStatus(text);
    _composer.clear();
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _composer,
                  decoration: const InputDecoration(hintText: 'Share a status…'),
                ),
              ),
              IconButton(
                onPressed: _post,
                icon: const Icon(Icons.send_rounded, color: AppColors.signal),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (context, i) {
                      final s = _items[i];
                      return ListTile(
                        title: Text(s['body'] as String? ?? ''),
                        subtitle: Text(s['user_id'] as String? ?? ''),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
