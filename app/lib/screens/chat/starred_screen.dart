import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/auth_controller.dart';
import '../../state/chat_controller.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/message_bubble.dart';

class StarredScreen extends StatefulWidget {
  const StarredScreen({super.key});

  @override
  State<StarredScreen> createState() => _StarredScreenState();
}

class _StarredScreenState extends State<StarredScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ChatController>().loadStarred();
    });
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatController>();
    final me = context.watch<AuthController>().user?.id;
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Text('Starred',
                        style: Theme.of(context).textTheme.titleLarge),
                  ],
                ),
              ),
              Expanded(
                child: chat.starredMessages.isEmpty
                    ? const Center(child: Text('No starred messages'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: chat.starredMessages.length,
                        itemBuilder: (context, i) {
                          final m = chat.starredMessages[i];
                          return MessageBubble(
                            message: m,
                            mine: me != null && m.senderId == me,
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
