import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/atmosphere_background.dart';
import '../../widgets/incoming_call_banner.dart';
import '../calls/calls_screen.dart';
import '../communities/communities_screen.dart';
import '../status/status_screen.dart';
import 'home_screen.dart';

/// WhatsApp-style shell: Chats / Updates / Communities / Calls.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: Column(
          children: [
            const IncomingCallBanner(),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: const [
                  HomeScreen(),
                  StatusScreen(embedded: true),
                  CommunitiesScreen(embedded: true),
                  CallsScreen(),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _index == 0 ? const HomeFab() : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        backgroundColor: AppColors.surface.withValues(alpha: 0.96),
        indicatorColor: AppColors.signal.withValues(alpha: 0.18),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.amp_stories_outlined),
            selectedIcon: Icon(Icons.amp_stories),
            label: 'Updates',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups_rounded),
            label: 'Communities',
          ),
          NavigationDestination(
            icon: Icon(Icons.call_outlined),
            selectedIcon: Icon(Icons.call),
            label: 'Calls',
          ),
        ],
      ),
    );
  }
}
