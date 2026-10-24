import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../state/auth_controller.dart';
import '../../widgets/atmosphere_background.dart';
import 'settings_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Map<String, dynamic>? _privacy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await context.read<AuthController>().service.getPrivacy();
    if (mounted) setState(() => _privacy = p);
  }

  Future<void> _patch(Map<String, dynamic> patch) async {
    final updated =
        await context.read<AuthController>().service.updatePrivacy(patch);
    if (mounted) setState(() => _privacy = updated);
  }

  String _fmtMins(int mins) {
    final h = (mins ~/ 60) % 24;
    final m = mins % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  Future<void> _pickTime(bool start) async {
    final key = start ? 'quiet_hours_start' : 'quiet_hours_end';
    final current = (_privacy?[key] as num?)?.toInt() ?? (start ? 1320 : 480);
    final initial = TimeOfDay(hour: (current ~/ 60) % 24, minute: current % 60);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    await _patch({key: picked.hour * 60 + picked.minute});
  }

  @override
  Widget build(BuildContext context) {
    final p = _privacy;
    final enabled = p?['quiet_hours_enabled'] as bool? ?? false;
    final start = (p?['quiet_hours_start'] as num?)?.toInt() ?? 1320;
    final end = (p?['quiet_hours_end'] as num?)?.toInt() ?? 480;

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Text(
                    'Notifications',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (p == null)
                const Center(child: CircularProgressIndicator())
              else ...[
                SettingsPanel(
                  children: [
                    SwitchListTile(
                      title: const Text('Quiet hours'),
                      subtitle: const Text(
                        'Pause push notifications in a daily window (chat mute still works per conversation)',
                      ),
                      value: enabled,
                      onChanged: (v) => _patch({'quiet_hours_enabled': v}),
                    ),
                    if (enabled) ...[
                      const Divider(height: 1),
                      ListTile(
                        title: const Text('Starts'),
                        trailing: Text(_fmtMins(start)),
                        onTap: () => _pickTime(true),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        title: const Text('Ends'),
                        trailing: Text(_fmtMins(end)),
                        onTap: () => _pickTime(false),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Mute individual chats from the chat menu or by swiping on the home list.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.mute,
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
