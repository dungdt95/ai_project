import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ai/story_bible.dart';
import 'ai_settings_provider.dart';
import 'ai_settings_sheet.dart';

/// Kết quả trả về khi đóng sheet Hồ sơ truyện.
class StoryBibleEditResult {
  const StoryBibleEditResult({
    required this.bible,
    required this.style,
  });

  final StoryBible bible;
  final String style;
}

/// Mở bảng đối chiếu & chỉnh sửa Hồ sơ riêng của từng bộ truyện
/// (4 tab: Bối cảnh, Nhân vật, Dàn ý, Tóm tắt).
Future<StoryBibleEditResult?> showStoryBibleSheet(
  BuildContext context, {
  required String bookTitle,
  required StoryBible bible,
  required String style,
  int initialTab = 0,
}) {
  return showModalBottomSheet<StoryBibleEditResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.82,
        child: _StoryBibleSheet(
          bookTitle: bookTitle,
          bible: bible,
          style: style,
          initialTab: initialTab,
        ),
      ),
    ),
  );
}

class _StoryBibleSheet extends ConsumerStatefulWidget {
  const _StoryBibleSheet({
    required this.bookTitle,
    required this.bible,
    required this.style,
    required this.initialTab,
  });

  final String bookTitle;
  final StoryBible bible;
  final String style;
  final int initialTab;

  @override
  ConsumerState<_StoryBibleSheet> createState() => _StoryBibleSheetState();
}

class _StoryBibleSheetState extends ConsumerState<_StoryBibleSheet> {
  late final TextEditingController _style;
  late final TextEditingController _idea;
  late final TextEditingController _setting;
  late final TextEditingController _characters;
  late final TextEditingController _outline;
  late final TextEditingController _summary;
  final TextEditingController _feedback = TextEditingController();
  bool _refining = false;
  String? _refineStatus;

  @override
  void initState() {
    super.initState();
    _style = TextEditingController(text: widget.style);
    _idea = TextEditingController(text: widget.bible.idea);
    _setting = TextEditingController(text: widget.bible.setting);
    _characters = TextEditingController(text: widget.bible.characters);
    _outline = TextEditingController(text: widget.bible.outline);
    _summary = TextEditingController(text: widget.bible.summary);
  }

  @override
  void dispose() {
    _style.dispose();
    _idea.dispose();
    _setting.dispose();
    _characters.dispose();
    _outline.dispose();
    _summary.dispose();
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _refineWithAi() async {
    final fb = _feedback.text.trim();
    if (fb.isEmpty || _refining) return;
    if (!ref.read(aiSettingsProvider).hasApiKey) {
      final saved = await showAiSettingsSheet(context);
      if (saved != true || !ref.read(aiSettingsProvider).hasApiKey) return;
    }
    setState(() {
      _refining = true;
      _refineStatus = null;
    });
    try {
      final settings = ref.read(aiSettingsProvider);
      final res = await ref
          .read(geminiStoryServiceProvider)
          .refineOutline(
            apiKey: settings.apiKey,
            model: settings.model,
            currentTitle: widget.bookTitle,
            currentBible: StoryBible(
              idea: _idea.text.trim(),
              setting: _setting.text.trim(),
              characters: _characters.text.trim(),
              outline: _outline.text.trim(),
              summary: _summary.text.trim(),
            ),
            style: _style.text.trim(),
            feedback: fb,
          );
      if (!mounted) return;
      setState(() {
        _idea.text = res.bible.idea;
        _setting.text = res.bible.setting;
        _characters.text = res.bible.characters;
        _outline.text = res.bible.outline;
        _feedback.clear();
        _refining = false;
        _refineStatus =
            'Đã sửa hồ sơ và lưu góp ý vào tab Ý tưởng. Bấm "Lưu" để áp dụng.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _refining = false;
          _refineStatus = e.toString();
        });
      }
    }
  }

  void _save() {
    Navigator.pop(
      context,
      StoryBibleEditResult(
        style: _style.text.trim(),
        bible: StoryBible(
          idea: _idea.text.trim(),
          setting: _setting.text.trim(),
          characters: _characters.text.trim(),
          outline: _outline.text.trim(),
          summary: _summary.text.trim(),
        ),
      ),
    );
  }

  Widget _tabEditor({
    required TextEditingController controller,
    required String hint,
    required String helper,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(helper, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Expanded(
            child: TextField(
              controller: controller,
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              decoration: InputDecoration(
                hintText: hint,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      initialIndex: widget.initialTab.clamp(0, 4),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hồ sơ truyện',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        widget.bookTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Đóng'),
                ),
                const SizedBox(width: 4),
                FilledButton(onPressed: _save, child: const Text('Lưu')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _style,
              decoration: const InputDecoration(
                labelText: 'Thể loại / Phong cách viết',
                hintText: 'Ví dụ: Tiên hiệp, giọng văn trầm ổn, giàu miêu tả...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Ý tưởng'),
              Tab(text: 'Bối cảnh'),
              Tab(text: 'Nhân vật'),
              Tab(text: 'Dàn ý'),
              Tab(text: 'Tóm tắt'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _tabEditor(
                  controller: _idea,
                  helper:
                      'Ý tưởng gốc ban đầu bạn nhập khi tạo bộ truyện để đối chiếu định hướng xuyên suốt.',
                  hint: 'Nhập ý tưởng gốc của bộ truyện...',
                ),
                _tabEditor(
                  controller: _setting,
                  helper:
                      'Thế giới quan, thời đại, địa danh, hệ thống sức mạnh/quy tắc thế giới (chỉ áp dụng riêng cho bộ truyện này).',
                  hint: 'Nhập bối cảnh thế giới...',
                ),
                _tabEditor(
                  controller: _characters,
                  helper:
                      'Tên, tính cách, mục tiêu, quan hệ, cảnh giới hiện tại của nhân vật chính và phụ.',
                  hint: 'Nhập danh sách và thiết lập nhân vật...',
                ),
                _tabEditor(
                  controller: _outline,
                  helper:
                      'Mạch truyện chính, các hồi/arc và những nút thắt quan trọng dự kiến.',
                  hint: 'Nhập dàn ý cốt truyện...',
                ),
                _tabEditor(
                  controller: _summary,
                  helper:
                      'Nhật ký diễn biến các chương đã viết (tự động cập nhật sau mỗi chương để AI không quên tình tiết).',
                  hint: 'Chưa có tóm tắt chương nào...',
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_refineStatus != null) ...[
                    Text(
                      _refineStatus!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _feedback,
                          enabled: !_refining,
                          decoration: const InputDecoration(
                            hintText: 'Góp ý để AI sửa lại hồ sơ / dàn ý...',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => _refineWithAi(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: _refining ? null : _refineWithAi,
                        icon: _refining
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.auto_fix_high, size: 18),
                        label: const Text('AI sửa'),
                      ),
                    ],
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
