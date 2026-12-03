import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/data_providers.dart';
import '../../domain/ai/story_bible.dart';
import '../../domain/models/book.dart';
import '../../services/gemini_story_service.dart';
import '../library/library_provider.dart';
import '../reader/reader_screen.dart';
import 'ai_bible_sheet.dart';
import 'ai_settings_provider.dart';
import 'ai_settings_sheet.dart';

/// Màn hình viết tiếp chương mới bằng Gemini AI cho một bộ truyện cụ thể.
///
/// Toàn bộ ngữ cảnh (Bối cảnh, Nhân vật, Dàn ý, Tóm tắt và các chương gần nhất)
/// được cô lập theo `bookId`, đồng thời cho phép mở đối chiếu & sửa hồ sơ ngay
/// trong lúc đang viết.
class AiWriteChapterScreen extends ConsumerStatefulWidget {
  const AiWriteChapterScreen({
    required this.bookId,
    this.openReaderOnSave = true,
    super.key,
  });

  final int bookId;

  /// Nếu `true` (mở từ Thư viện/Tạo mới): lưu xong mở thẳng màn đọc.
  /// Nếu `false` (mở từ ReaderScreen): lưu xong pop trả về `chapterId` mới.
  final bool openReaderOnSave;

  @override
  ConsumerState<AiWriteChapterScreen> createState() =>
      _AiWriteChapterScreenState();
}

class _AiWriteChapterScreenState extends ConsumerState<AiWriteChapterScreen> {
  Book? _book;
  StoryBible _bible = const StoryBible();
  String _style = '';
  int _chapterNumber = 1;
  List<Chapter> _recent = const [];
  bool _loading = true;

  final _direction = TextEditingController();
  final _draft = TextEditingController();
  late int _targetWords;

  StreamSubscription<String>? _sub;
  bool _writing = false;
  bool _saving = false;
  String? _error;

  static const _wordPresets = [800, 1500, 2500, 3500];

  @override
  void initState() {
    super.initState();
    _targetWords = ref.read(aiSettingsProvider).targetWords;
    unawaited(_loadBook());
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _direction.dispose();
    _draft.dispose();
    super.dispose();
  }

  Future<void> _loadBook() async {
    final repo = ref.read(libraryRepositoryProvider);
    final book = await repo.getBook(widget.bookId);
    if (book == null || !mounted) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Không tìm thấy bộ truyện.';
        });
      }
      return;
    }
    final nextNum = await repo.nextChapterNumber(widget.bookId);
    final recent = await repo.recentChapters(widget.bookId, limit: 2);
    if (!mounted) return;
    setState(() {
      _book = book;
      _bible = StoryBible.parse(book.aiContext);
      _style = book.aiStyle;
      _chapterNumber = nextNum;
      _recent = recent;
      _loading = false;
    });
  }

  Future<void> _openBible({int initialTab = 0}) async {
    final book = _book;
    if (book == null) return;
    final edited = await showStoryBibleSheet(
      context,
      bookTitle: book.title,
      bible: _bible,
      style: _style,
      initialTab: initialTab,
    );
    if (edited == null || !mounted) return;
    await ref
        .read(libraryRepositoryProvider)
        .updateAiMeta(
          book.id,
          aiContext: edited.bible.toJsonString(),
          aiStyle: edited.style,
        );
    if (!mounted) return;
    setState(() {
      _bible = edited.bible;
      _style = edited.style;
    });
    _snack('Đã lưu Hồ sơ truyện.');
  }

  Future<bool> _ensureApiKey() async {
    if (ref.read(aiSettingsProvider).hasApiKey) return true;
    final saved = await showAiSettingsSheet(context);
    return saved == true && ref.read(aiSettingsProvider).hasApiKey;
  }

  Future<void> _startWriting() async {
    final book = _book;
    if (book == null || _writing) return;
    if (!await _ensureApiKey()) return;

    await _sub?.cancel();
    final settings = ref.read(aiSettingsProvider);
    setState(() {
      _writing = true;
      _error = null;
      _draft.clear();
    });

    final stream = ref
        .read(geminiStoryServiceProvider)
        .streamChapter(
          apiKey: settings.apiKey,
          model: settings.model,
          bookTitle: book.title,
          bible: _bible,
          style: _style,
          recentChapters: _recent,
          chapterNumber: _chapterNumber,
          userDirection: _direction.text,
          targetWords: _targetWords,
        );

    _sub = stream.listen(
      (chunk) {
        if (!mounted) return;
        setState(() {
          _draft.text += chunk;
        });
      },
      onError: (Object err) {
        if (!mounted) return;
        setState(() {
          _writing = false;
          _error = err.toString();
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() => _writing = false);
      },
      cancelOnError: true,
    );
  }

  Future<void> _stopWriting() async {
    await _sub?.cancel();
    _sub = null;
    if (mounted) setState(() => _writing = false);
  }

  Future<void> _saveChapter() async {
    final book = _book;
    final raw = _draft.text.trim();
    if (book == null || raw.isEmpty) {
      _snack('Chưa có nội dung chương để lưu.');
      return;
    }
    setState(() => _saving = true);
    try {
      final parsed = GeminiStoryService.extractChapterTitleAndContent(
        raw,
        _chapterNumber,
      );
      final repo = ref.read(libraryRepositoryProvider);
      final chapterId = await repo.saveAiChapter(
        book.id,
        number: _chapterNumber,
        title: parsed.title,
        content: parsed.content,
      );

      // Tự động cập nhật tóm tắt diễn biến vào Hồ sơ riêng của bộ truyện này.
      final settings = ref.read(aiSettingsProvider);
      if (settings.autoSummarize && settings.hasApiKey) {
        try {
          final sum = await ref
              .read(geminiStoryServiceProvider)
              .summarizeChapter(
                apiKey: settings.apiKey,
                model: settings.model,
                chapterTitle: parsed.title,
                chapterContent: parsed.content,
              );
          final updatedBible = _bible.appendChapterSummary(_chapterNumber, sum);
          await repo.updateAiMeta(
            book.id,
            aiContext: updatedBible.toJsonString(),
          );
          _bible = updatedBible;
        } catch (_) {
          // Lỗi tóm tắt không làm hỏng việc lưu chương.
        }
      }

      await ref.read(libraryProvider.notifier).refresh();
      if (!mounted) return;
      if (widget.openReaderOnSave) {
        await repo.saveProgress(
          bookId: book.id,
          chapterId: chapterId,
          paragraph: 0,
          fraction: 0,
        );
        if (!mounted) return;
        await Navigator.of(context).pushReplacement<void, void>(
          MaterialPageRoute(builder: (_) => ReaderScreen(bookId: book.id)),
        );
      } else {
        Navigator.of(context).pop<int>(chapterId);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack('Lưu chương thất bại: $e');
      }
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  int get _wordCount => _draft.text
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .length;

  Widget _bibleChip(String label, bool filled, int tab) {
    return ActionChip(
      avatar: Icon(
        filled ? Icons.check_circle : Icons.add_circle_outline,
        size: 16,
      ),
      label: Text(label),
      onPressed: () => _openBible(initialTab: tab),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(aiSettingsProvider);
    final book = _book;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Viết Chương $_chapterNumber',
              style: const TextStyle(fontSize: 16),
            ),
            if (book != null)
              Text(
                book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Đối chiếu Hồ sơ truyện',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: book == null ? null : () => _openBible(),
          ),
          IconButton(
            tooltip: 'Cài đặt AI (Gemini)',
            icon: Icon(
              settings.hasApiKey ? Icons.tune : Icons.key_off_outlined,
            ),
            onPressed: () => showAiSettingsSheet(context),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : book == null
          ? Center(child: Text(_error ?? 'Không tìm thấy truyện.'))
          : Column(
              children: [
                // Thanh đối chiếu nhanh hồ sơ riêng của bộ truyện này.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Row(
                    children: [
                      _bibleChip('Ý tưởng', _bible.idea.isNotEmpty, 0),
                      const SizedBox(width: 8),
                      _bibleChip('Bối cảnh', _bible.setting.isNotEmpty, 1),
                      const SizedBox(width: 8),
                      _bibleChip('Nhân vật', _bible.characters.isNotEmpty, 2),
                      const SizedBox(width: 8),
                      _bibleChip('Dàn ý', _bible.outline.isNotEmpty, 3),
                      const SizedBox(width: 8),
                      _bibleChip('Tóm tắt', _bible.summary.isNotEmpty, 4),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _direction,
                        minLines: 1,
                        maxLines: 3,
                        enabled: !_writing,
                        decoration: InputDecoration(
                          labelText: 'Gợi ý cho Chương $_chapterNumber (tùy chọn)',
                          hintText:
                              'Ví dụ: Nhân vật chính phát hiện bí mật trong cổ mộ...',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          DropdownButton<int>(
                            value: _wordPresets.contains(_targetWords)
                                ? _targetWords
                                : 1500,
                            isDense: true,
                            items: [
                              for (final w in _wordPresets)
                                DropdownMenuItem(
                                  value: w,
                                  child: Text('~$w từ'),
                                ),
                            ],
                            onChanged: _writing
                                ? null
                                : (v) {
                                    if (v != null) {
                                      setState(() => _targetWords = v);
                                    }
                                  },
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _recent.isEmpty
                                  ? 'Chương mở đầu'
                                  : 'Nối tiếp từ ${_recent.last.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (_writing)
                            FilledButton.tonalIcon(
                              onPressed: _stopWriting,
                              icon: const Icon(Icons.stop),
                              label: const Text('Dừng'),
                            )
                          else
                            FilledButton.icon(
                              onPressed: _saving ? null : _startWriting,
                              icon: const Icon(Icons.auto_awesome),
                              label: Text(
                                _draft.text.trim().isEmpty
                                    ? 'Viết chương'
                                    : 'Viết lại',
                              ),
                            ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: TextField(
                      controller: _draft,
                      readOnly: _writing || _saving,
                      expands: true,
                      maxLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      decoration: InputDecoration(
                        hintText: _writing
                            ? 'Gemini đang viết...'
                            : 'Nội dung chương sẽ xuất hiện tại đây. Bạn có thể chỉnh sửa trực tiếp trước khi lưu.',
                        border: InputBorder.none,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (_writing)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        if (_writing) const SizedBox(width: 8),
                        Text(
                          '$_wordCount từ · ${settings.model}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const Spacer(),
                        FilledButton.icon(
                          onPressed:
                              (_writing || _saving || _draft.text.trim().isEmpty)
                              ? null
                              : _saveChapter,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save),
                          label: Text(
                            _saving ? 'Đang lưu...' : 'Lưu & Đọc',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
