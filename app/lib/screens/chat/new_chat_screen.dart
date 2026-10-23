import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/app_user.dart';
import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/avatar_chip.dart';
import '../../widgets/empty_state.dart';
import 'chat_screen.dart';

class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final _query = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<AppUser> _people(AuthController auth) {
    final registered = auth.directory();
    final demos = [
      const AppUser(
        id: 'demo-aria',
        name: 'Aria Lane',
        email: 'aria@relay.app',
        bio: 'Product design',
      ),
      const AppUser(
        id: 'demo-noah',
        name: 'Noah Berg',
        email: 'noah@relay.app',
        bio: 'Backend',
      ),
      const AppUser(
        id: 'demo-mira',
        name: 'Mira Sol',
        email: 'mira@relay.app',
        bio: 'Photography',
      ),
    ];

    final map = <String, AppUser>{};
    for (final person in [...demos, ...registered]) {
      map[person.id] = person;
    }

    final list = map.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    if (_filter.isEmpty) return list;
    final q = _filter.toLowerCase();
    return list
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.email.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> _open(AppUser other) async {
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    final conversation = await chat.startWith(auth.user!, other);
    await chat.openConversation(conversation.id, auth.user!.id);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ChatScreen(conversation: conversation),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final people = _people(auth);

    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    Text(
                      'New chat',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: _query,
                  onChanged: (v) => setState(() => _filter = v.trim()),
                  decoration: const InputDecoration(
                    hintText: 'Find someone',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: people.isEmpty
                    ? const EmptyState(
                        title: 'No people found',
                        body:
                            'Create another account on this device, or chat with the demo contacts.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                        itemCount: people.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final person = people[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            leading: AvatarChip(
                              label: person.initials,
                              hue: (person.name.hashCode % 360).abs().toDouble(),
                            ),
                            title: Text(person.name),
                            subtitle: Text(
                              person.bio.isEmpty ? person.email : person.bio,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.mute),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.mute,
                            ),
                            onTap: () => _open(person),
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
