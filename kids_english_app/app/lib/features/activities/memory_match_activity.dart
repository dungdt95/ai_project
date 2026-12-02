import 'package:flutter/material.dart';

import '../../core/fit_content.dart';

import 'package:flutter_animate/flutter_animate.dart';

import '../../core/media.dart';
import '../../data/languages.dart';
import '../../data/models.dart';

class _CardItem {
  _CardItem({required this.word, required this.id});
  final Word word;
  final int id;
  bool isFaceUp = false;
  bool isMatched = false;
}

class MemoryMatchActivity extends StatefulWidget {
  const MemoryMatchActivity({
    super.key,
    required this.words,
    required this.baseDir,
    required this.onFinished,
    required this.playAudio,
    this.wordBaseDirs,
    this.lang = kEnglish,
  });

  final List<Word> words;
  final String? baseDir;

  /// Thư mục gói theo từng từ (ôn tập đa chủ đề). null → dùng [baseDir]; giá trị null = built-in.
  final Map<String, String?>? wordBaseDirs;

  /// Ngôn ngữ đang học: câu của Momo và locale vẽ chữ (chốt một lần khi mở hoạt động).
  final LanguageConfig lang;
  final VoidCallback onFinished;
  final void Function(String? path, String text) playAudio;

  @override
  State<MemoryMatchActivity> createState() => _MemoryMatchActivityState();
}

class _MemoryMatchActivityState extends State<MemoryMatchActivity> {
  LanguagePrompts get _p => widget.lang.prompts;

  String? _dirFor(Word w) => widget.wordBaseDirs != null ? widget.wordBaseDirs![w.id] : widget.baseDir;

  late List<_CardItem> _cards;
  _CardItem? _firstSelected;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final list = <_CardItem>[];
    int idCounter = 0;
    for (final w in widget.words.take(3)) {
      list.add(_CardItem(word: w, id: idCounter++));
      list.add(_CardItem(word: w, id: idCounter++));
    }
    list.shuffle();
    _cards = list;
  }

  void _onCardTap(_CardItem card) {
    if (_busy || card.isFaceUp || card.isMatched) return;

    setState(() => card.isFaceUp = true);
    widget.playAudio(card.word.audio, card.word.text);

    if (_firstSelected == null) {
      _firstSelected = card;
    } else {
      final first = _firstSelected!;
      _firstSelected = null;
      if (first.word.id == card.word.id) {
        // Matched!
        widget.playAudio(null, _p.fill(_p.memoryMatch, card.word.text));
        setState(() {
          first.isMatched = true;
          card.isMatched = true;
        });
        if (_cards.every((c) => c.isMatched)) {
          Future.delayed(1000.ms, widget.onFinished);
        }
      } else {
        // Not matched
        _busy = true;
        Future.delayed(900.ms, () {
          if (!mounted) return;
          setState(() {
            first.isFaceUp = false;
            card.isFaceUp = false;
            _busy = false;
          });
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FitContent(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _p.memoryTitle,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF3D2C2E),
                locale: widget.lang.locale,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: _cards.map((card) {
                return GestureDetector(
                  onTap: () => _onCardTap(card),
                  child: AnimatedContainer(
                    duration: 300.ms,
                    width: 105,
                    height: 105,
                    decoration: BoxDecoration(
                      color: card.isMatched
                          ? const Color(0xFFE8F5E9)
                          : (card.isFaceUp ? Colors.white : const Color(0xFFFF9F1C)),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: card.isMatched ? const Color(0xFF4CAF50) : const Color(0xFF3D2C2E),
                        width: 3,
                      ),
                      boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3))],
                    ),
                    child: Center(
                      child: card.isFaceUp || card.isMatched
                          ? Padding(
                              padding: const EdgeInsets.all(8),
                              child: MediaImage(card.word.image, baseDir: _dirFor(card.word), label: card.word.text),
                            )
                          : const Text('❓', style: TextStyle(fontSize: 38)),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
