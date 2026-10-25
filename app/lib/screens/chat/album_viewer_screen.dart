import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/chat_message.dart';

/// Simple album gallery — wired, not WA-grade UX.
class AlbumViewerScreen extends StatelessWidget {
  const AlbumViewerScreen({super.key, required this.message});

  final ChatMessage message;

  List<String> get _mediaIds {
    try {
      final map = jsonDecode(message.body) as Map<String, dynamic>;
      return (map['media_ids'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList();
    } catch (_) {
      if (message.mediaId != null) return [message.mediaId!];
      return [];
    }
  }

  String get _caption {
    try {
      final map = jsonDecode(message.body) as Map<String, dynamic>;
      return map['caption'] as String? ?? '';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ids = _mediaIds;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          ids.isEmpty ? 'Album' : 'Album · ${ids.length}',
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: Column(
        children: [
          if (_caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _caption,
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          Expanded(
            child: ids.isEmpty
                ? const Center(
                    child: Text(
                      'No media ids',
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : PageView.builder(
                    itemCount: ids.length,
                    itemBuilder: (ctx, i) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.photo_outlined,
                              size: 72,
                              color: AppColors.signal.withValues(alpha: 0.8),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Media ${i + 1}/${ids.length}',
                              style: const TextStyle(color: Colors.white),
                            ),
                            const SizedBox(height: 8),
                            SelectableText(
                              ids[i],
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                            if (message.localMediaPath != null && i == 0) ...[
                              const SizedBox(height: 24),
                              Text(
                                'Local preview available for first item',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
