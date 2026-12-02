import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/format.dart';
import '../../data/content/study_models.dart';
import 'flashcard_deck.dart';
import 'learn_widgets.dart';

/// Flashcard theo bài: chạm thẻ để lật, tự phát âm khi hiện thẻ (theo Cài đặt).
class FlashcardScreen extends ConsumerWidget {
  const FlashcardScreen({super.key, required this.lessonUid});

  final String lessonUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(lessonContentProvider(lessonUid));
    return Scaffold(
      appBar: AppBar(title: const Text('Flashcard')),
      body: asyncBody(
        content,
        (c) =>
            c.vocabs.isEmpty ? const Center(child: Text('Bài này chưa có từ vựng.')) : FlashcardView(vocabs: c.vocabs),
      ),
    );
  }
}

class FlashcardView extends ConsumerStatefulWidget {
  const FlashcardView({super.key, required this.vocabs});

  final List<VocabItem> vocabs;

  @override
  ConsumerState<FlashcardView> createState() => _FlashcardViewState();
}

class _FlashcardViewState extends ConsumerState<FlashcardView> {
  late final FlashcardDeck _deck = FlashcardDeck(widget.vocabs.length);

  VocabItem get _card => widget.vocabs[_deck.index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoPlay());
  }

  /// Tự phát khi hiện thẻ; lỗi thiếu file bỏ qua im lặng (nút loa vẫn báo lỗi khi bấm tay).
  void _autoPlay() {
    if (!mounted || !ref.read(settingsProvider).autoPlayAudio) return;
    ref.read(packAudioPlayerProvider).play(_card.mediaDir, _card.row.audioPath);
  }

  void _go(bool Function() move) {
    if (move()) {
      setState(() {});
      _autoPlay();
    }
  }

  Future<void> _addAll() async {
    final items = [for (final v in widget.vocabs) (uid: v.row.uid, type: 'vocab')];
    final added = await ref.read(srsRepositoryProvider).addCards(items);
    if (mounted) showAddedSnack(context, added, items.length);
  }

  @override
  Widget build(BuildContext context) {
    final r = _card.row;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text('${_deck.index + 1} / ${_deck.count}', key: const ValueKey('card_counter')),
        ),
        Expanded(
          child: GestureDetector(
            key: const ValueKey('flashcard'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(_deck.flip),
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _deck.flipped
                      ? Column(
                          key: const ValueKey('card_back'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${r.reading} ${formatPitch(r.pitch)}',
                              style: t.headlineMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Text(r.meaningVi, style: t.titleLarge, textAlign: TextAlign.center),
                            if (r.hanViet != null && r.hanViet!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text('Hán-Việt: ${r.hanViet}', style: TextStyle(color: scheme.onSurfaceVariant)),
                            ],
                          ],
                        )
                      : Column(
                          key: const ValueKey('card_front'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(r.word, style: t.displayMedium, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            Text('Chạm để lật thẻ', style: TextStyle(color: scheme.onSurfaceVariant)),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              IconButton(
                key: const ValueKey('prev_card'),
                tooltip: 'Thẻ trước',
                onPressed: _deck.hasPrevious ? () => _go(_deck.previous) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              AudioButton(mediaDir: _card.mediaDir, audioRef: r.audioPath, tooltip: 'Nghe lại'),
              IconButton(
                key: const ValueKey('next_card'),
                tooltip: 'Thẻ kế',
                onPressed: _deck.hasNext ? () => _go(_deck.next) : null,
                icon: const Icon(Icons.chevron_right),
              ),
              AddToReviewButton(uid: r.uid, itemType: 'vocab'),
              OutlinedButton.icon(
                key: const ValueKey('add_all_cards'),
                onPressed: _addAll,
                icon: const Icon(Icons.playlist_add),
                label: const Text('Thêm cả bài'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
