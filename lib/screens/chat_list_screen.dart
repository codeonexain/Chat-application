import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'chat_detail_screen.dart';
import 'new_chat_screen.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF202C33),
        elevation: 0,
        title: const Text('Chats', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('chats')
            .where('participants', arrayContains: currentUser?.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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
              return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: FirebaseFirestore.instance.collection('users').doc(otherUserId).get(),
                builder: (context, userSnapshot) {
                  if (!userSnapshot.hasData || !userSnapshot.data!.exists) return const SizedBox.shrink();
                  final user = userSnapshot.data!.data()!;
                  final lastMessage = (chat['lastMessage'] ?? {}) as Map<String, dynamic>;
                  final lastMsgText = lastMessage['text'] ?? '';
                  final lastMsgTime = (lastMessage['timestamp'] as Timestamp?)?.toDate();
                  final isRead = lastMessage['readBy'] != null && (lastMessage['readBy'] as List).contains(currentUser?.uid);
                  final unreadCount = (chat['unreadCount'] ?? 0) as int;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: user['photoURL'] != null && user['photoURL'].toString().isNotEmpty
                        ? CircleAvatar(backgroundImage: NetworkImage(user['photoURL']))
                        : CircleAvatar(child: Text(user['displayName'] != null ? user['displayName'][0] : '?')),
                    title: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            user['displayName'] ?? '',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (lastMsgTime != null)
                          Text(
                            _formatTimeOrDate(lastMsgTime),
                            style: const TextStyle(color: Colors.white54, fontSize: 12),
                          ),
                      ],
                    ),
                    subtitle: Row(
                      children: [
                        // Ticks
                        if (lastMessage['senderId'] == currentUser?.uid)
                          _buildTicks(lastMessage, otherUserId),
                        const SizedBox(width: 2),
                        // Last message preview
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
                        if (lastMsgTime != null) const SizedBox(height: 2),
                        // Unread badge
                        if (unreadCount > 0)
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF25D366),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              unreadCount.toString(),
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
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
      ),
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