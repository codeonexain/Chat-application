// File generated for Relay — replace values via FlutterFire CLI when shipping.
// ignore_for_file: lines_longer_than_80_chars
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Run `flutterfire configure` to overwrite this with real project values.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return android;
    }
  }

  /// Placeholder — swap via FlutterFire. Empty apiKey keeps init fail-closed →
  /// PushTokenService falls back to relay-dev tokens.
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_WEB_API_KEY', defaultValue: ''),
    appId: String.fromEnvironment('FIREBASE_WEB_APP_ID', defaultValue: '1:0:web:0'),
    messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID', defaultValue: '0'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: 'relay-dev'),
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_ANDROID_API_KEY', defaultValue: ''),
    appId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID', defaultValue: '1:0:android:0'),
    messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID', defaultValue: '0'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: 'relay-dev'),
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_IOS_API_KEY', defaultValue: ''),
    appId: String.fromEnvironment('FIREBASE_IOS_APP_ID', defaultValue: '1:0:ios:0'),
    messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID', defaultValue: '0'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: 'relay-dev'),
    iosBundleId: 'com.example.chatApplication',
  );
}
