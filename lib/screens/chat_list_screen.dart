import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'chat_detail_screen.dart';
import 'new_chat_screen.dart';
import 'package:flutter/services.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with SingleTickerProviderStateMixin {
  String _searchQuery = '';
  int _selectedTab = 0; // 0: All, 1: Unread, 2: Groups
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      setState(() {
        _selectedTab = _tabController.index;
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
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
    final currentUser = FirebaseAuth.instance.currentUser;
    return Container(
      color: Colors.black,
      child: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              onChanged: (value) => setState(() => _searchQuery = value.trim()),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Ask Meta AI or Search',
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                filled: true,
                fillColor: const Color(0xFF232D36),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          // Tabs
          TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFF25D366),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white54,
            tabs: const [
              Tab(text: 'All'),
              Tab(text: 'Unread'),
              Tab(text: 'Groups'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // All Chats
                _buildChatList(context, currentUser, filter: 'all'),
                // Unread Chats
                _buildChatList(context, currentUser, filter: 'unread'),
                // Groups
                _buildChatList(context, currentUser, filter: 'groups'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatList(BuildContext context, User? currentUser, {required String filter}) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('chats')
          .where('participants', arrayContains: currentUser?.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox.shrink();
        }
        final chats = snapshot.data?.docs ?? [];
        if (chats.isEmpty) {
          return const Center(child: Text('No chats yet', style: TextStyle(color: Colors.white70)));
        }
        return ListView.builder(
          itemCount: chats.length,
          itemBuilder: (context, index) {
            final chat = chats[index].data();
            final chatId = chats[index].id;
            final participants = List<String>.from(chat['participants'] ?? []);
            final otherUserId = participants.firstWhere((id) => id != currentUser?.uid, orElse: () => '');
            if (otherUserId == currentUser?.uid || otherUserId.isEmpty) return const SizedBox.shrink();
            // Filter for groups
            final isGroup = (participants.length > 2);
            if (filter == 'groups' && !isGroup) return const SizedBox.shrink();
            if (filter == 'all' && isGroup) return const SizedBox.shrink();
            return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              future: FirebaseFirestore.instance.collection('users').doc(otherUserId).get(),
              builder: (context, userSnapshot) {
                if (!userSnapshot.hasData || !userSnapshot.data!.exists) return const SizedBox.shrink();
                final user = userSnapshot.data!.data()!;
                final lastMessage = (chat['lastMessage'] ?? {}) as Map<String, dynamic>;
                final lastMsgText = lastMessage['text'] ?? '';
                final lastMsgTime = (lastMessage['timestamp'] as Timestamp?)?.toDate();
                final isRead = lastMessage['readBy'] != null && (lastMessage['readBy'] as List).contains(currentUser?.uid);
                // Unread count: count messages in subcollection where 'readBy' does not contain current user
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('chats')
                      .doc(chatId)
                      .collection('messages')
                      .where('readBy', whereNotIn: [currentUser?.uid])
                      .snapshots(),
                  builder: (context, msgSnapshot) {
                    int unreadCount = 0;
                    if (msgSnapshot.hasData) {
                      unreadCount = msgSnapshot.data!.docs
                          .where((doc) => (doc['senderId'] != currentUser?.uid))
                          .length;
                    }
                    // Search filter: by name or last message
                    if (_searchQuery.isNotEmpty &&
                        !(user['displayName']?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) &&
                        !(lastMsgText.toLowerCase().contains(_searchQuery.toLowerCase()))) {
                      return const SizedBox.shrink();
                    }
                    // Unread filter
                    if (filter == 'unread' && unreadCount == 0) return const SizedBox.shrink();
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      leading: user['photoURL'] != null && user['photoURL'].toString().isNotEmpty
                          ? CircleAvatar(backgroundImage: NetworkImage(user['photoURL']))
                          : CircleAvatar(child: Text(user['displayName'] != null ? user['displayName'][0] : '?')),
                      title: Text(
                        user['displayName'] ?? '',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Row(
                        children: [
                          if (lastMessage['senderId'] == currentUser?.uid)
                            _buildTicks(lastMessage, otherUserId),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              lastMsgText,
                              style: const TextStyle(color: Colors.white54),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (lastMsgTime != null)
                            Column(
                              children: [
                                Text(
                                  _formatTimeOrDate(lastMsgTime),
                                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                                ),
                                if (unreadCount > 0)
                                  Container(
                                    margin: const EdgeInsets.only(top: 4),
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF25D366),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      unreadCount.toString(),
                                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => ChatDetailScreen(
                              name: user['displayName'] ?? '',
                              avatar: user['photoURL'] ?? '',
                              messages: const [],
                              receiverId: user['uid'],
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

String _formatTimeOrDate(DateTime dateTime) {
  final now = DateTime.now();
  if (now.difference(dateTime).inDays == 0) {
    // Today: show time
    return "${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}";
  } else {
    // Not today: show date
    return "${dateTime.day.toString().padLeft(2, '0')}/${dateTime.month.toString().padLeft(2, '0')}";
  }
}

// Helper widget for ticks
Widget _buildTicks(Map<String, dynamic> lastMessage, String otherUserId) {
  final isRead = lastMessage['readBy'] != null && (lastMessage['readBy'] as List).contains(otherUserId);
  final isDelivered = lastMessage['deliveredTo'] != null && (lastMessage['deliveredTo'] as List).contains(otherUserId);
  if (isRead) {
    return const Icon(Icons.done_all, color: Colors.blue, size: 18);
  } else if (isDelivered) {
    return const Icon(Icons.done_all, color: Colors.white54, size: 18);
  } else {
    return const Icon(Icons.check, color: Colors.white54, size: 18);
  }
} 