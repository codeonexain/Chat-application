import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'chat_detail_screen.dart';
import 'package:flutter/services.dart';

// Screen to show all users to start a new chat
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  List<Map<String, dynamic>> _allUsers = [];
  List<Map<String, dynamic>> _foundUsers = [];
  bool _isLoading = true;
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchUsers();
    _searchController.addListener(_filterUsers);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterUsers);
    _searchController.dispose();
    super.dispose();
  }

  void _filterUsers() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _foundUsers = _allUsers.where((user) {
        final name = user['displayName']?.toLowerCase() ?? '';
        final about = user['about']?.toLowerCase() ?? '';
        return name.contains(query) || about.contains(query);
      }).toList();
    });
  }

  Future<void> _fetchUsers() async {
    try {
      final querySnapshot = await FirebaseFirestore.instance.collection('users').get();
      
      final usersData = querySnapshot.docs
          .map((doc) => doc.data())
          .where((userData) => userData['uid'] != _currentUserId)
          .toList();

      if (mounted) {
        setState(() {
          _allUsers = usersData;
          _foundUsers = usersData;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load users: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _startChatWithUser(Map<String, dynamic> user) {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => ChatDetailScreen(
          name: user['displayName'] ?? 'Unknown',
          avatar: user['photoURL'] ?? '',
          messages: const [],
          receiverId: user['uid'],
        ),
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
        title: const Text('Select contact'),
        backgroundColor: const Color(0xFF202C33),
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white70),
            onPressed: () {
              // Show search bar
              showSearch(
                context: context,
                delegate: UserSearchDelegate(_allUsers, _startChatWithUser),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _foundUsers.length,
              // Add physics for better scrolling performance
              physics: const BouncingScrollPhysics(),
              // Add cacheExtent for better performance
              cacheExtent: 1000,
              itemBuilder: (context, index) {
                final user = _foundUsers[index];
                final photoURL = user['photoURL'] as String? ?? '';
                return ListTile(
                  leading: CircleAvatar(
                    backgroundImage: photoURL.isNotEmpty ? NetworkImage(photoURL) : null,
                    backgroundColor: Colors.grey[700],
                    child: photoURL.isEmpty ? const Icon(Icons.person, color: Colors.white) : null,
                  ),
                  title: Text(user['displayName'] ?? 'No Name', style: const TextStyle(color: Colors.white)),
                  subtitle: Text(user['about'] ?? 'No status', style: const TextStyle(color: Colors.white70)),
                  onTap: () => _startChatWithUser(user),
                );
              },
            ),
    );
  }
}

class UserSearchDelegate extends SearchDelegate<String> {
  final List<Map<String, dynamic>> users;
  final Function(Map<String, dynamic>) onUserSelected;

  UserSearchDelegate(this.users, this.onUserSelected);

  @override
  List<Widget> buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () {
          query = '';
        },
      ),
    ];
  }

  @override
  Widget buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        close(context, '');
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults();
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _buildSearchResults();
  }

  Widget _buildSearchResults() {
    final filteredUsers = users.where((user) {
      final name = user['displayName']?.toLowerCase() ?? '';
      final about = user['about']?.toLowerCase() ?? '';
      return name.contains(query.toLowerCase()) || about.contains(query.toLowerCase());
    }).toList();

    return ListView.builder(
      itemCount: filteredUsers.length,
      itemBuilder: (context, index) {
        final user = filteredUsers[index];
        final photoURL = user['photoURL'] as String? ?? '';
        return ListTile(
          leading: CircleAvatar(
            backgroundImage: photoURL.isNotEmpty ? NetworkImage(photoURL) : null,
            backgroundColor: Colors.grey[700],
            child: photoURL.isEmpty ? const Icon(Icons.person, color: Colors.white) : null,
          ),
          title: Text(user['displayName'] ?? 'No Name'),
          subtitle: Text(user['about'] ?? 'No status'),
          onTap: () {
            onUserSelected(user);
            close(context, '');
          },
        );
      },
    );
  }
} 