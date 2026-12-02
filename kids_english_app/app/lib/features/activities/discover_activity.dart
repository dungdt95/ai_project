import 'package:flutter/material.dart';

import '../../core/fit_content.dart';

import 'package:flutter_animate/flutter_animate.dart';

import '../../core/media.dart';
import '../../data/languages.dart';
import '../../data/models.dart';

class DiscoverActivity extends StatefulWidget {
  const DiscoverActivity({
    super.key,
    required this.words,
    required this.baseDir,
    required this.onFinished,
    required this.playAudio,
    this.showViHint = false,
    this.lang = kEnglish,
  });

  final List<Word> words;
  final String? baseDir;
  final VoidCallback onFinished;
  final void Function(String? path, String text, {String? viText}) playAudio;
  final bool showViHint;

  /// Ngôn ngữ đang học: quyết định locale vẽ chữ và có hiện dòng phiên âm không.
  final LanguageConfig lang;

  @override
  State<DiscoverActivity> createState() => _DiscoverActivityState();
}

class _DiscoverActivityState extends State<DiscoverActivity> {
  final _page = PageController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _speakCurrent());
  }

  void _speakCurrent() {
    if (widget.words.isEmpty) return;
    final w = widget.words[_index];
    widget.playAudio(w.audio, w.text, viText: w.vi);
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.words.isEmpty) return const SizedBox.shrink();
    final last = _index == widget.words.length - 1;

    return Stack(
      children: [
        PageView.builder(
          controller: _page,
          itemCount: widget.words.length,
          onPageChanged: (i) {
            setState(() => _index = i);
            _speakCurrent();
          },
          itemBuilder: (ctx, i) {
            final w = widget.words[i];
            return FitContent(
              // chừa chỗ cho nút "tiếp" ở góc phải
              padding: const EdgeInsets.fromLTRB(16, 8, 104, 8),
              designWidth: 560,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: GestureDetector(
                    onTap: () => widget.playAudio(w.audio, w.text, viText: w.vi),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 16, offset: Offset(0, 6))],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 140,
                            width: 140,
                            child: MediaImage(w.image, baseDir: widget.baseDir, label: w.text),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Từ dài (Strawberry, アイスクリーム…) tự co trên một dòng thay vì tràn khung.
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    w.text,
                                    style: TextStyle(
                                      fontSize: 42,
                                      fontWeight: FontWeight.w900,
                                      color: const Color(0xFF3D2C2E),
                                      locale: widget.lang.locale,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Icon(Icons.volume_up_rounded, color: Color(0xFFFF9F1C), size: 34),
                            ],
                          ),
                          if (widget.lang.showReading && (w.reading ?? '').isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              w.reading!,
                              key: const Key('word_reading'),
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
                            ),
                          ],
                          if (widget.showViHint && w.vi != null && w.vi!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              w.vi!,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2EC4B6),
                              ),
                            ),
                          ],
                          if (w.sentence.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              w.sentence,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade700,
                                locale: widget.lang.locale,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        Positioned(
          bottom: 24,
          right: 32,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2EC4B6),
              shape: const CircleBorder(),
              padding: const EdgeInsets.all(20),
            ),
            onPressed: () {
              if (!last) {
                _page.nextPage(duration: 300.ms, curve: Curves.easeOut);
              } else {
                widget.onFinished();
              }
            },
            child: Icon(last ? Icons.check_rounded : Icons.arrow_forward_rounded, size: 40),
          ),
        ),
      ],
    );
  }
}
