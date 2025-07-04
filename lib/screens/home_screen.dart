import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'chat_list_screen.dart';
import 'chat_detail_screen.dart';
import 'new_chat_screen.dart';
import 'profile_screen.dart';
import 'settings_page.dart';
import 'auth_screen.dart';
import 'package:flutter/services.dart';

class WhatsAppHomePage extends StatefulWidget {
  final String? displayName;
  const WhatsAppHomePage({super.key, this.displayName});

  @override
  State<WhatsAppHomePage> createState() => _WhatsAppHomePageState();
}

class _WhatsAppHomePageState extends State<WhatsAppHomePage> {
  int _selectedIndex = 0;
  final List<Widget> _pages = [
    const ChatListScreen(),
    const UpdatesPage(),
    const CommunitiesPage(),
    const CallsPage(),
  ];

  void _openProfilePage() async {
    // Use a more efficient navigation
    final result = await Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => const ProfilePage(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1.0, 0.0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
    if (result == true) {
      setState(() {}); // Refresh in case user updated profile
    }
  }

  Future<void> _handleLogout() async {
    // Show confirmation dialog with better performance
    bool? shouldLogout = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF202C33),
          title: const Text(
            'Logout',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'Are you sure you want to logout?',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(
                'No',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'Yes',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    // If user confirms logout
    if (shouldLogout == true) {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return const AlertDialog(
            backgroundColor: Color(0xFF202C33),
            content: Row(
              children: [
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF25D366)),
                ),
                SizedBox(width: 16),
                Text(
                  'Logging out...',
                  style: TextStyle(color: Colors.white),
                ),
              ],
            ),
          );
        },
      );

      try {
        await FirebaseAuth.instance.signOut();
        if (context.mounted) {
          Navigator.of(context).pop(); // Close loading dialog
          Navigator.of(context).pushAndRemoveUntil(
            PageRouteBuilder(
              pageBuilder: (context, animation, secondaryAnimation) => const AuthScreen(),
              transitionsBuilder: (context, animation, secondaryAnimation, child) {
                return FadeTransition(opacity: animation, child: child);
              },
              transitionDuration: const Duration(milliseconds: 300),
            ),
            (route) => false,
          );
        }
      } catch (e) {
        if (context.mounted) {
          Navigator.of(context).pop(); // Close loading dialog
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Logout failed: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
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
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    
    if (isMobile) {
      return _buildMobileLayout();
    }
    
    return _buildDesktopLayout();
  }
  
  PreferredSizeWidget? _buildMobileAppBar() {
    if (_selectedIndex == 0) { // Chats
      return AppBar(
        title: const Text('WhatsApp', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
        backgroundColor: Colors.black,
        elevation: 0,
        automaticallyImplyLeading: false, // No back button
        actions: [
          IconButton(icon: const Icon(Icons.camera_alt_outlined, color: Colors.white70), onPressed: () {}),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'settings') {
                 Navigator.of(context).push(
                   PageRouteBuilder(
                     pageBuilder: (context, animation, secondaryAnimation) => const SettingsPage(),
                     transitionsBuilder: (context, animation, secondaryAnimation, child) {
                       return SlideTransition(
                         position: Tween<Offset>(
                           begin: const Offset(1.0, 0.0),
                           end: Offset.zero,
                         ).animate(animation),
                         child: child,
                       );
                     },
                     transitionDuration: const Duration(milliseconds: 300),
                   ),
                 );
              } else if (value == 'logout') {
                _handleLogout();
              }
            },
            icon: const Icon(Icons.more_vert, color: Colors.white70),
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'settings',
                child: Text('Settings'),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Text('Logout'),
              ),
            ],
          ),
        ],
      );
    }
    // App bar for other tabs can be defined here
    return AppBar(
      title: Text(_pages[_selectedIndex].runtimeType.toString().replaceAll('Page', '')),
      backgroundColor: Colors.black,
      elevation: 0,
    );
  }

  Widget _buildMobileLayout() {
    return Scaffold(
      appBar: _buildMobileAppBar(),
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      floatingActionButton: _selectedIndex == 0
          ? FloatingActionButton(
              onPressed: () {
                Navigator.of(context).push(
                  PageRouteBuilder(
                    pageBuilder: (context, animation, secondaryAnimation) => const NewChatScreen(),
                    transitionsBuilder: (context, animation, secondaryAnimation, child) {
                      return SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(1.0, 0.0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      );
                    },
                    transitionDuration: const Duration(milliseconds: 300),
                  ),
                );
              },
              backgroundColor: const Color(0xFF00A884),
              child: const Icon(Icons.add_comment, color: Colors.white),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        onDestinationSelected: (int index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        indicatorColor: const Color(0xFF00A884),
        selectedIndex: _selectedIndex,
        backgroundColor: Colors.black,
        destinations: const <Widget>[
          NavigationDestination(
            selectedIcon: Icon(Icons.chat_bubble),
            icon: Icon(Icons.chat_bubble_outline),
            label: 'Chats',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.update),
            icon: Icon(Icons.update_outlined),
            label: 'Updates',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.groups),
            icon: Icon(Icons.groups_outlined),
            label: 'Communities',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.call),
            icon: Icon(Icons.call_outlined),
            label: 'Calls',
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return Scaffold(
      body: Row(
        children: [
          // Sidebar
          Container(
            width: 70,
            color: const Color(0xFF202C33),
            child: Column(
              children: [
                const SizedBox(height: 16),
                const CircleAvatar(
                  backgroundColor: Colors.green,
                  backgroundImage: AssetImage('assets/whatsapp.png'),
                ),
                const SizedBox(height: 24),
                IconButton(
                  icon: Icon(Icons.chat_bubble, color: _selectedIndex == 0 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 0),
                  tooltip: 'Chats',
                ),
                IconButton(
                  icon: Icon(Icons.update, color: _selectedIndex == 1 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 1),
                  tooltip: 'Updates',
                ),
                IconButton(
                  icon: Icon(Icons.groups, color: _selectedIndex == 2 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 2),
                  tooltip: 'Communities',
                ),
                IconButton(
                  icon: Icon(Icons.call, color: _selectedIndex == 3 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 3),
                  tooltip: 'Calls',
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.star, color: Colors.white),
                  onPressed: () {},
                  tooltip: 'Starred',
                ),
                IconButton(
                  icon: const Icon(Icons.settings, color: Colors.white),
                  onPressed: () {
                    Navigator.of(context).push(
                      PageRouteBuilder(
                        pageBuilder: (context, animation, secondaryAnimation) => const SettingsPage(),
                        transitionsBuilder: (context, animation, secondaryAnimation, child) {
                          return SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(1.0, 0.0),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          );
                        },
                        transitionDuration: const Duration(milliseconds: 300),
                      ),
                    );
                  },
                  tooltip: 'Settings',
                ),
                IconButton(
                  icon: const Icon(Icons.logout, color: Colors.white),
                  onPressed: _handleLogout,
                  tooltip: 'Logout',
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: IconButton(
                    icon: const Icon(Icons.account_circle, color: Colors.white70, size: 32),
                    onPressed: _openProfilePage,
                    tooltip: 'Profile',
                  ),
                ),
              ],
            ),
          ),
          // Main area for selected tab
          Expanded(
            child: _pages[_selectedIndex],
          ),
        ],
      ),
    );
  }
}

class UpdatesPage extends StatelessWidget {
  const UpdatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Updates (Status) Page',
        style: TextStyle(fontSize: 22, color: Colors.white70),
      ),
    );
  }
}

class CommunitiesPage extends StatelessWidget {
  const CommunitiesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Communities Page',
        style: TextStyle(fontSize: 22, color: Colors.white70),
      ),
    );
  }
}

class CallsPage extends StatelessWidget {
  const CallsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Calls Page',
        style: TextStyle(fontSize: 22, color: Colors.white70),
      ),
    );
  }
} 