import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/config.dart';
import 'core/theme/app_theme.dart';
import 'screens/splash/splash_screen.dart';
import 'services/api_client.dart';
import 'services/auth_service.dart';
import 'services/chat_api.dart';
import 'services/local_store.dart';
import 'services/session_store.dart';
import 'state/auth_controller.dart';
import 'state/chat_controller.dart';

class RelayApp extends StatelessWidget {
  const RelayApp({super.key, required this.store});

  final LocalStore store;

  @override
  Widget build(BuildContext context) {
    final session = SessionStore(store);
    late final AuthService authService;
    late final ApiClient api;

    api = ApiClient(
      baseUrl: AppConfig.apiBase,
      getAccessToken: () async => authService.accessToken,
    );
    authService = AuthService(api, session);

    return MultiProvider(
      providers: [
        Provider<LocalStore>.value(value: store),
        Provider<SessionStore>.value(value: session),
        Provider<ApiClient>.value(value: api),
        Provider<AuthService>.value(value: authService),
        Provider<ChatApi>(create: (_) => ChatApi(api)),
        ChangeNotifierProvider<AuthController>(
          create: (_) => AuthController(authService),
        ),
        ChangeNotifierProvider<ChatController>(
          create: (context) => ChatController(
            context.read<ChatApi>(),
            getDeviceId: () => authService.deviceId,
          ),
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
