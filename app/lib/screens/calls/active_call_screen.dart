import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../core/theme/app_colors.dart';
import '../../services/call_session.dart';

class ActiveCallScreen extends StatefulWidget {
  const ActiveCallScreen({
    super.key,
    required this.session,
    required this.title,
  });

  final CallSession session;
  final String title;

  @override
  State<ActiveCallScreen> createState() => _ActiveCallScreenState();
}

class _ActiveCallScreenState extends State<ActiveCallScreen> {
  final _localRenderer = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();
  String _state = 'connecting';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
    widget.session.onState = (s) {
      if (mounted) setState(() => _state = s);
    };
    widget.session.localStream.listen((stream) {
      if (stream != null) _localRenderer.srcObject = stream;
      if (mounted) setState(() {});
    });
    widget.session.remoteStream.listen((stream) {
      if (stream != null) _remoteRenderer.srcObject = stream;
      if (mounted) setState(() {});
    });
    if (widget.session.local != null) {
      _localRenderer.srcObject = widget.session.local;
    }
    if (widget.session.remote != null) {
      _remoteRenderer.srcObject = widget.session.remote;
    }
  }

  @override
  void dispose() {
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  Future<void> _hangup() async {
    await widget.session.hangup();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.session.kind == 'video';
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: SafeArea(
        child: Stack(
          children: [
            if (video)
              Positioned.fill(
                child: RTCVideoView(
                  _remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              )
            else
              const Center(
                child: Icon(Icons.call_rounded, size: 96, color: Colors.white54),
              ),
            if (video)
              Positioned(
                right: 16,
                top: 16,
                width: 110,
                height: 160,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: RTCVideoView(
                    _localRenderer,
                    mirror: true,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              ),
            Positioned(
              left: 24,
              right: 24,
              top: 24,
              child: Column(
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _state,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 48,
              child: Center(
                child: FloatingActionButton(
                  backgroundColor: Colors.redAccent,
                  onPressed: _hangup,
                  child: const Icon(Icons.call_end_rounded),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
