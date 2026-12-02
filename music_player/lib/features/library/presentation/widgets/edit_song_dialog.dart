import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/ai/ai_provider.dart';
import '../../../../core/ai/gemini_client.dart';
import '../../data/ai_metadata_service.dart';
import '../../domain/song.dart';
import '../../domain/title_cleaner.dart';

/// Hộp thoại sửa Tên bài + Nghệ sĩ. Trả `(title, artist)` khi lưu, null khi huỷ.
Future<({String title, String artist})?> showEditSongDialog(
    BuildContext context, Song song) {
  return showDialog<({String title, String artist})>(
    context: context,
    builder: (_) => _EditSongDialog(song: song),
  );
}

class _EditSongDialog extends ConsumerStatefulWidget {
  const _EditSongDialog({required this.song});
  final Song song;

  @override
  ConsumerState<_EditSongDialog> createState() => _EditSongDialogState();
}

class _EditSongDialogState extends ConsumerState<_EditSongDialog> {
  late final _title = TextEditingController(text: widget.song.title);
  late final _artist = TextEditingController(text: widget.song.artist);
  bool _aiCleaning = false;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  void _clean() {
    final r = cleanYoutubeTitle(_title.text, _artist.text);
    setState(() {
      _title.text = r.title;
      _artist.text = r.artist;
    });
  }

  Future<void> _cleanWithAi() async {
    final settings = ref.read(aiSettingsProvider);
    if (!settings.hasApiKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Hãy nhập Gemini API Key trong Cài đặt để dùng AI.')),
      );
      return;
    }
    setState(() => _aiCleaning = true);
    try {
      final service = AiMetadataService(ref.read(geminiClientProvider));
      final r = await service.cleanSingle(
        settings: settings,
        title: _title.text,
        artist: _artist.text,
      );
      if (!mounted) return;
      setState(() {
        _title.text = r.title;
        _artist.text = r.artist;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyAiError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _aiCleaning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _title.text.trim().isNotEmpty;
    return AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: const Text('Sửa thông tin'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Tên bài'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _artist,
            decoration: const InputDecoration(labelText: 'Nghệ sĩ'),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton.icon(
                onPressed: _aiCleaning ? null : _clean,
                icon: const Icon(Icons.auto_fix_high, size: 16),
                label: const Text('Dọn nhanh', style: TextStyle(fontSize: 12)),
              ),
              TextButton.icon(
                onPressed: _aiCleaning ? null : _cleanWithAi,
                icon: _aiCleaning
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome,
                        size: 16, color: Colors.amber),
                label: const Text('AI dọn tên',
                    style: TextStyle(fontSize: 12, color: Colors.amber)),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        TextButton(
          onPressed: canSave
              ? () => Navigator.pop(context,
                  (title: _title.text.trim(), artist: _artist.text.trim()))
              : null,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
