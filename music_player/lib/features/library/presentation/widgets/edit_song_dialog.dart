import 'package:flutter/material.dart';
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

class _EditSongDialog extends StatefulWidget {
  const _EditSongDialog({required this.song});
  final Song song;

  @override
  State<_EditSongDialog> createState() => _EditSongDialogState();
}

class _EditSongDialogState extends State<_EditSongDialog> {
  late final _title = TextEditingController(text: widget.song.title);
  late final _artist = TextEditingController(text: widget.song.artist);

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
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _clean,
              icon: const Icon(Icons.auto_fix_high, size: 18),
              label: const Text('Làm sạch tiêu đề'),
            ),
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
