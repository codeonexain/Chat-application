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
      backgroundColor: const Color(0xFF0A0E21),
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              backgroundImage: widget.avatar.isNotEmpty
                  ? NetworkImage(widget.avatar)
                  : null,
              backgroundColor: Colors.grey[700],
              child: widget.avatar.isEmpty
                  ? const Icon(Icons.person, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'Online',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF202C33),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.video_call, color: Colors.white70),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.call, color: Colors.white70),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, color: Colors.white70),
            onPressed: () {
              showSearch(
                context: context,
                delegate: MessageSearchDelegate(messages),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Messages list
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final message = messages[index];
                final isMe = message['isMe'] ?? false;
                final text = message['text'] ?? '';
                final hasAudio = message.containsKey('audioPath');
                
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                    children: [
                      if (!isMe) ...[
                        CircleAvatar(
                          backgroundImage: widget.avatar.isNotEmpty
                              ? NetworkImage(widget.avatar)
                              : null,
                          backgroundColor: Colors.grey[700],
                          radius: 16,
                          child: widget.avatar.isEmpty
                              ? const Icon(Icons.person, color: Colors.white, size: 16)
                              : null,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            color: isMe ? const Color(0xFF00A884) : const Color(0xFF2A3942),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hasAudio) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.play_arrow, color: Colors.white),
                                      onPressed: () => _playVoiceMessage(message['audioPath']),
                                    ),
                                    const Text(
                                      'Voice message',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ],
                                ),
                              ] else ...[
                                Text(
                                  text,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                _formatTime(DateTime.now()),
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.7),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 8),
                        CircleAvatar(
                          backgroundColor: Colors.grey[700],
                          radius: 16,
                          child: const Icon(Icons.person, color: Colors.white, size: 16),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
          // Input area
          Container(
            padding: const EdgeInsets.all(16),
            color: const Color(0xFF202C33),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.emoji_emotions, color: Colors.white70),
                  onPressed: () {},
                ),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF2A3942),
                      borderRadius: BorderRadius.circular(25),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              hintText: 'Type a message',
                              hintStyle: TextStyle(color: Colors.white54),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            ),
                            onSubmitted: (_) => _sendMessage(),
                          ),
                        ),
                        if (_isRecording)
                          GestureDetector(
                            onTapUp: (_) => _stopRecording(),
                            onTapCancel: () => _stopRecording(),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              child: const Icon(
                                Icons.stop,
                                color: Colors.red,
                                size: 24,
                              ),
                            ),
                          )
                        else
                          GestureDetector(
                            onTapDown: (_) => _startRecording(),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              child: const Icon(
                                Icons.mic,
                                color: Colors.white70,
                                size: 24,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFF00A884),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: _sendMessage,
                  ),
                ),
              ],
            ),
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