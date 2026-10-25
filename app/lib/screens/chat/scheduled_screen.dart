import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../widgets/atmosphere_background.dart';

class ScheduledScreen extends StatefulWidget {
  const ScheduledScreen({super.key, this.conversationId});

  final String? conversationId;

  @override
  State<ScheduledScreen> createState() => _ScheduledScreenState();
}

class _ScheduledScreenState extends State<ScheduledScreen> {
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _calls = [];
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
      final msgs = await api.listScheduledMessages();
      final calls = await api.listScheduledCalls();
      final cid = widget.conversationId;
      _messages = cid == null
          ? msgs
          : msgs.where((m) => m['conversation_id'] == cid).toList();
      _calls = cid == null
          ? calls
          : calls.where((c) => c['conversation_id'] == cid).toList();
    } catch (_) {
      _messages = [];
      _calls = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _scheduleMessage() async {
    final cid = widget.conversationId;
    if (cid == null) return;
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    final body = TextEditingController();
    var when = DateTime.now().toUtc().add(const Duration(minutes: 5));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Schedule message'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: body,
              decoration: const InputDecoration(labelText: 'Message'),
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(DateFormat.yMMMd().add_jm().format(when.toLocal())),
              trailing: const Icon(Icons.schedule),
              onTap: () async {
                final d = await showDatePicker(
                  context: ctx,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                  initialDate: when.toLocal(),
                );
                if (d == null) return;
                if (!ctx.mounted) return;
                final t = await showTimePicker(
                  context: ctx,
                  initialTime: TimeOfDay.fromDateTime(when.toLocal()),
                );
                if (t == null) return;
                when = DateTime(d.year, d.month, d.day, t.hour, t.minute).toUtc();
                (ctx as Element).markNeedsBuild();
              },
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
            child: const Text('Schedule'),
          ),
        ],
      ),
    );
    if (ok != true || body.text.trim().isEmpty) return;
    try {
      await api.scheduleMessage(
        conversationId: cid,
        body: body.text.trim(),
        runAt: when,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _scheduleCall() async {
    final cid = widget.conversationId;
    if (cid == null) return;
    final api = context.read<ChatApi>();
    final messenger = ScaffoldMessenger.of(context);
    var when = DateTime.now().toUtc().add(const Duration(hours: 1));
    var kind = 'voice';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Schedule call'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'voice', label: Text('Voice')),
                  ButtonSegment(value: 'video', label: Text('Video')),
                ],
                selected: {kind},
                onSelectionChanged: (s) => setLocal(() => kind = s.first),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(DateFormat.yMMMd().add_jm().format(when.toLocal())),
                trailing: const Icon(Icons.schedule),
                onTap: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    initialDate: when.toLocal(),
                  );
                  if (d == null) return;
                  if (!ctx.mounted) return;
                  final t = await showTimePicker(
                    context: ctx,
                    initialTime: TimeOfDay.fromDateTime(when.toLocal()),
                  );
                  if (t == null) return;
                  setLocal(() {
                    when = DateTime(d.year, d.month, d.day, t.hour, t.minute)
                        .toUtc();
                  });
                },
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
              child: const Text('Schedule'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await api.scheduleCall(
        conversationId: cid,
        runAt: when,
        kind: kind,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  String _fmt(dynamic iso) {
    try {
      return DateFormat.yMMMd()
          .add_jm()
          .format(DateTime.parse(iso as String).toLocal());
    } catch (_) {
      return '$iso';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Text(
                      'Scheduled',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    if (widget.conversationId != null) ...[
                      IconButton(
                        tooltip: 'Schedule message',
                        onPressed: _scheduleMessage,
                        icon: const Icon(Icons.schedule_send_outlined),
                      ),
                      IconButton(
                        tooltip: 'Schedule call',
                        onPressed: _scheduleCall,
                        icon: const Icon(Icons.phone_callback_outlined),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        children: [
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                            child: Text(
                              'Messages',
                              style: TextStyle(color: AppColors.mute),
                            ),
                          ),
                          if (_messages.isEmpty)
                            const ListTile(title: Text('None pending'))
                          else
                            ..._messages.map(
                              (m) => ListTile(
                                title: Text(m['body'] as String? ?? ''),
                                subtitle: Text(
                                  '${m['status']} · ${_fmt(m['run_at'])}',
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () async {
                                    await context
                                        .read<ChatApi>()
                                        .cancelScheduledMessage(
                                          m['id'] as String,
                                        );
                                    await _load();
                                  },
                                ),
                              ),
                            ),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                            child: Text(
                              'Calls',
                              style: TextStyle(color: AppColors.mute),
                            ),
                          ),
                          if (_calls.isEmpty)
                            const ListTile(title: Text('None pending'))
                          else
                            ..._calls.map(
                              (c) => ListTile(
                                title: Text(
                                  '${c['kind'] ?? 'voice'} call',
                                ),
                                subtitle: Text(
                                  '${c['status']} · ${_fmt(c['run_at'])}',
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () async {
                                    await context
                                        .read<ChatApi>()
                                        .cancelScheduledCall(
                                          c['id'] as String,
                                        );
                                    await _load();
                                  },
                                ),
                              ),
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
