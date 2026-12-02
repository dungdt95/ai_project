import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/ai/ai_provider.dart';
import '../../../../core/ai/gemini_client.dart';
import '../../../../core/audio/player_provider.dart';
import '../../../settings/presentation/settings_screen.dart';
import '../../data/ai_playlist_service.dart';
import '../../domain/song.dart';

/// BottomSheet tạo Playlist thông minh theo tâm trạng bằng Gemini AI.
Future<void> showAiPlaylistSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1E1E1E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => const _AiPlaylistSheet(),
  );
}

class _AiPlaylistSheet extends ConsumerStatefulWidget {
  const _AiPlaylistSheet();

  @override
  ConsumerState<_AiPlaylistSheet> createState() => _AiPlaylistSheetState();
}

class _AiPlaylistSheetState extends ConsumerState<_AiPlaylistSheet> {
  static const _presets = [
    'Nhạc chill nhẹ nhàng đêm khuya',
    'Nhạc buồn acoustic dễ ngủ',
    'Lofi tập trung làm việc',
    'Nhạc sôi động tập thể dục',
    'Nhạc Việt tâm trạng ngày mưa',
  ];

  final _promptCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  bool _loading = false;
  String? _error;
  AiPlaylistDraft? _draft;
  final Set<String> _checkedIds = {};

  @override
  void dispose() {
    _promptCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate([String? overridePrompt]) async {
    final prompt = (overridePrompt ?? _promptCtrl.text).trim();
    if (prompt.isEmpty) return;
    _promptCtrl.text = prompt;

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
      _draft = null;
    });

    try {
      final service = AiPlaylistService(ref.read(geminiClientProvider));
      final draft = await service.generatePlaylist(
        settings: settings,
        moodPrompt: prompt,
        library: ref.read(libraryProvider),
      );
      if (!mounted) return;
      _nameCtrl.text = draft.name;
      setState(() {
        _draft = draft;
        _checkedIds
          ..clear()
          ..addAll(draft.songIds);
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

  Future<void> _savePlaylist() async {
    final draft = _draft;
    if (draft == null) return;
    final name = _nameCtrl.text.trim().isEmpty ? draft.name : _nameCtrl.text.trim();
    final ids = draft.songIds.where(_checkedIds.contains).toList();
    if (ids.isEmpty) return;

    await ref.read(playlistProvider.notifier).createWithSongs(name, ids);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã tạo playlist "$name" (${ids.length} bài)')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allSongs = ref.watch(libraryProvider);
    final byId = {for (final s in allSongs) s.id: s};

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (ctx, scrollCtrl) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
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
                  Text('Tạo Playlist thông minh (AI)',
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
                controller: _promptCtrl,
                style: const TextStyle(color: Colors.white),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _generate(),
                decoration: InputDecoration(
                  hintText: 'Mô tả tâm trạng, ngữ cảnh muốn nghe...',
                  hintStyle: const TextStyle(color: Colors.white38),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.send, color: Color(0xFF1DB954)),
                    onPressed: _loading ? null : () => _generate(),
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
            if (_draft == null && !_loading)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _presets
                      .map((p) => ActionChip(
                            label: Text(p,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                            backgroundColor: const Color(0xFF2A2A2A),
                            side: BorderSide.none,
                            onPressed: () => _generate(p),
                          ))
                      .toList(),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.redAccent)),
              ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: Color(0xFF1DB954)),
                          SizedBox(height: 12),
                          Text('AI đang chọn bài phù hợp trong thư viện...',
                              style: TextStyle(color: Colors.white60)),
                        ],
                      ),
                    )
                  : _draft == null
                      ? const Center(
                          child: Text(
                            'Chọn gợi ý hoặc nhập tâm trạng để AI gom nhạc cho bạn.',
                            style: TextStyle(color: Colors.white38, fontSize: 13),
                          ),
                        )
                      : _buildPreview(scrollCtrl, byId),
            ),
            if (_draft != null && !_loading)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _checkedIds.isNotEmpty ? _savePlaylist : null,
                    icon: const Icon(Icons.check),
                    label: Text('Lưu Playlist (${_checkedIds.length} bài)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1DB954),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(ScrollController scrollCtrl, Map<String, Song> byId) {
    final draft = _draft!;
    final songs = draft.songIds.map((id) => byId[id]).whereType<Song>().toList();

    return ListView(
      controller: scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        TextField(
          controller: _nameCtrl,
          style: const TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          decoration: const InputDecoration(
            labelText: 'Tên Playlist',
            labelStyle: TextStyle(color: Colors.white54),
          ),
        ),
        if (draft.reason.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(draft.reason,
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ],
        const SizedBox(height: 10),
        ...songs.map((s) {
          final checked = _checkedIds.contains(s.id);
          return CheckboxListTile(
            value: checked,
            activeColor: const Color(0xFF1DB954),
            contentPadding: EdgeInsets.zero,
            title: Text(s.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 14)),
            subtitle: Text(s.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _checkedIds.add(s.id);
                } else {
                  _checkedIds.remove(s.id);
                }
              });
            },
          );
        }),
      ],
    );
  }
}
