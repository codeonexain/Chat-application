import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'dart:io';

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
  late List<Map<String, dynamic>> messages;
  final TextEditingController _controller = TextEditingController();
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  String? _recordedFilePath;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    messages = List<Map<String, dynamic>>.from(widget.messages);
  }

  @override
  void dispose() {
    _controller.dispose();
    _audioRecorder.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        messages.add({'text': text, 'isMe': true});
        _controller.clear();
      });
      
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
        setState(() {
          messages.add({'text': '[Voice message sent]', 'isMe': true, 'audioPath': path});
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Voice message sent!'), backgroundColor: Colors.green),
          );
        }
      }
    }
  }

  void _playVoiceMessage(String audioPath) async {
    // For demo: open the file with the default player (not in-app playback)
    // In production, use an audio player package for in-app playback
    if (await File(audioPath).exists()) {
      // You can use just_audio or audioplayers for in-app playback
      // For now, just show a snackbar
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Audio file saved at: $audioPath')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final isMe = message['isMe'] ?? false;
                    final text = message['text'] ?? '';
                    final hasAudio = message.containsKey('audioPath');
                    // Example: Today separator (replace with your logic)
                    if (index == 5) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.grey[900]?.withOpacity(0.7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'Today',
                              style: TextStyle(color: Colors.white, fontSize: 13),
                            ),
                          ),
                        ),
                      );
                    }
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
                                      children: [
                                        Container(
                                          decoration: BoxDecoration(
                                            color: Colors.white.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.play_arrow, color: Colors.white, size: 28),
                                              const SizedBox(width: 8),
                                              Text(
                                                '0:12', // Placeholder duration
                                                style: const TextStyle(color: Colors.white, fontSize: 15),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _formatTime(DateTime.now()),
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
                                                _formatTime(DateTime.now()),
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
                ),
              ),
              // Input area
              Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                color: Colors.black,
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.emoji_emotions, color: Colors.white70),
                      onPressed: () {},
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
                                onChanged: (_) => setState(() {}),
                                onSubmitted: (_) => _sendMessage(),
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
                    Container(
                      decoration: const BoxDecoration(
                        color: Color(0xFF005CFF),
                        shape: BoxShape.circle,
                      ),
                      child: _controller.text.trim().isNotEmpty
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
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    // Format time as HH:mm (24-hour)
    return "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}";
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