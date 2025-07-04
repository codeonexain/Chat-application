import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'profile_screen.dart'; // Import ProfilePage from the correct location
import 'package:flutter/services.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final user = FirebaseAuth.instance.currentUser;
  String _displayName = 'Loading...';
  String _about = 'Loading...';
  String? _photoURL;
  
  // State variables for other settings
  bool _isDarkMode = false;
  String _fontSize = 'Medium';
  bool _enableNotifications = true;
  String _lastSeen = 'Everyone';
  bool _readReceipts = true;
  bool _appLock = false;
  
  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    if (user != null) {
      // Get display name and photo from FirebaseAuth
      _displayName = user!.displayName ?? 'No Name';
      _photoURL = user!.photoURL;

      // Get 'about' from Firestore
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user!.uid).get();
      if (mounted && userDoc.exists) {
        setState(() {
          _about = userDoc.data()?['about'] ?? 'Hey there! I am using WhatsApp.';
        });
      } else {
        setState(() {
         _about = 'No about status found.';
        });
      }
    } else {
      setState(() {
        _displayName = 'Not logged in';
        _about = 'Not logged in';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: const Color(0xFF202C33),
      ),
      body: ListView(
        children: [
          _buildProfileSection(),
          _buildSectionDivider(),
          _buildAppearanceSection(),
          _buildSectionDivider(),
          _buildNotificationsSection(),
          _buildSectionDivider(),
          _buildPrivacyAndSecuritySection(),
          _buildSectionDivider(),
          _buildAccountSection(),
          _buildSectionDivider(),
          _buildAboutSection(),
        ],
      ),
    );
  }

  Widget _buildSectionDivider() {
    return const Divider(height: 1, thickness: 1, color: Color(0xFF202C33));
  }

  Widget _buildProfileSection() {
    return ListTile(
      leading: CircleAvatar(
        radius: 30,
        backgroundImage: _photoURL != null && _photoURL!.isNotEmpty ? NetworkImage(_photoURL!) : null,
        child: (_photoURL == null || _photoURL!.isEmpty) ? const Icon(Icons.person, size: 30) : null,
      ),
      title: Text(_displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(_about, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (context) => const ProfilePage()),
        ).then((_) => _loadUserData()); // Refresh data when returning
      },
    );
  }

  Widget _buildAppearanceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.all(16.0),
          child: Text('Appearance', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        SwitchListTile(
          title: const Text('Dark Mode'),
          secondary: const Icon(Icons.dark_mode),
          value: _isDarkMode,
          onChanged: (bool value) {
            setState(() {
              _isDarkMode = value;
            });
          },
        ),
        ListTile(
          leading: const Icon(Icons.wallpaper),
          title: const Text('Chat Wallpaper'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            // Navigate to Chat Wallpaper screen
          },
        ),
        ListTile(
          leading: const Icon(Icons.font_download),
          title: const Text('Font Size'),
          trailing: DropdownButton<String>(
            value: _fontSize,
            onChanged: (String? newValue) {
              setState(() {
                _fontSize = newValue!;
              });
            },
            items: <String>['Small', 'Medium', 'Large']
                .map<DropdownMenuItem<String>>((String value) {
              return DropdownMenuItem<String>(
                value: value,
                child: Text(value),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.all(16.0),
          child: Text('Notifications', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        SwitchListTile(
          title: const Text('Enable Notifications'),
          secondary: const Icon(Icons.notifications),
          value: _enableNotifications,
          onChanged: (bool value) {
            setState(() {
              _enableNotifications = value;
            });
          },
        ),
        ListTile(
          leading: const Icon(Icons.music_note),
          title: const Text('Notification Sound'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            // Navigate to sound picker
          },
        ),
        ListTile(
          leading: const Icon(Icons.volume_off),
          title: const Text('Mute Chats'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            // Navigate to muted chats list
          },
        ),
      ],
    );
  }

  Widget _buildPrivacyAndSecuritySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.all(16.0),
          child: Text('Privacy & Security', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        ListTile(
          leading: const Icon(Icons.visibility),
          title: const Text('Last Seen'),
          trailing: DropdownButton<String>(
            value: _lastSeen,
            onChanged: (String? newValue) {
              setState(() {
                _lastSeen = newValue!;
              });
            },
            items: <String>['Everyone', 'Contacts', 'Nobody']
                .map<DropdownMenuItem<String>>((String value) {
              return DropdownMenuItem<String>(
                value: value,
                child: Text(value),
              );
            }).toList(),
          ),
        ),
        SwitchListTile(
          title: const Text('Read Receipts'),
          secondary: const Icon(Icons.done_all),
          value: _readReceipts,
          onChanged: (bool value) {
            setState(() {
              _readReceipts = value;
            });
          },
        ),
        ListTile(
          leading: const Icon(Icons.block),
          title: const Text('Blocked Users'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            // Navigate to blocked users list
          },
        ),
        SwitchListTile(
          title: const Text('App Lock (Fingerprint)'),
          secondary: const Icon(Icons.fingerprint),
          value: _appLock,
          onChanged: (bool value) {
            setState(() {
              _appLock = value;
            });
          },
        ),
      ],
    );
  }

  Widget _buildAccountSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.all(16.0),
          child: Text('Account', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        ListTile(
          leading: const Icon(Icons.lock_reset),
          title: const Text('Change Password'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            // Navigate to change password screen
          },
        ),
        ListTile(
          leading: const Icon(Icons.delete, color: Colors.red),
          title: const Text('Delete Account', style: TextStyle(color: Colors.red)),
          onTap: () {
            // Show confirmation dialog for delete
          },
        ),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Logout'),
          onTap: () {
            // Show confirmation dialog for logout
            showDialog(
              context: context,
              builder: (BuildContext context) {
                return AlertDialog(
                  title: const Text('Logout'),
                  content: const Text('Are you sure you want to logout?'),
                  actions: [
                    TextButton(
                      child: const Text('Cancel'),
                      onPressed: () {
                        Navigator.of(context).pop();
                      },
                    ),
                    TextButton(
                      child: const Text('Logout', style: TextStyle(color: Colors.red)),
                      onPressed: () {
                        // Perform logout
                        Navigator.of(context).pop(); // Close dialog
                        // Add navigation logic to go to login screen
                      },
                    ),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildAboutSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.all(16.0),
          child: Text('About', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('App Version'),
          subtitle: Text('1.0.0'),
        ),
        ListTile(
          leading: const Icon(Icons.privacy_tip),
          title: const Text('Privacy Policy'),
          onTap: () {
            // Open privacy policy link
          },
        ),
        ListTile(
          leading: const Icon(Icons.gavel),
          title: const Text('Terms & Conditions'),
          onTap: () {
            // Open terms & conditions link
          },
        ),
      ],
    );
  }
} 