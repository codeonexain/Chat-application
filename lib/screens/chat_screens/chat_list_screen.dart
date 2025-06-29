import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'chat_detail_screen.dart';
import 'new_chat_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final List<Map<String, dynamic>> chats = [
    {
      'avatar': 'https://randomuser.me/api/portraits/men/1.jpg',
      'name': 'Shahzaib Khan',
      'time': '10:08 PM',
      'message': 'See you at the meeting!',
      'unread': 1,
      'muted': false,
      'uid': 'user1',
      'messages': [
        {'text': 'Hi!', 'isMe': false},
        {'text': 'See you at the meeting!', 'isMe': false},
      ],
    },
    {
      'avatar': 'https://randomuser.me/api/portraits/women/2.jpg',
      'name': 'Ali Raza',
      'time': '9:52 PM',
      'message': 'Thanks!',
      'unread': 0,
      'muted': true,
      'uid': 'user2',
      'messages': [
        {'text': 'Can you send the file?', 'isMe': true},
        {'text': 'Thanks!', 'isMe': false},
      ],
    },
    {
      'avatar': '',
      'name': 'Family Group',
      'time': '9:51 PM',
      'message': 'Dinner at 8?',
      'unread': 2,
      'muted': false,
      'uid': 'group1',
      'messages': [
        {'text': 'Dinner at 8?', 'isMe': false},
      ],
    },
    {
      'avatar': '',
      'name': 'Work',
      'time': '9:42 PM',
      'message': 'Project deadline extended.',
      'unread': 0,
      'muted': true,
      'uid': 'group2',
      'messages': [
        {'text': 'Project deadline extended.', 'isMe': false},
      ],
    },
  ];

  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _isLoadingSearch = false;
  String _activeFilter = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _searchUsers(String query) async {
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _isLoadingSearch = true;
    });

    try {
      // Get current user
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        setState(() {
          _isLoadingSearch = false;
          _searchResults = [];
        });
        return;
      }

      // Search for real Firebase users in Firestore
      List<Map<String, dynamic>> results = [];
      
      // Query Firestore for users
      final querySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('uid', isNotEqualTo: currentUser.uid) // Exclude current user
          .get();

      // Filter users based on search query
      for (var doc in querySnapshot.docs) {
        final userData = doc.data();
        final displayName = userData['displayName'] as String? ?? '';
        final email = userData['email'] as String? ?? '';
        
        if (displayName.toLowerCase().contains(query.toLowerCase()) ||
            email.toLowerCase().contains(query.toLowerCase())) {
          results.add({
            'uid': userData['uid'],
            'email': email,
            'displayName': displayName,
            'photoURL': userData['photoURL'] as String? ?? '',
          });
        }
      }

      setState(() {
        _searchResults = results;
        _isLoadingSearch = false;
      });
    } catch (e) {
      print('Search error: $e');
      setState(() {
        _isLoadingSearch = false;
        _searchResults = [];
      });
      
      // Show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Search failed: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _startChatWithUser(Map<String, dynamic> user) {
    final displayName = user['displayName'] as String? ?? 'Unknown User';
    final email = user['email'] as String? ?? '';
    final photoURL = user['photoURL'] as String? ?? '';
    
    // Check if chat already exists
    final existingChat = chats.where((chat) => 
        chat['name'] == displayName || 
        chat['email'] == email).toList();
    
    if (existingChat.isNotEmpty) {
      // Navigate to existing chat
      Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => ChatDetailScreen(
            name: existingChat.first['name'],
            avatar: existingChat.first['avatar'] ?? '',
            messages: List<Map<String, dynamic>>.from(existingChat.first['messages']),
            receiverId: existingChat.first['uid'],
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
    } else {
      // Create new chat
      final newChat = {
        'name': displayName,
        'email': email,
        'avatar': photoURL,
        'time': 'Now',
        'message': 'Start a new conversation',
        'unread': 0,
        'muted': false,
        'messages': [],
      };
      
      // Add to chats list
      setState(() {
        chats.insert(0, newChat);
      });
      
      // Navigate to new chat
      Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => ChatDetailScreen(
            name: displayName,
            avatar: photoURL,
            messages: [],
            receiverId: 'newChat',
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
    
    // Clear search
    setState(() {
      _searchResults = [];
      _isSearching = false;
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    return isMobile ? _buildMobileChatView() : _buildDesktopChatView();
  }
  
  Widget _buildDesktopChatView() {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          color: const Color(0xFF202C33),
          child: Row(
            children: [
              const Text(
                'Chats',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.edit, color: Colors.white70),
                onPressed: () {},
                tooltip: 'New Chat',
              ),
              IconButton(
                icon: const Icon(Icons.filter_list, color: Colors.white70),
                onPressed: () {},
                tooltip: 'Filter',
              ),
            ],
          ),
        ),
        // Search bar
        Container(
          color: const Color(0xFF202C33),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: Colors.white),
            onChanged: _searchUsers,
            decoration: InputDecoration(
              hintText: 'Search or start new chat',
              hintStyle: const TextStyle(color: Colors.white54),
              prefixIcon: const Icon(Icons.search, color: Colors.white54),
              suffixIcon: _isSearching
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: Colors.white54),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _searchResults = [];
                          _isSearching = false;
                        });
                      },
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFF2A3942),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        // Search results or chat list
        Expanded(
          child: _isSearching
              ? _buildSearchResults()
              : _buildChatList(),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label) {
    final bool isSelected = _activeFilter == label;
    return ChoiceChip(
      label: Text(label, style: TextStyle(color: isSelected ? Colors.white : Colors.white70, fontWeight: FontWeight.bold)),
      selected: isSelected,
      onSelected: (bool selected) {
        if (selected) {
          setState(() {
            _activeFilter = label;
          });
        }
      },
      backgroundColor: const Color(0xFF2A3942),
      selectedColor: const Color(0xFF00A884),
      shape: const StadiumBorder(),
      showCheckmark: false,
    );
  }

  Widget _buildMobileChatView() {
    return Container(
      color: const Color(0xFF0A0E21),
      child: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              onChanged: _searchUsers,
              decoration: InputDecoration(
                hintText: 'Ask Meta AI or Search',
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.0),
                  child: Icon(Icons.search, color: Colors.white54),
                ),
                filled: true,
                fillColor: const Color(0xFF2A3942),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          // Filter chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                _buildFilterChip('All'),
                const SizedBox(width: 8),
                _buildFilterChip('Unread'),
                const SizedBox(width: 8),
                _buildFilterChip('Groups'),
              ],
            ),
          ),
          // List
          Expanded(
            child: _isSearching
                ? _buildSearchResults()
                : _buildChatList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_isLoadingSearch) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF25D366)),
            ),
            SizedBox(height: 16),
            Text(
              'Searching for users...',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              color: Colors.white.withOpacity(0.5),
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              'No users found',
              style: TextStyle(
                color: Colors.white.withOpacity(0.7),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Try searching with a different name or email',
              style: TextStyle(
                color: Colors.white.withOpacity(0.5),
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: _searchResults.length,
      itemBuilder: (context, index) {
        final user = _searchResults[index];
        final displayName = user['displayName'] as String? ?? 'Unknown User';
        final email = user['email'] as String? ?? '';
        final photoURL = user['photoURL'] as String? ?? '';
        
        return Container(
          color: Colors.transparent,
          child: ListTile(
            leading: CircleAvatar(
              backgroundImage: photoURL.isNotEmpty
                  ? NetworkImage(photoURL)
                  : null,
              backgroundColor: Colors.grey[700],
              child: photoURL.isEmpty
                  ? const Icon(Icons.person, color: Colors.white)
                  : null,
            ),
            title: Text(
              displayName,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Text(
              email,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF25D366),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'Chat',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            onTap: () => _startChatWithUser(user),
          ),
        );
      },
    );
  }

  Widget _buildChatList() {
    return ListView.builder(
      itemCount: chats.length,
      // Add physics for better scrolling performance
      physics: const BouncingScrollPhysics(),
      // Add cacheExtent for better performance
      cacheExtent: 1000,
      itemBuilder: (context, index) {
        final chat = chats[index];
        return chatTile(
          avatar: chat['avatar'],
          name: chat['name'],
          time: chat['time'],
          message: chat['message'],
          unread: chat['unread'],
          muted: chat['muted'],
          onTap: () {
            Navigator.of(context).push(
              PageRouteBuilder(
                pageBuilder: (context, animation, secondaryAnimation) => ChatDetailScreen(
                  name: chat['name'],
                  avatar: chat['avatar'],
                  messages: List<Map<String, dynamic>>.from(chat['messages']),
                  receiverId: chat['uid'],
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
          },
        );
      },
    );
  }

  Widget chatTile({
    required String avatar,
    required String name,
    required String time,
    required String message,
    int unread = 0,
    bool muted = false,
    required VoidCallback onTap,
  }) {
    final Color timeColor = unread > 0 ? const Color(0xFF00A884) : Colors.white54;

    return Container(
      color: Colors.transparent,
      child: ListTile(
        leading: avatar.isNotEmpty
            ? CircleAvatar(
                backgroundImage: NetworkImage(avatar),
                radius: 24,
              )
            : CircleAvatar(
                backgroundColor: Colors.grey[700],
                radius: 24,
                child: const Icon(Icons.person, color: Colors.white),
              ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              time,
              style: TextStyle(
                color: timeColor,
                fontSize: 12,
                fontWeight: unread > 0 ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
        subtitle: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (muted)
              const Padding(
                padding: EdgeInsets.only(left: 4.0),
                child: Icon(Icons.volume_off, color: Colors.white38, size: 16),
              ),
            if (unread > 0)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  unread.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
} 