import 'package:flutter/material.dart';

import '../settings/account_screen.dart';

/// Profile entry redirects into Account settings (name, about, password).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => const AccountScreen();
}
