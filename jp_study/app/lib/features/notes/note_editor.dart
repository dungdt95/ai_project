import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m5_providers.dart';
import '../../app/providers.dart';
import '../../data/progress_db/progress_database.dart';

/// Hộp thoại thêm/sửa ghi chú (dùng cho Quick Add ở Home và màn Sổ tay). Trả `true` nếu đã lưu.
Future<bool> showNoteEditor(BuildContext context, {PersonalNoteRow? note}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _NoteEditorDialog(note: note),
  );
  return saved ?? false;
}

class _NoteEditorDialog extends ConsumerStatefulWidget {
  const _NoteEditorDialog({this.note});

  final PersonalNoteRow? note;

  @override
  ConsumerState<_NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends ConsumerState<_NoteEditorDialog> {
  late final _title = TextEditingController(text: widget.note?.title);
  late final _reading = TextEditingController(text: widget.note?.reading);
  late final _meaning = TextEditingController(text: widget.note?.meaningVi);
  late final _note = TextEditingController(text: widget.note?.note);
  late String _kind = widget.note?.itemType ?? 'vocab';
  late bool _inReview = widget.note == null
      ? true
      : ref.read(srsCardUidsProvider).asData?.value.contains(widget.note!.uid) ?? false;
  String? _titleError;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _reading, _meaning, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _titleError = 'Hãy nhập từ hoặc mẫu câu');
      return;
    }
    setState(() => _saving = true);
    final repo = ref.read(notesRepositoryProvider);
    final n = widget.note;
    if (n == null) {
      await repo.add(
        itemType: _kind,
        title: _title.text,
        reading: _reading.text,
        meaningVi: _meaning.text,
        note: _note.text,
        addToReview: _inReview,
      );
    } else {
      await repo.update(
        n.uid,
        itemType: _kind,
        title: _title.text,
        reading: _reading.text,
        meaningVi: _meaning.text,
        note: _note.text,
        inReview: _inReview,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.note == null ? 'Thêm vào sổ tay' : 'Sửa ghi chú'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SegmentedButton<String>(
            key: const ValueKey('note_kind'),
            segments: const [
              ButtonSegment(value: 'vocab', label: Text('Từ vựng')),
              ButtonSegment(value: 'grammar', label: Text('Ngữ pháp')),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.single),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('note_title'),
            controller: _title,
            autofocus: true,
            decoration: InputDecoration(
              labelText: _kind == 'vocab' ? 'Từ (tiếng Nhật)' : 'Mẫu câu',
              errorText: _titleError,
            ),
            onChanged: (_) => setState(() => _titleError = null),
          ),
          TextField(
            key: const ValueKey('note_reading'),
            controller: _reading,
            decoration: const InputDecoration(labelText: 'Cách đọc (kana)'),
          ),
          TextField(
            key: const ValueKey('note_meaning'),
            controller: _meaning,
            decoration: const InputDecoration(labelText: 'Nghĩa tiếng Việt'),
          ),
          TextField(
            key: const ValueKey('note_note'),
            controller: _note,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Ghi chú / ví dụ'),
          ),
          CheckboxListTile(
            key: const ValueKey('note_in_review'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Thêm vào ôn tập'),
            value: _inReview,
            onChanged: (v) => setState(() => _inReview = v ?? false),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Huỷ')),
      FilledButton(key: const ValueKey('note_save'), onPressed: _saving ? null : _save, child: const Text('Lưu')),
    ],
  );
}

/// Hỏi khi xoá ghi chú: xoá cả thẻ ôn tập hay chỉ ghi chú. Trả `null` nếu huỷ.
Future<bool?> askDeleteCard(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (_) => AlertDialog(
    title: const Text('Xoá ghi chú'),
    content: const Text(
      'Ghi chú này đang nằm trong ôn tập. Xoá luôn thẻ ôn tập? '
      'Nếu chỉ xoá ghi chú, thẻ sẽ không còn hiện khi ôn nhưng lịch sử ôn vẫn được giữ.',
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
      TextButton(
        key: const ValueKey('delete_note_only'),
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Chỉ xoá ghi chú'),
      ),
      FilledButton(
        key: const ValueKey('delete_note_and_card'),
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Xoá cả thẻ ôn'),
      ),
    ],
  ),
);

/// Xoá ghi chú: nếu đang có thẻ ôn thì hỏi có xoá thẻ không, không có thì xoá luôn.
Future<void> confirmAndDeleteNote(BuildContext context, WidgetRef ref, PersonalNoteRow note) async {
  final repo = ref.read(notesRepositoryProvider);
  final hasCard = await repo.isInReview(note.uid);
  if (!context.mounted) return;
  var deleteCard = false;
  if (hasCard) {
    final answer = await askDeleteCard(context);
    if (answer == null) return;
    deleteCard = answer;
  }
  await repo.delete(note.uid, deleteCard: deleteCard);
}
