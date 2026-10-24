import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/atmosphere_background.dart';
import 'settings_screen.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                  Text('About', style: Theme.of(context).textTheme.headlineSmall),
                ],
              ),
              const SizedBox(height: 12),
              SettingsPanel(
                children: [
                  const ListTile(
                    title: Text('Relay'),
                    subtitle: Text('Private messaging · email identity'),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    title: Text('App version'),
                    subtitle: Text('1.0.0'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    title: const Text('API endpoint'),
                    subtitle: Text(
                      AppConfig.apiBase,
                      style: const TextStyle(color: AppColors.mute),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
