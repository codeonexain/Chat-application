import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'screens/splash/splash_screen.dart';
import 'services/auth_service.dart';
import 'services/chat_service.dart';
import 'services/local_store.dart';
import 'state/auth_controller.dart';
import 'state/chat_controller.dart';

class RelayApp extends StatelessWidget {
  const RelayApp({super.key, required this.store});

  final LocalStore store;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<LocalStore>.value(value: store),
        Provider<AuthService>(
          create: (context) => AuthService(context.read<LocalStore>()),
        ),
        Provider<ChatService>(
          create: (context) => ChatService(context.read<LocalStore>()),
        ),
        ChangeNotifierProvider<AuthController>(
          create: (context) => AuthController(context.read<AuthService>()),
        ),
        ChangeNotifierProvider<ChatController>(
          create: (context) => ChatController(context.read<ChatService>()),
        ),
      ],
      child: MaterialApp(
        title: 'Relay',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const SplashScreen(),
      ),
    );
  }
}
