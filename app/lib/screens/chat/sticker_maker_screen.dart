import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../services/chat_api.dart';
import '../../widgets/atmosphere_background.dart';

/// Lite animated / avatar sticker maker (API metadata + client animation hint).
class StickerMakerScreen extends StatefulWidget {
  const StickerMakerScreen({super.key});

  @override
  State<StickerMakerScreen> createState() => _StickerMakerScreenState();
}

class _StickerMakerScreenState extends State<StickerMakerScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String _kind = 'static';
  final _emoji = TextEditingController(text: '✨');
  final _url = TextEditingController();
  int _frames = 8;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emoji.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _items = await context.read<ChatApi>().stickerMakerItems();
    } catch (_) {
      _items = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _create({String? mediaId, String imageUrl = ''}) async {
    setState(() => _busy = true);
    try {
      await context.read<ChatApi>().createStickerMaker(
            kind: _kind,
            emoji: _emoji.text.trim().isEmpty ? '✨' : _emoji.text.trim(),
            imageUrl: imageUrl.isNotEmpty ? imageUrl : _url.text.trim(),
            sourceMediaId: mediaId,
            frames: _kind == 'animated' ? _frames : 1,
          );
      _url.clear();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sticker ($_kind) ready in picker')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    final api = context.read<ChatApi>();
    final mid = await api.uploadLocalFile(File(x.path), 'image/jpeg');
    await _create(mediaId: mid, imageUrl: '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AtmosphereBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Expanded(
                      child: Text(
                        'Sticker maker',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Static, animated (frame hint), or avatar stickers — API-lite.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.mute,
                      ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'static', label: Text('Static')),
                    ButtonSegment(value: 'animated', label: Text('Animated')),
                    ButtonSegment(value: 'avatar', label: Text('Avatar')),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() => _kind = s.first),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: _emoji,
                  decoration: const InputDecoration(labelText: 'Emoji tag'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  controller: _url,
                  decoration: const InputDecoration(
                    labelText: 'Image URL (optional)',
                    hintText: 'https://…',
                  ),
                ),
              ),
              if (_kind == 'animated')
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      const Text('Frames'),
                      Expanded(
                        child: Slider(
                          value: _frames.toDouble(),
                          min: 2,
                          max: 24,
                          divisions: 22,
                          label: '$_frames',
                          onChanged: (v) =>
                              setState(() => _frames = v.round()),
                        ),
                      ),
                      Text('$_frames'),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _pickImage,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('From gallery'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ||
                                (_url.text.trim().isEmpty &&
                                    _emoji.text.trim().isEmpty)
                            ? null
                            : () => _create(),
                        child: const Text('Create from URL'),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  'Your maker stickers',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _items.isEmpty
                        ? const Center(child: Text('No stickers yet'))
                        : ListView.builder(
                            itemCount: _items.length,
                            itemBuilder: (ctx, i) {
                              final it = _items[i];
                              final url = it['image_url'] as String? ?? '';
                              final kind = it['kind'] as String? ?? 'static';
                              final frames = it['frames'] as int? ?? 1;
                              return ListTile(
                                leading: url.startsWith('http')
                                    ? Image.network(url, width: 40, height: 40)
                                    : Text(
                                        it['emoji'] as String? ?? '✨',
                                        style: const TextStyle(fontSize: 28),
                                      ),
                                title: Text('${it['emoji']} · $kind'),
                                subtitle: Text(
                                  kind == 'animated'
                                      ? '$frames frames · ${it['status']}'
                                      : '${it['status']}',
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
