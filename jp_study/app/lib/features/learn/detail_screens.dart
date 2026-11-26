import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/format.dart';
import 'learn_widgets.dart';

/// Chi tiết từ vựng: chữ Hán, cách đọc, trọng âm, Hán-Việt, từ loại, nghĩa, ví dụ ruby + audio.
class VocabDetailScreen extends ConsumerWidget {
  const VocabDetailScreen({super.key, required this.vocabUid});

  final String vocabUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(vocabProvider(vocabUid));
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết từ')),
      body: asyncBody(v, (item) {
        final r = item.row;
        final t = Theme.of(context).textTheme;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(r.word, key: const ValueKey('vocab_word'), style: t.displayMedium),
                ),
                AudioButton(mediaDir: item.mediaDir, audioRef: r.audioPath, tooltip: 'Nghe từ'),
              ],
            ),
            Text('${r.reading}  ${formatPitch(r.pitch)}', key: const ValueKey('vocab_reading'), style: t.titleLarge),
            const SizedBox(height: 12),
            InfoRow('Nghĩa', r.meaningVi),
            InfoRow('Hán-Việt', r.hanViet),
            InfoRow('Từ loại', r.pos),
            const SizedBox(height: 8),
            AddToReviewButton(uid: r.uid, itemType: 'vocab'),
            if (item.examples.isNotEmpty) ...[
              const Divider(height: 32),
              Text('Ví dụ', style: t.titleMedium),
              for (final e in item.examples) ExampleTile(example: e, mediaDir: item.mediaDir),
            ],
          ],
        );
      }),
    );
  }
}

/// Chi tiết Kanji (đơn giản): âm On/Kun, số nét, Hán-Việt, nghĩa.
class KanjiDetailScreen extends ConsumerWidget {
  const KanjiDetailScreen({super.key, required this.kanjiUid});

  final String kanjiUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(kanjiProvider(kanjiUid));
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết Kanji')),
      body: asyncBody(v, (item) {
        final r = item.row;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Text(r.character, key: const ValueKey('kanji_char'), style: const TextStyle(fontSize: 96)),
            ),
            const SizedBox(height: 8),
            InfoRow('Nghĩa', r.meaningVi),
            InfoRow('Hán-Việt', r.hanViet),
            InfoRow('Âm On', item.onyomi.join('、')),
            InfoRow('Âm Kun', item.kunyomi.join('、')),
            InfoRow('Số nét', r.strokes?.toString()),
            InfoRow('Bộ thủ', item.radicals.join(' ')),
            InfoRow('Mẹo nhớ', r.mnemonicVi),
            const SizedBox(height: 8),
            AddToReviewButton(uid: r.uid, itemType: 'kanji'),
          ],
        );
      }),
    );
  }
}

/// Chi tiết ngữ pháp: pattern, cấu trúc, nghĩa, giải thích, khung so sánh mẫu dễ nhầm, ví dụ.
class GrammarDetailScreen extends ConsumerWidget {
  const GrammarDetailScreen({super.key, required this.grammarUid});

  final String grammarUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(grammarProvider(grammarUid));
    return Scaffold(
      appBar: AppBar(title: const Text('Ngữ pháp')),
      body: asyncBody(v, (item) {
        final r = item.row;
        final t = Theme.of(context).textTheme;
        final scheme = Theme.of(context).colorScheme;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(r.pattern, key: const ValueKey('grammar_pattern'), style: t.headlineMedium),
            const SizedBox(height: 8),
            InfoRow('Cấu trúc', r.structure),
            InfoRow('Nghĩa', r.meaningVi),
            if (r.usageNotes != null && r.usageNotes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Giải thích', style: t.titleMedium),
              const SizedBox(height: 4),
              Text(r.usageNotes!, key: const ValueKey('grammar_usage'), style: t.bodyLarge),
            ],
            if (r.compareNotes != null && r.compareNotes!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                key: const ValueKey('grammar_compare'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.compare_arrows, color: scheme.onTertiaryContainer),
                        const SizedBox(width: 8),
                        Text(
                          'So sánh mẫu dễ nhầm',
                          style: t.titleSmall?.copyWith(color: scheme.onTertiaryContainer, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(r.compareNotes!, style: TextStyle(color: scheme.onTertiaryContainer)),
                  ],
                ),
              ),
            ],
            if (item.examples.isNotEmpty) ...[
              const Divider(height: 32),
              Text('Ví dụ', style: t.titleMedium),
              for (final e in item.examples) ExampleTile(example: e, mediaDir: item.mediaDir),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                AddToReviewButton(uid: r.uid, itemType: 'grammar'),
                OutlinedButton.icon(
                  key: const ValueKey('grammar_exercises'),
                  onPressed: () => context.push(Routes.exercises('grammar', r.uid)),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Làm bài tập'),
                ),
              ],
            ),
          ],
        );
      }),
    );
  }
}
