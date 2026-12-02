import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/media.dart';
import '../../data/languages.dart';
import '../../data/models.dart';

/// Danh sách từ của một chủ đề: chạm một dòng để nghe từ đó, hoặc "Play all" để nghe lần lượt cả danh sách.
/// Chỉ nghe, không ghi gì vào Leitner / thống kê từ.
class WordListScreen extends ConsumerWidget {
  const WordListScreen({super.key, required this.topicId});
  final String topicId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topicsAsync = ref.watch(topicsProvider);
    final topic = (topicsAsync.value ?? const <Topic>[]).where((t) => t.id == topicId).firstOrNull;
    if (topic == null) {
      if (topicsAsync.isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      final lang = ref.watch(activeLanguageConfigProvider);
      return Scaffold(
        backgroundColor: AppColors.sky,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Text(lang.prompts.wordListEmpty, style: TextStyle(fontSize: 22, locale: lang.locale)),
              ),
              Positioned(left: 8, top: 8, child: _BackButton(onPressed: () => context.pop())),
            ],
          ),
        ),
      );
    }
    return _WordListBody(topic: topic);
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    key: const Key('words_back'),
    iconSize: 32,
    style: IconButton.styleFrom(backgroundColor: Colors.white70, minimumSize: const Size(56, 56)),
    icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink),
    onPressed: onPressed,
  );
}

class _WordListBody extends ConsumerStatefulWidget {
  const _WordListBody({required this.topic});
  final Topic topic;

  @override
  ConsumerState<_WordListBody> createState() => _WordListBodyState();
}

class _WordListBodyState extends ConsumerState<_WordListBody> {
  /// Nghỉ giữa hai từ khi "Play all".
  static const _gap = Duration(milliseconds: 700);

  // Giữ sẵn: dispose / vòng lặp async không được dùng ref sau khi màn đã gỡ.
  late final AudioService _audio;
  late final LanguageConfig _lang;
  late final List<GlobalKey> _rowKeys = List.generate(widget.topic.words.length, (_) => GlobalKey());

  int _current = -1; // dòng đang sáng (giữ nguyên sau khi dừng)
  bool _playing = false; // đang "Play all"

  /// Mã thế hệ: mọi lần Stop / chạm dòng / rời màn đều tăng lên, vòng Play all cũ thấy lệch mã thì tự thoát.
  int _gen = 0;

  Timer? _realignTimer;
  Timer? _gapTimer;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioProvider);
    _lang = ref.read(activeLanguageConfigProvider);
  }

  @override
  void dispose() {
    _gen++;
    _realignTimer?.cancel();
    _gapTimer?.cancel();
    unawaited(_audio.stop());
    super.dispose();
  }

  void _select(int i) {
    setState(() => _current = i);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(i));
    // Dòng sáng phóng to (animation) → căn lại một lần nữa sau khi xong.
    _realignTimer?.cancel();
    _realignTimer = Timer(const Duration(milliseconds: 380), () => _scrollTo(i));
  }

  void _scrollTo(int i) {
    if (!mounted || i != _current) return;
    final ctx = _rowKeys[i].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.3,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _speak(Word w) => _audio.playWord(w.audio, w.text, viText: w.vi, baseDir: widget.topic.baseDir);

  /// Chạm một dòng: dừng Play all (nếu có), sáng dòng đó và đọc đúng một lần.
  Future<void> _tapRow(int i) async {
    _gen++;
    if (_playing) setState(() => _playing = false);
    _select(i);
    await _speak(widget.topic.words[i]);
  }

  /// Play all bắt đầu từ dòng đang sáng (để tiếp tục sau Stop); chưa có dòng nào, hoặc đang ở dòng cuối thì từ dòng đầu.
  Future<void> _playAll() async {
    final words = widget.topic.words;
    if (words.isEmpty) return;
    final gen = ++_gen;
    var i = (_current >= 0 && _current < words.length - 1) ? _current : 0;
    setState(() => _playing = true);
    while (i < words.length) {
      _select(i);
      await _speak(words[i]);
      if (!mounted || gen != _gen) return; // đã Stop / chạm dòng khác / rời màn
      if (i < words.length - 1) {
        final gap = Completer<void>();
        _gapTimer = Timer(_gap, gap.complete);
        await gap.future;
        if (!mounted || gen != _gen) return;
      }
      i++;
    }
    setState(() => _playing = false);
  }

  void _stop() {
    _gen++;
    unawaited(_audio.stop());
    setState(() => _playing = false);
  }

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    final viHints = ref.watch(settingsProvider).viHints;
    final prompts = _lang.prompts;
    final screen = MediaQuery.sizeOf(context);
    final imageSize = (screen.height * 0.25).clamp(72.0, 96.0);

    return Scaffold(
      backgroundColor: AppColors.sky,
      body: SafeArea(
        child: Column(
          children: [
            // Thanh trên: Back | tên chủ đề (một dòng, tự co) | Play all / Stop
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
              child: Row(
                children: [
                  _BackButton(
                    onPressed: () {
                      _gen++;
                      unawaited(_audio.stop());
                      context.pop();
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          topic.titleEn,
                          key: const Key('words_title'),
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink,
                            locale: _lang.locale,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: screen.width * 0.42),
                    child: FilledButton.icon(
                      key: const Key('words_play_all'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _playing ? AppColors.pink : AppColors.teal,
                        minimumSize: const Size(kKidTouch, kKidTouch * 0.7),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      ),
                      onPressed: topic.words.isEmpty ? null : (_playing ? _stop : _playAll),
                      icon: Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 32),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _playing ? prompts.stopButton : prompts.playAllButton,
                          maxLines: 1,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, locale: _lang.locale),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: topic.words.isEmpty
                  ? Center(
                      child: Text(prompts.wordListEmpty, style: TextStyle(fontSize: 22, locale: _lang.locale)),
                    )
                  : ListView.builder(
                      key: const Key('words_list'),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: topic.words.length,
                      itemBuilder: (context, i) => _WordRow(
                        key: _rowKeys[i],
                        word: topic.words[i],
                        baseDir: topic.baseDir,
                        lang: _lang,
                        showVi: viHints,
                        imageSize: imageSize,
                        highlighted: i == _current,
                        onTap: () => _tapRow(i),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({
    super.key,
    required this.word,
    required this.baseDir,
    required this.lang,
    required this.showVi,
    required this.imageSize,
    required this.highlighted,
    required this.onTap,
  });

  final Word word;
  final String? baseDir;
  final LanguageConfig lang;
  final bool showVi;
  final double imageSize;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reading = word.reading ?? '';
    final vi = word.vi ?? '';
    Widget line(Widget text) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: text);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: AnimatedScale(
        scale: highlighted ? 1.03 : 1.0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        child: Material(
          key: Key('word_row_${word.id}'),
          color: highlighted ? const Color(0xFFFFF3B0) : Colors.white,
          elevation: highlighted ? 6 : 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: highlighted ? AppColors.orange : Colors.transparent, width: 4),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  SizedBox(
                    width: imageSize,
                    height: imageSize,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: MediaImage(word.image, baseDir: baseDir, label: word.text),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        line(
                          Text(
                            word.text,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              color: AppColors.ink,
                              locale: lang.locale,
                            ),
                          ),
                        ),
                        if (lang.showReading && reading.isNotEmpty)
                          line(
                            Text(
                              reading,
                              key: const Key('word_reading'),
                              maxLines: 1,
                              style: const TextStyle(fontSize: 18, fontStyle: FontStyle.italic, color: Colors.black54),
                            ),
                          ),
                        if (showVi && vi.isNotEmpty)
                          line(
                            Text(
                              vi,
                              key: const Key('word_vi'),
                              maxLines: 1,
                              style: const TextStyle(fontSize: 18, color: Colors.black54),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.volume_up_rounded, size: 32, color: highlighted ? AppColors.orange : AppColors.teal),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
