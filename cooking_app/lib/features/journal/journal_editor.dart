import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/services/image_service.dart';
import '../../data/journal_providers.dart';
import '../../data/providers.dart';
import '../../models/journal_entry.dart';
import 'journal_widgets.dart';

/// Kích thước / chất lượng ảnh nhật ký (PLAN_PHASE2 §5.2).
const int journalPhotoDimension = 1280;
const int journalPhotoQuality = 80;

/// Form ghi nhật ký một lần nấu: ảnh, sao, ghi chú, AI nhận xét. Dùng cho bottom
/// sheet sau "Hoàn thành" và màn sửa nhật ký.
class JournalEditor extends ConsumerStatefulWidget {
  const JournalEditor({
    super.key,
    required this.entry,
    required this.recipeTitle,
    required this.onSaved,
    this.onSkip,
  });

  final JournalEntry entry;
  final String recipeTitle;

  /// Gọi sau khi lưu thành công (bản ghi mới nhất, null nếu bản ghi đã bị xoá).
  final ValueChanged<JournalEntry?> onSaved;

  /// Có giá trị → hiện nút "Bỏ qua" (sheet sau khi nấu).
  final VoidCallback? onSkip;

  @override
  ConsumerState<JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends ConsumerState<JournalEditor> {
  late final TextEditingController _note;
  late int? _rating;
  late String? _feedback;
  Uint8List? _newPhoto;
  bool _removePhoto = false;
  bool _aiLoading = false;
  bool _saving = false;
  String? _error;

  JournalEntry get _entry => widget.entry;
  String? get _shownPath => _removePhoto ? null : _entry.photoPath;
  bool get _hasPhoto => _newPhoto != null || _shownPath != null;

  @override
  void initState() {
    super.initState();
    _note = TextEditingController(text: _entry.note);
    _rating = _entry.rating;
    _feedback = _entry.aiFeedback;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSourceKind source) async {
    final images = await ref
        .read(imageServiceProvider)
        .pick(
          source,
          maxCount: 1,
          dimension: journalPhotoDimension,
          quality: journalPhotoQuality,
        );
    if (images.isEmpty || !mounted) return;
    setState(() {
      _newPhoto = images.first;
      _removePhoto = false;
    });
  }

  Future<void> _askAi() async {
    setState(() {
      _aiLoading = true;
      _error = null;
    });
    try {
      final text = await ref
          .read(journalServiceProvider)
          .requestFeedback(
            dishName: widget.recipeTitle,
            rating: _rating,
            note: _note.text,
            profile: ref.read(familyProfileProvider),
            newPhoto: _newPhoto,
            storedPath: _shownPath,
          );
      if (mounted) setState(() => _feedback = text);
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _aiLoading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final service = ref.read(journalServiceProvider);
      final store = ref.read(journalPhotoStoreProvider);
      final saved = await service.save(
        _entry.id,
        newPhoto: _newPhoto,
        removePhoto: _removePhoto,
        rating: _rating,
        note: _note.text,
        aiFeedback: _feedback,
      );
      // Ảnh ghi đè cùng tên file: xoá bộ nhớ đệm để màn hình hiện ảnh mới.
      final file = store.resolve(saved?.photoPath);
      if (file != null) await FileImage(file).evict();
      ref.read(journalRevisionProvider.notifier).bump();
      if (mounted) widget.onSaved(saved);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Không lưu được nhật ký. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _aiLoading || _saving;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_hasPhoto)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 180,
              child: JournalPhoto(
                path: _shownPath,
                memory: _newPhoto,
                fit: BoxFit.cover,
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: busy ? null : () => _pick(ImageSourceKind.camera),
              icon: const Icon(Icons.photo_camera),
              label: const Text('Chụp ảnh'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _pick(ImageSourceKind.gallery),
              icon: const Icon(Icons.photo_library),
              label: const Text('Chọn ảnh'),
            ),
            if (_hasPhoto)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        _newPhoto = null;
                        _removePhoto = true;
                      }),
                child: const Text('Bỏ ảnh'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Center(
          child: StarRating(
            value: _rating,
            onChanged: busy ? null : (v) => setState(() => _rating = v),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 4,
          maxLength: JournalEntry.maxNoteLength,
          enabled: !busy,
          decoration: const InputDecoration(
            labelText: 'Ghi chú cho lần sau',
            hintText: 'Ví dụ: lần sau bớt đường, kho lâu hơn',
            border: OutlineInputBorder(),
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: busy ? null : _askAi,
          icon: _aiLoading
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome),
          label: Text(_feedback == null ? 'AI nhận xét' : 'AI nhận xét lại'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (_feedback != null)
          Card(
            margin: const EdgeInsets.only(top: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                _feedback!,
                style: theme.textTheme.bodyLarge,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (widget.onSkip != null)
              Expanded(
                child: TextButton(
                  onPressed: busy ? null : widget.onSkip,
                  child: const Text('Bỏ qua'),
                ),
              ),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: busy ? null : _save,
                icon: const Icon(Icons.save),
                label: const Text('Lưu nhật ký'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
