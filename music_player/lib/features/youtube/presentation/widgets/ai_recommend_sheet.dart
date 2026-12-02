import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/ai/ai_provider.dart';
import '../../../../core/ai/gemini_client.dart';
import '../../../../core/audio/player_provider.dart';
import '../../../settings/presentation/settings_screen.dart';
import '../../data/ai_discovery_service.dart';

/// Mở BottomSheet gợi ý bài hát mới cùng gu; trả về `searchQuery` khi người dùng bấm chọn.
Future<String?> showAiRecommendSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1E1E1E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => const _AiRecommendSheet(),
  );
}

class _AiRecommendSheet extends ConsumerStatefulWidget {
  const _AiRecommendSheet();

  @override
  ConsumerState<_AiRecommendSheet> createState() => _AiRecommendSheetState();
}

class _AiRecommendSheetState extends ConsumerState<_AiRecommendSheet> {
  final _hintCtrl = TextEditingController();
  bool _loading = false;
  String? _error;
  List<AiSongSuggestion> _items = [];

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _hintCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = ref.read(aiSettingsProvider);
    if (!settings.hasApiKey) {
      if (!mounted) return;
      Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final service = AiDiscoveryService(ref.read(geminiClientProvider));
      final list = await service.recommend(
        settings: settings,
        library: ref.read(libraryProvider),
        moodHint: _hintCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyAiError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: Color(0xFF1DB954), size: 20),
                SizedBox(width: 8),
                Text('Gợi ý bài hát theo gu của bạn',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _hintCtrl,
              style: const TextStyle(color: Colors.white),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Tuỳ chọn: thêm gu muốn tìm (vd: Lofi, US-UK chill)...',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.refresh, color: Color(0xFF1DB954)),
                  tooltip: 'Gợi ý mới',
                  onPressed: _loading ? null : _load,
                ),
                filled: true,
                fillColor: const Color(0xFF282828),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Color(0xFF1DB954)),
                        SizedBox(height: 12),
                        Text('AI đang phân tích gu nhạc của bạn...',
                            style: TextStyle(color: Colors.white60)),
                      ],
                    ),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.redAccent)),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: _items.length,
                        separatorBuilder: (_, __) =>
                            const Divider(color: Colors.white10, height: 1),
                        itemBuilder: (_, i) {
                          final item = _items[i];
                          return ListTile(
                            title: Text(
                              item.artist.isEmpty
                                  ? item.title
                                  : '${item.title} – ${item.artist}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500),
                            ),
                            subtitle: item.reason.isNotEmpty
                                ? Text(item.reason,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 12))
                                : null,
                            trailing: const Icon(Icons.search,
                                color: Color(0xFF1DB954)),
                            onTap: () => Navigator.of(ctx).pop(item.searchQuery),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
