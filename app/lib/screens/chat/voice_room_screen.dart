import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../widgets/atmosphere_background.dart';

class VoiceRoomScreen extends StatefulWidget {
  const VoiceRoomScreen({
    super.key,
    required this.conversationId,
    this.initialRoom,
  });

  final String conversationId;
  final Map<String, dynamic>? initialRoom;

  @override
  State<VoiceRoomScreen> createState() => _VoiceRoomScreenState();
}

class _VoiceRoomScreenState extends State<VoiceRoomScreen> {
  Map<String, dynamic>? _room;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _room = widget.initialRoom;
    _refresh();
  }

  Future<void> _refresh() async {
    final api = context.read<ChatApi>();
    try {
      _room = await api.voiceRoomForConversation(widget.conversationId);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      _room = await context.read<ChatApi>().startVoiceRoom(
            widget.conversationId,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _join() async {
    final id = _room?['id'] as String?;
    if (id == null) return;
    setState(() => _busy = true);
    try {
      _room = await context.read<ChatApi>().joinVoiceRoom(id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _leave() async {
    final id = _room?['id'] as String?;
    if (id == null) return;
    await context.read<ChatApi>().leaveVoiceRoom(id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _close() async {
    final id = _room?['id'] as String?;
    if (id == null) return;
    await context.read<ChatApi>().closeVoiceRoom(id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final participants =
        (_room?['participant_ids'] as List?)?.map((e) => '$e').toList() ?? [];
    final open = _room != null && (_room!['status'] as String?) == 'open';

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Text(
                      _room?['title'] as String? ?? 'Voice chat',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Icon(
                  Icons.graphic_eq_rounded,
                  size: 72,
                  color: open ? AppColors.signal : AppColors.mute,
                ),
                const SizedBox(height: 12),
                Text(
                  open
                      ? '${participants.length} in room'
                      : 'No active voice room',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.mute),
                ),
                const SizedBox(height: 16),
                if (open)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: participants
                        .map(
                          (p) => Chip(
                            label: Text(
                              p.length > 8 ? '${p.substring(0, 8)}…' : p,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                const Spacer(),
                if (_busy)
                  const Center(child: CircularProgressIndicator())
                else if (!open)
                  FilledButton(
                    onPressed: _start,
                    child: const Text('Start voice chat'),
                  )
                else ...[
                  FilledButton(onPressed: _join, child: const Text('Join')),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _leave, child: const Text('Leave')),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _close,
                    child: const Text(
                      'End for everyone',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
