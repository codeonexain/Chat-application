import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/chat_message.dart';
import '../../services/chat_api.dart';
import '../../state/chat_controller.dart';

/// Opens a view-once message once, then consumes it for the viewer.
class ViewOnceViewerScreen extends StatefulWidget {
  const ViewOnceViewerScreen({super.key, required this.message});

  final ChatMessage message;

  @override
  State<ViewOnceViewerScreen> createState() => _ViewOnceViewerScreenState();
}

class _ViewOnceViewerScreenState extends State<ViewOnceViewerScreen> {
  bool _loading = true;
  String? _status;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final res = await context.read<ChatApi>().openViewOnce(widget.message.id);
      _status = res['status'] as String? ?? 'opened';
      if (_status == 'opened' && mounted && !widget.message.mine) {
        // Server already hides for viewer; refresh local list after open.
        final chat = context.read<ChatController>();
        await chat.deleteForMe(widget.message.id);
      }
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.message.localMediaPath;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('View once'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.white70),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: path != null && File(path).existsSync()
                            ? InteractiveViewer(
                                child: Image.file(File(path), fit: BoxFit.contain),
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.visibility_outlined,
                                    size: 64,
                                    color: AppColors.signal,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _status == 'owner'
                                        ? 'You sent this view-once'
                                        : 'Opened · ephemeral',
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _status == 'opened'
                            ? 'This view is consumed. Closing returns to chat.'
                            : 'View-once status: $_status',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white54),
                      ),
                    ),
                  ],
                ),
    );
  }
}
