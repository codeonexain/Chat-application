import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'services/local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  try {
    final opts = DefaultFirebaseOptions.currentPlatform;
    if (opts.apiKey.isNotEmpty) {
      await Firebase.initializeApp(options: opts);
    }
  } catch (e) {
    debugPrint('Firebase init skipped: $e');
  }

  final store = await LocalStore.open();
  runApp(RelayApp(store: store));
}
