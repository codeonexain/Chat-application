import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../screens/calls/active_call_screen.dart';
import '../state/chat_controller.dart';

class IncomingCallBanner extends StatelessWidget {
  const IncomingCallBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final call = context.watch<ChatController>().incomingCall;
    if (call == null) return const SizedBox.shrink();
    final chat = context.read<ChatController>();
    return Material(
      color: AppColors.ink,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Icon(
                call.kind == 'video'
                    ? Icons.videocam_rounded
                    : Icons.call_rounded,
                color: Colors.white,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Incoming ${call.kind} call',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              TextButton(
                onPressed: () => chat.answerCall(accept: false),
                child: const Text('Decline', style: TextStyle(color: Colors.white70)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.green),
                onPressed: () async {
                  final session = await chat.answerCall(accept: true);
                  if (session == null || !context.mounted) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ActiveCallScreen(
                        session: session,
                        title: 'Call',
                      ),
                    ),
                  );
                },
                child: const Text('Accept'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
