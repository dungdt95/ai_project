import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/data_providers.dart';
import '../../domain/ai/story_bible.dart';
import '../library/library_provider.dart';
import 'ai_settings_provider.dart';
import 'ai_settings_sheet.dart';
import 'ai_write_chapter_screen.dart';

/// Tạo bộ truyện mới độc lập bằng Gemini AI (lập Bối cảnh, Nhân vật, Dàn ý).
class AiNewBookScreen extends ConsumerStatefulWidget {
  const AiNewBookScreen({super.key});

  @override
  ConsumerState<AiNewBookScreen> createState() => _AiNewBookScreenState();
}

class _AiNewBookScreenState extends ConsumerState<AiNewBookScreen> {
  final _idea = TextEditingController();
  final _style = TextEditingController();
  final _title = TextEditingController();
  final _setting = TextEditingController();
  final _characters = TextEditingController();
  final _outline = TextEditingController();
  final _feedback = TextEditingController();

  bool _generating = false;
  bool _refining = false;
  bool _creating = false;

  static const _genres = [
    'Tiên hiệp',
    'Kiếm hiệp',
    'Huyền huyễn',
    'Đô thị',
    'Ngôn tình',
    'Trinh thám',
    'Kinh dị',
    'Khoa huyễn',
  ];

  @override
  void dispose() {
    _idea.dispose();
    _style.dispose();
    _title.dispose();
    _setting.dispose();
    _characters.dispose();
    _outline.dispose();
    _feedback.dispose();
    super.dispose();
  }

  void _toggleGenre(String g) {
    final current = _style.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (current.contains(g)) {
      current.remove(g);
    } else {
      current.add(g);
    }
    setState(() => _style.text = current.join(', '));
  }

  Future<bool> _ensureApiKey() async {
    if (ref.read(aiSettingsProvider).hasApiKey) return true;
    final saved = await showAiSettingsSheet(context);
    return saved == true && ref.read(aiSettingsProvider).hasApiKey;
  }

  Future<void> _generateOutline() async {
    if (_idea.text.trim().isEmpty) {
      _snack('Hãy nhập ý tưởng ngắn trước khi nhờ AI lập hồ sơ.');
      return;
    }
    if (!await _ensureApiKey()) return;
    setState(() => _generating = true);
    try {
      final settings = ref.read(aiSettingsProvider);
      final res = await ref
          .read(geminiStoryServiceProvider)
          .generateOutline(
            apiKey: settings.apiKey,
            model: settings.model,
            idea: _idea.text,
            style: _style.text,
          );
      if (!mounted) return;
      setState(() {
        _title.text = res.title;
        _setting.text = res.bible.setting;
        _characters.text = res.bible.characters;
        _outline.text = res.bible.outline;
        _generating = false;
      });
      _snack('Đã lập xong hồ sơ truyện. Bạn có thể góp ý để AI sửa lại hoặc tự chỉnh sửa.');
    } catch (e) {
      if (mounted) {
        setState(() => _generating = false);
        _snack(e.toString());
      }
    }
  }

  Future<void> _refineOutline() async {
    final fb = _feedback.text.trim();
    if (fb.isEmpty) {
      _snack('Hãy nhập góp ý hoặc yêu cầu muốn AI chỉnh sửa.');
      return;
    }
    if (!await _ensureApiKey()) return;
    setState(() => _refining = true);
    try {
      final settings = ref.read(aiSettingsProvider);
      final res = await ref
          .read(geminiStoryServiceProvider)
          .refineOutline(
            apiKey: settings.apiKey,
            model: settings.model,
            currentTitle: _title.text,
            currentBible: StoryBible(
              idea: _idea.text.trim(),
              setting: _setting.text.trim(),
              characters: _characters.text.trim(),
              outline: _outline.text.trim(),
            ),
            style: _style.text,
            feedback: fb,
          );
      if (!mounted) return;
      setState(() {
        _title.text = res.title;
        _idea.text = res.bible.idea;
        _setting.text = res.bible.setting;
        _characters.text = res.bible.characters;
        _outline.text = res.bible.outline;
        _feedback.clear();
        _refining = false;
      });
      _snack('Đã cập nhật hồ sơ truyện theo góp ý của bạn.');
    } catch (e) {
      if (mounted) {
        setState(() => _refining = false);
        _snack(e.toString());
      }
    }
  }

  bool get _hasDraftOutline =>
      _title.text.trim().isNotEmpty ||
      _setting.text.trim().isNotEmpty ||
      _characters.text.trim().isNotEmpty ||
      _outline.text.trim().isNotEmpty;

  Future<void> _createAndWrite() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _snack('Hãy nhập tên bộ truyện (hoặc bấm "AI lập hồ sơ" để gợi ý).');
      return;
    }
    setState(() => _creating = true);
    try {
      final bible = StoryBible(
        idea: _idea.text.trim(),
        setting: _setting.text.trim(),
        characters: _characters.text.trim(),
        outline: _outline.text.trim(),
      );
      final bookId = await ref
          .read(libraryRepositoryProvider)
          .createAiBook(
            title: title,
            aiContext: bible.toJsonString(),
            aiStyle: _style.text.trim(),
          );
      await ref.read(libraryProvider.notifier).refresh();
      if (!mounted) return;
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => AiWriteChapterScreen(bookId: bookId),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _creating = false);
        _snack('Không tạo được truyện: $e');
      }
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final selectedGenres = _style.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final settings = ref.watch(aiSettingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tạo truyện mới bằng AI'),
        actions: [
          IconButton(
            tooltip: 'Cài đặt AI (Gemini)',
            icon: Icon(
              settings.hasApiKey ? Icons.tune : Icons.key_off_outlined,
            ),
            onPressed: () => showAiSettingsSheet(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            'Mỗi bộ truyện có Hồ sơ riêng (Bối cảnh · Nhân vật · Dàn ý · Tóm tắt) nên hoàn toàn tách biệt, không bị lẫn sang bộ truyện khác.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Text('Thể loại gợi ý', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in _genres)
                FilterChip(
                  label: Text(g),
                  selected: selectedGenres.contains(g),
                  onSelected: (_) => _toggleGenre(g),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _style,
            decoration: const InputDecoration(
              labelText: 'Thể loại & Phong cách văn phong',
              hintText: 'Ví dụ: Tiên hiệp, trầm ổn, giàu đấu trí...',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _idea,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Ý tưởng ban đầu',
              hintText:
                  'Ví dụ: Một đệ tử ngoại môn không có linh căn tình cờ nhặt được cổ kính giúp nhìn thấy nhân quả...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: (_generating || _refining) ? null : _generateOutline,
            icon: _generating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(
              _generating
                  ? 'Gemini đang lập hồ sơ truyện...'
                  : 'AI lập hồ sơ (Bối cảnh · Nhân vật · Dàn ý)',
            ),
          ),
          const Divider(height: 32),
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Tên bộ truyện *',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _setting,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Bối cảnh & Thế giới quan',
              hintText: 'Địa danh, thời đại, hệ thống cảnh giới / quy tắc...',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _characters,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Thiết lập nhân vật',
              hintText: 'Nhân vật chính, phụ, phản diện, tính cách, quan hệ...',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _outline,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Dàn ý cốt truyện',
              hintText: 'Xung đột chính và các giai đoạn / hồi...',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_hasDraftOutline) ...[
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Góp ý để AI sửa lại hồ sơ / dàn ý',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _feedback,
                      minLines: 2,
                      maxLines: 4,
                      enabled: !_refining && !_generating,
                      decoration: const InputDecoration(
                        hintText:
                            'Ví dụ: Cho nhân vật chính lạnh lùng hơn, đổi tên phản diện, thêm arc đại hội tông môn ở hồi 2...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: (_refining || _generating || _creating)
                          ? null
                          : _refineOutline,
                      icon: _refining
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high),
                      label: Text(
                        _refining
                            ? 'Gemini đang sửa theo góp ý...'
                            : 'AI sửa lại theo góp ý',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: (_creating || _generating || _refining)
                ? null
                : _createAndWrite,
            icon: _creating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.edit_note),
            label: const Text('Tạo truyện & Viết Chương 1'),
          ),
        ],
      ),
    );
  }
}
