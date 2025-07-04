import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:just_audio/just_audio.dart';

class ChatDetailScreen extends StatefulWidget {
  final String name;
  final String avatar;
  final List<Map<String, dynamic>> messages;
  final String receiverId;
  
  const ChatDetailScreen({
    super.key, 
    required this.name, 
    required this.avatar, 
    required this.messages, 
    required this.receiverId
  });

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  String get currentUserId => FirebaseAuth.instance.currentUser?.uid ?? '';
  String get chatId {
    final ids = [currentUserId, widget.receiverId]..sort();
    return ids.join('_');
  }
  final TextEditingController _controller = TextEditingController();
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  String? _recordedFilePath;
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<bool> _inputNotEmpty = ValueNotifier(false);
  bool _showEmojiPicker = false;
  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _currentlyPlayingPath;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _markMessagesAsRead();
    _controller.addListener(() {
      _inputNotEmpty.value = _controller.text.trim().isNotEmpty;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _audioRecorder.dispose();
    _scrollController.dispose();
    _inputNotEmpty.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      final chatRef = FirebaseFirestore.instance.collection('chats').doc(chatId);
      final messageData = {
        'text': text,
        'senderId': currentUserId,
        'timestamp': FieldValue.serverTimestamp(),
        'type': 'text',
        'readBy': [currentUserId],
      };
      // Ensure chat document exists and update lastMessage
      await chatRef.set({
        'participants': [currentUserId, widget.receiverId],
        'lastMessage': messageData,
      }, SetOptions(merge: true));
      // Add message to messages subcollection
      await chatRef.collection('messages').add(messageData);
      _controller.clear();
      // Scroll to bottom after sending message
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> get _messageStream =>
      FirebaseFirestore.instance
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .orderBy('timestamp', descending: false)
          .snapshots();

  Future<void> _startRecording() async {
    if (await _audioRecorder.hasPermission()) {
      final directory = await Directory.systemTemp.createTemp();
      final filePath = '${directory.path}/voice_message_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _audioRecorder.start(const RecordConfig(), path: filePath);
      setState(() {
        _isRecording = true;
        _recordedFilePath = filePath;
      });
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission denied'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _stopRecording() async {
    if (_isRecording) {
      final path = await _audioRecorder.stop();
      setState(() {
        _isRecording = false;
      });
      if (path != null) {
        // Get duration using just_audio
        final player = AudioPlayer();
        try {
          await player.setFilePath(path);
          final duration = player.duration ?? Duration.zero;
          String formattedDuration = _formatDuration(duration);
          final chatRef = FirebaseFirestore.instance.collection('chats').doc(chatId);
          final messageData = {
            'text': '[Voice message sent]',
            'senderId': currentUserId,
            'timestamp': FieldValue.serverTimestamp(),
            'type': 'audio',
            'audioPath': path,
            'duration': formattedDuration,
            'readBy': [currentUserId],
          };
          // Ensure chat document exists and update lastMessage
          await chatRef.set({
            'participants': [currentUserId, widget.receiverId],
            'lastMessage': messageData,
          }, SetOptions(merge: true));
          // Add message to messages subcollection
          await chatRef.collection('messages').add(messageData);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Voice message sent!'), backgroundColor: Colors.green),
            );
          }
        } finally {
          await player.dispose();
        }
      }
    }
  }

  void _playVoiceMessage(String audioPath) async {
    if (_currentlyPlayingPath == audioPath && _isPlaying) {
      await _audioPlayer.pause();
      setState(() {
        _isPlaying = false;
      });
      return;
    }
    try {
      await _audioPlayer.setFilePath(audioPath);
      await _audioPlayer.play();
      setState(() {
        _currentlyPlayingPath = audioPath;
        _isPlaying = true;
      });
      _audioPlayer.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          setState(() {
            _isPlaying = false;
            _currentlyPlayingPath = null;
          });
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to play audio: $e')),
        );
      }
    }
  }

  Future<void> _markMessagesAsRead() async {
    final query = await FirebaseFirestore.instance
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .where('senderId', isNotEqualTo: currentUserId)
        .get();
    for (final doc in query.docs) {
      final readBy = List.from(doc['readBy'] ?? []);
      if (!readBy.contains(currentUserId)) {
        await doc.reference.update({
          'readBy': FieldValue.arrayUnion([currentUserId])
        });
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
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          elevation: 0,
          titleSpacing: 0,
          title: Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.blueGrey[800],
                child: widget.avatar.isNotEmpty
                    ? ClipOval(child: Image.network(widget.avatar, fit: BoxFit.cover, width: 36, height: 36))
                    : Text(
                        widget.name.isNotEmpty ? widget.name.trim().split(' ').map((e) => e[0]).take(2).join().toUpperCase() : '',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
              ),
              const SizedBox(width: 8),
              Text(
                widget.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.call, color: Colors.white),
              onPressed: () {},
            ),
            IconButton(
              icon: const Icon(Icons.videocam, color: Colors.white),
              onPressed: () {},
            ),
            IconButton(
              icon: const Icon(Icons.more_vert, color: Colors.white),
              onPressed: () {},
            ),
          ],
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/background.jpeg',
                fit: BoxFit.cover,
              ),
            ),
            Column(
              children: [
                // Example: Day/Date separator (replace with your logic)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.grey[900]?.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Thursday',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _messageStream,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const SizedBox.shrink();
                      }
                      final docs = snapshot.data?.docs ?? [];
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_scrollController.hasClients) {
                          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
                        }
                      });
                      return ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 80),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final message = docs[index].data();
                          final isMe = message['senderId'] == currentUserId;
                          final text = message['text'] ?? '';
                          final type = message['type'] ?? 'text';
                          final hasAudio = type == 'audio';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Flexible(
                                  child: Container(
                                    margin: isMe
                                        ? const EdgeInsets.only(left: 40)
                                        : const EdgeInsets.only(right: 40),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: isMe
                                          ? const Color(0xFF005CFF)
                                          : const Color(0xFF232D36),
                                      borderRadius: BorderRadius.only(
                                        topLeft: const Radius.circular(18),
                                        topRight: const Radius.circular(18),
                                        bottomLeft: Radius.circular(isMe ? 18 : 0),
                                        bottomRight: Radius.circular(isMe ? 0 : 18),
                                      ),
                                    ),
                                    child: hasAudio
                                        ? Row(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment: CrossAxisAlignment.center,
                                            children: [
                                              // Play/Pause button
                                              GestureDetector(
                                                onTap: () {
                                                  _playVoiceMessage(message['audioPath'] ?? '');
                                                },
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  padding: const EdgeInsets.all(6),
                                                  child: (_currentlyPlayingPath == message['audioPath'] && _isPlaying)
                                                      ? Icon(Icons.pause, color: Color(0xFF005CFF), size: 24)
                                                      : Icon(Icons.play_arrow, color: Color(0xFF005CFF), size: 24),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              // Waveform (placeholder)
                                              Container(
                                                width: 80,
                                                height: 28,
                                                alignment: Alignment.center,
                                                child: CustomPaint(
                                                  size: const Size(80, 28),
                                                  painter: _WaveformPainter(),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              // Duration
                                              Text(
                                                message['duration'] ?? '0:12',
                                                style: const TextStyle(color: Colors.white, fontSize: 15),
                                              ),
                                              const SizedBox(width: 8),
                                              // Time and avatar
                                              Column(
                                                crossAxisAlignment: CrossAxisAlignment.end,
                                                children: [
                                                  Text(
                                                    _formatTime((message['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now()),
                                                    style: TextStyle(
                                                      color: Colors.white.withOpacity(0.7),
                                                      fontSize: 11,
                                                    ),
                                                  ),
                                                  if (!isMe)
                                                    Padding(
                                                      padding: const EdgeInsets.only(top: 2.0),
                                                      child: CircleAvatar(
                                                        radius: 10,
                                                        backgroundImage: widget.avatar.isNotEmpty ? NetworkImage(widget.avatar) : null,
                                                        backgroundColor: Colors.blueGrey[800],
                                                        child: widget.avatar.isEmpty
                                                            ? Text(
                                                                widget.name.isNotEmpty ? widget.name.trim().split(' ').map((e) => e[0]).take(2).join().toUpperCase() : '',
                                                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10),
                                                              )
                                                            : null,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              if (isMe) ...[
                                                const SizedBox(width: 2),
                                                const Icon(Icons.done_all, size: 14, color: Colors.white70),
                                              ],
                                            ],
                                          )
                                        : Stack(
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.only(right: 60),
                                                child: Text(
                                                  text,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                bottom: 0,
                                                right: 0,
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      _formatTime((message['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now()),
                                                      style: TextStyle(
                                                        color: Colors.white.withOpacity(0.7),
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                    if (isMe) ...[
                                                      const SizedBox(width: 2),
                                                      const Icon(Icons.done_all, size: 14, color: Colors.white70),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
            // Add a SizedBox to reserve space for the emoji picker when visible
            if (_showEmojiPicker)
              const SizedBox(height: 300),
            // Input area and emoji picker overlay
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                    color: Colors.black,
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.emoji_emotions, color: Colors.white70),
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _showEmojiPicker = !_showEmojiPicker;
                            });
                          },
                        ),
                        SizedBox(width: 2),
                        Expanded(
                          flex: 12,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF232D36),
                              borderRadius: BorderRadius.circular(25),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _controller,
                                    style: const TextStyle(color: Colors.white),
                                    minLines: 1,
                                    maxLines: 5,
                                    decoration: const InputDecoration(
                                      hintText: 'Message',
                                      hintStyle: TextStyle(color: Colors.white54),
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    ),
                                    onSubmitted: (_) => _sendMessage(),
                                    onTap: () {
                                      if (_showEmojiPicker) {
                                        setState(() {
                                          _showEmojiPicker = false;
                                        });
                                      }
                                    },
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.attach_file, color: Colors.white70, size: 22),
                                  onPressed: () {},
                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                  constraints: const BoxConstraints(),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.camera_alt, color: Colors.white70, size: 22),
                                  onPressed: () {},
                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                  constraints: const BoxConstraints(),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: 2),
                        ValueListenableBuilder<bool>(
                          valueListenable: _inputNotEmpty,
                          builder: (context, inputNotEmpty, child) {
                            return Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFF005CFF),
                                shape: BoxShape.circle,
                              ),
                              child: inputNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.send, color: Colors.white),
                                      onPressed: _sendMessage,
                                    )
                                  : _isRecording
                                      ? IconButton(
                                          icon: const Icon(Icons.stop, color: Colors.red),
                                          onPressed: _stopRecording,
                                        )
                                      : IconButton(
                                          icon: const Icon(Icons.mic, color: Colors.white),
                                          onPressed: _startRecording,
                                        ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  // Emoji picker overlay
                  if (_showEmojiPicker)
                    SizedBox(
                      height: 300,
                      child: EmojiPicker(
                        onEmojiSelected: (category, emoji) {
                          _controller.text += emoji.emoji;
                          _controller.selection = TextSelection.fromPosition(
                            TextPosition(offset: _controller.text.length),
                          );
                        },
                        config: const Config(
                          columns: 7,
                          emojiSizeMax: 32,
                          verticalSpacing: 0,
                          horizontalSpacing: 0,
                          gridPadding: EdgeInsets.zero,
                          initCategory: Category.SMILEYS,
                          bgColor: Color(0xFF232D36),
                          indicatorColor: Color(0xFF25D366),
                          iconColor: Colors.white54,
                          iconColorSelected: Color(0xFF25D366),
                          backspaceColor: Colors.white54,
                          skinToneDialogBgColor: Colors.white,
                          skinToneIndicatorColor: Colors.grey,
                          enableSkinTones: true,
                          recentTabBehavior: RecentTabBehavior.RECENT,
                          recentsLimit: 28,
                          noRecents: Text('No Recents', style: TextStyle(fontSize: 20, color: Colors.white54)),
                          loadingIndicator: SizedBox.shrink(),
                          tabIndicatorAnimDuration: kTabScrollDuration,
                          categoryIcons: CategoryIcons(),
                          buttonMode: ButtonMode.MATERIAL,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    // Format time as HH:mm (24-hour)
    return "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}";
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes}:${seconds.toString().padLeft(2, '0')}';
  }
}

class MessageSearchDelegate extends SearchDelegate<String> {
  final List<Map<String, dynamic>> messages;

  MessageSearchDelegate(this.messages);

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
    if (query.isEmpty) {
      return const Center(
        child: Text('Type to search messages'),
      );
    }

    final filteredMessages = messages.where((message) {
      if (message.containsKey('audioPath')) {
        return false; // Skip voice messages in text search
      }
      final text = message['text']?.toLowerCase() ?? '';
      return text.contains(query.toLowerCase());
    }).toList();

    if (filteredMessages.isEmpty) {
      return const Center(
        child: Text('No messages found'),
      );
    }

    return ListView.builder(
      itemCount: filteredMessages.length,
      itemBuilder: (context, index) {
        final message = filteredMessages[index];
        return ListTile(
          leading: Icon(
            message['isMe'] ? Icons.person : Icons.person_outline,
            color: message['isMe'] ? Colors.green : Colors.grey,
          ),
          title: Text(
            message['text'],
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: message['isMe'] ? Colors.green : Colors.black,
            ),
          ),
          subtitle: Text(
            message['isMe'] ? 'You' : 'Other',
            style: TextStyle(
              color: message['isMe'] ? Colors.green : Colors.grey,
            ),
          ),
          onTap: () {
            // You could scroll to this message in the chat
            close(context, message['text']);
          },
        );
      },
    );
  }
}

// Add this at the end of the file for testing
class EmojiTestScreen extends StatelessWidget {
  const EmojiTestScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emoji Picker Test')),
      body: Center(
        child: SizedBox(
          height: 350,
          child: EmojiPicker(
            onEmojiSelected: (category, emoji) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Selected: ${emoji.emoji}')),
              );
            },
            config: const Config(
              columns: 7,
              emojiSizeMax: 32,
              verticalSpacing: 0,
              horizontalSpacing: 0,
              gridPadding: EdgeInsets.zero,
              initCategory: Category.SMILEYS,
              bgColor: Color(0xFF232D36),
              indicatorColor: Color(0xFF25D366),
              iconColor: Colors.white54,
              iconColorSelected: Color(0xFF25D366),
              backspaceColor: Colors.white54,
              skinToneDialogBgColor: Colors.white,
              skinToneIndicatorColor: Colors.grey,
              enableSkinTones: true,
              recentTabBehavior: RecentTabBehavior.RECENT,
              recentsLimit: 28,
              noRecents: Text('No Recents', style: TextStyle(fontSize: 20, color: Colors.white54)),
              loadingIndicator: SizedBox.shrink(),
              tabIndicatorAnimDuration: kTabScrollDuration,
              categoryIcons: CategoryIcons(),
              buttonMode: ButtonMode.MATERIAL,
            ),
          ),
        ),
      ),
    );
  }
}

// Simple waveform painter for placeholder
class _WaveformPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.7)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final heights = [10.0, 18.0, 14.0, 22.0, 12.0, 20.0, 16.0, 22.0, 10.0, 18.0, 14.0, 22.0];
    final barWidth = size.width / heights.length;
    for (int i = 0; i < heights.length; i++) {
      final x = i * barWidth + barWidth / 2;
      final y1 = size.height / 2 - heights[i] / 2;
      final y2 = size.height / 2 + heights[i] / 2;
      canvas.drawLine(Offset(x, y1), Offset(x, y2), paint);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
} 