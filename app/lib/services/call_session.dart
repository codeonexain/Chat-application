import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'chat_api.dart';

/// WebRTC session wired to Relay call signaling (SDP + trickle ICE).
class CallSession {
  CallSession({
    required ChatApi api,
    required this.callId,
    required this.kind,
    required this.isCaller,
    this.onState,
  }) : _api = api;

  final ChatApi _api;
  String callId;
  final String kind;
  final bool isCaller;
  void Function(String)? onState;

  void bindCallId(String id) => callId = id;

  RTCPeerConnection? _pc;
  MediaStream? _local;
  MediaStream? _remote;
  final _remoteCtrl = StreamController<MediaStream?>.broadcast();
  final _localCtrl = StreamController<MediaStream?>.broadcast();
  bool _disposed = false;

  Stream<MediaStream?> get remoteStream => _remoteCtrl.stream;
  Stream<MediaStream?> get localStream => _localCtrl.stream;
  MediaStream? get local => _local;
  MediaStream? get remote => _remote;

  /// Caller: create local media + offer SDP (does not hit the API).
  Future<String> prepareOffer({
    List<Map<String, dynamic>> iceServers = const [],
  }) async {
    await _ensurePeer(iceServers);
    await _attachLocal();
    final offer = await _pc!.createOffer(_offerConstraints());
    await _pc!.setLocalDescription(offer);
    return jsonEncode({'type': offer.type, 'sdp': offer.sdp});
  }

  /// Callee: apply remote offer, answer, POST accepted + sdp_answer.
  Future<void> acceptIncoming({
    required String sdpOfferRaw,
    List<Map<String, dynamic>> iceServers = const [],
  }) async {
    await _ensurePeer(iceServers);
    await _attachLocal();
    final offerMap = _decodeSdp(sdpOfferRaw);
    await _pc!.setRemoteDescription(
      RTCSessionDescription(
        offerMap['sdp'] as String?,
        offerMap['type'] as String? ?? 'offer',
      ),
    );
    final answer = await _pc!.createAnswer(_offerConstraints());
    await _pc!.setLocalDescription(answer);
    await _api.updateCall(
      callId,
      status: 'accepted',
      sdpAnswer: jsonEncode({'type': answer.type, 'sdp': answer.sdp}),
    );
    onState?.call('accepted');
  }

  Future<void> applyRemoteAnswer(String sdpAnswerRaw) async {
    final pc = _pc;
    if (pc == null || sdpAnswerRaw.isEmpty) return;
    final map = _decodeSdp(sdpAnswerRaw);
    await pc.setRemoteDescription(
      RTCSessionDescription(
        map['sdp'] as String?,
        map['type'] as String? ?? 'answer',
      ),
    );
    onState?.call('connected');
  }

  Future<void> addIceCandidate(String candidateRaw) async {
    final pc = _pc;
    if (pc == null || candidateRaw.isEmpty) return;
    try {
      final map = jsonDecode(candidateRaw) as Map<String, dynamic>;
      await pc.addCandidate(RTCIceCandidate(
        map['candidate'] as String?,
        map['sdpMid'] as String?,
        map['sdpMLineIndex'] as int?,
      ));
    } catch (e) {
      debugPrint('ice add failed: $e');
    }
  }

  Future<void> hangup() async {
    try {
      await _api.updateCall(callId, status: 'ended');
    } catch (_) {}
    await dispose();
  }

  Map<String, dynamic> _offerConstraints() => {
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': kind == 'video',
      };

  Future<void> _ensurePeer(List<Map<String, dynamic>> iceServers) async {
    if (_pc != null) return;
    final config = {
      'iceServers': iceServers.isEmpty
          ? [
              {
                'urls': [
                  'stun:stun.l.google.com:19302',
                  'stun:stun1.l.google.com:19302',
                ],
              },
            ]
          : iceServers.map((s) {
              final urls = s['urls'];
              return {
                'urls': urls is List ? urls : [urls],
                if (s['username'] != null) 'username': s['username'],
                if (s['credential'] != null) 'credential': s['credential'],
              };
            }).toList(),
      'sdpSemantics': 'unified-plan',
    };
    _pc = await createPeerConnection(config);
    _pc!.onIceCandidate = (c) {
      if (c.candidate == null || c.candidate!.isEmpty) return;
      final payload = jsonEncode({
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      });
      _api.sendCallIce(callId, payload).catchError((_) {});
    };
    _pc!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remote = event.streams.first;
        if (!_remoteCtrl.isClosed) _remoteCtrl.add(_remote);
        onState?.call('connected');
      }
    };
    _pc!.onConnectionState = (state) {
      onState?.call(state.toString());
    };
  }

  Future<void> _attachLocal() async {
    if (_local != null) return;
    final constraints = <String, dynamic>{
      'audio': true,
      'video': kind == 'video'
          ? {'facingMode': 'user', 'width': 640, 'height': 480}
          : false,
    };
    _local = await navigator.mediaDevices.getUserMedia(constraints);
    if (!_localCtrl.isClosed) _localCtrl.add(_local);
    for (final track in _local!.getTracks()) {
      await _pc!.addTrack(track, _local!);
    }
  }

  Map<String, dynamic> _decodeSdp(String raw) {
    if (raw.startsWith('{')) {
      return jsonDecode(raw) as Map<String, dynamic>;
    }
    return {'type': isCaller ? 'answer' : 'offer', 'sdp': raw};
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _local?.dispose();
    } catch (_) {}
    try {
      await _remote?.dispose();
    } catch (_) {}
    try {
      await _pc?.close();
    } catch (_) {}
    _pc = null;
    if (!_localCtrl.isClosed) await _localCtrl.close();
    if (!_remoteCtrl.isClosed) await _remoteCtrl.close();
  }
}
