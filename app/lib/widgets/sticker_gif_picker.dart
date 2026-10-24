import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../services/chat_api.dart';

class StickerGifPick {
  const StickerGifPick.sticker({
    required this.emoji,
    required this.stickerId,
    this.imageUrl,
  })  : url = null,
        title = '',
        kind = 'sticker';

  const StickerGifPick.gif({required this.url, this.title = ''})
      : emoji = null,
        stickerId = null,
        imageUrl = null,
        kind = 'gif';

  final String kind;
  final String? emoji;
  final String? stickerId;
  final String? imageUrl;
  final String? url;
  final String title;
}

Future<StickerGifPick?> showStickerGifPicker(BuildContext context) {
  return showModalBottomSheet<StickerGifPick>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (ctx) => const _StickerGifSheet(),
  );
}

class _StickerGifSheet extends StatefulWidget {
  const _StickerGifSheet();

  @override
  State<_StickerGifSheet> createState() => _StickerGifSheetState();
}

class _StickerGifSheetState extends State<_StickerGifSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<Map<String, dynamic>> _stickers = [];
  List<Map<String, dynamic>> _gifs = [];
  final _gifQuery = TextEditingController();
  bool _loadingStickers = true;
  bool _loadingGifs = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _loadStickers();
    _loadGifs('');
  }

  @override
  void dispose() {
    _tabs.dispose();
    _gifQuery.dispose();
    super.dispose();
  }

  Future<void> _loadStickers() async {
    setState(() => _loadingStickers = true);
    final api = context.read<ChatApi>();
    try {
      final packs = await api.listStickerPacks();
      if (packs.isEmpty) {
        _stickers = [];
      } else {
        // Prefer image pack when present.
        final preferred = packs.cast<Map<String, dynamic>>().firstWhere(
              (p) => p['id'] == 'relay-faces',
              orElse: () => packs.first,
            );
        final pack = await api.getStickerPack(preferred['id'] as String);
        _stickers =
            (pack['stickers'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
      }
    } catch (_) {
      _stickers = [];
    }
    if (mounted) setState(() => _loadingStickers = false);
  }

  Future<void> _loadGifs(String q) async {
    setState(() => _loadingGifs = true);
    final api = context.read<ChatApi>();
    try {
      _gifs = await api.searchGifs(q);
    } catch (_) {
      _gifs = [];
    }
    if (mounted) setState(() => _loadingGifs = false);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.55;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          TabBar(
            controller: _tabs,
            labelColor: AppColors.signal,
            tabs: const [
              Tab(text: 'Stickers'),
              Tab(text: 'GIFs'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _loadingStickers
                    ? const Center(child: CircularProgressIndicator())
                    : GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                        itemCount: _stickers.length,
                        itemBuilder: (context, i) {
                          final s = _stickers[i];
                          final emoji = s['emoji'] as String? ?? '';
                          final imageUrl = s['image_url'] as String? ?? '';
                          return InkWell(
                            onTap: () => Navigator.pop(
                              context,
                              StickerGifPick.sticker(
                                emoji: emoji,
                                stickerId: s['id'] as String? ?? '',
                                imageUrl: imageUrl.isEmpty ? null : imageUrl,
                              ),
                            ),
                            child: Center(
                              child: imageUrl.isNotEmpty
                                  ? Image.network(
                                      imageUrl,
                                      width: 48,
                                      height: 48,
                                      errorBuilder: (_, __, ___) => Text(
                                        emoji,
                                        style: const TextStyle(fontSize: 36),
                                      ),
                                    )
                                  : Text(emoji, style: const TextStyle(fontSize: 36)),
                            ),
                          );
                        },
                      ),
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: TextField(
                        controller: _gifQuery,
                        decoration: InputDecoration(
                          hintText: 'Search GIFs',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.search),
                            onPressed: () => _loadGifs(_gifQuery.text),
                          ),
                        ),
                        onSubmitted: _loadGifs,
                      ),
                    ),
                    Expanded(
                      child: _loadingGifs
                          ? const Center(child: CircularProgressIndicator())
                          : GridView.builder(
                              padding: const EdgeInsets.all(12),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 1.2,
                              ),
                              itemCount: _gifs.length,
                              itemBuilder: (context, i) {
                                final g = _gifs[i];
                                final preview = g['preview_url'] as String? ??
                                    g['url'] as String? ??
                                    '';
                                return InkWell(
                                  onTap: () => Navigator.pop(
                                    context,
                                    StickerGifPick.gif(
                                      url: g['url'] as String? ?? preview,
                                      title: g['title'] as String? ?? '',
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      preview,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const ColoredBox(
                                        color: Colors.black12,
                                        child: Icon(Icons.gif_box_outlined),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
