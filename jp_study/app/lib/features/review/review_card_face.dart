import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/m5_providers.dart';
import '../../app/providers.dart';
import '../../core/widgets/ruby_text.dart';
import '../../data/srs/review_service.dart';

/// Nội dung một thẻ ôn: mặt trước (chỉ từ/chữ/mẫu) và mặt sau (đáp án) tuỳ [revealed].
class ReviewCardFace extends ConsumerWidget {
  const ReviewCardFace({super.key, required this.entry, required this.revealed});

  final ReviewEntry entry;
  final bool revealed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final big = Theme.of(context).textTheme.displaySmall;
    switch (entry.type) {
      case 'vocab':
        final v = ref.watch(vocabProvider(entry.uid)).asData?.value;
        if (v == null) return const _Missing();
        final r = v.row;
        return _Face(
          front: Text(r.word, key: const ValueKey('card_front'), style: big),
          back: [
            Text(r.reading, style: Theme.of(context).textTheme.headlineSmall),
            if (r.hanViet != null) Text('Hán Việt: ${r.hanViet}'),
            Text(r.meaningVi, style: Theme.of(context).textTheme.titleLarge),
            ..._example(context, v.examples),
          ],
          revealed: revealed,
        );
      case 'kanji':
        final k = ref.watch(kanjiProvider(entry.uid)).asData?.value;
        if (k == null) return const _Missing();
        return _Face(
          front: Text(k.row.character, key: const ValueKey('card_front'), style: big),
          back: [
            if (k.row.hanViet != null) Text(k.row.hanViet!, style: Theme.of(context).textTheme.headlineSmall),
            if (k.onyomi.isNotEmpty) Text('On: ${k.onyomi.join('、')}'),
            if (k.kunyomi.isNotEmpty) Text('Kun: ${k.kunyomi.join('、')}'),
            Text(k.row.meaningVi, style: Theme.of(context).textTheme.titleLarge),
            if (k.row.mnemonicVi != null) Text(k.row.mnemonicVi!),
          ],
          revealed: revealed,
        );
      case 'grammar':
        final g = ref.watch(grammarProvider(entry.uid)).asData?.value;
        if (g == null) return const _Missing();
        return _Face(
          front: RubyText(g.row.pattern, key: const ValueKey('card_front'), style: big),
          back: [
            Text(g.row.meaningVi, style: Theme.of(context).textTheme.titleLarge),
            if (g.row.structure != null) Text(g.row.structure!),
            ..._example(context, g.examples),
          ],
          revealed: revealed,
        );
      case 'note':
        final n = ref.watch(personalNoteProvider(entry.uid)).asData?.value;
        if (n == null) return const _Missing();
        return _Face(
          front: Text(n.title, key: const ValueKey('card_front'), style: big),
          back: [
            if (n.reading != null) Text(n.reading!, style: Theme.of(context).textTheme.headlineSmall),
            if (n.meaningVi != null) Text(n.meaningVi!, style: Theme.of(context).textTheme.titleLarge),
            if (n.note != null) Text(n.note!),
          ],
          revealed: revealed,
        );
      default:
        return const _Missing();
    }
  }

  List<Widget> _example(BuildContext context, List<Example> examples) => [
    if (examples.isNotEmpty) ...[
      const SizedBox(height: 8),
      RubyText(examples.first.jp, style: Theme.of(context).textTheme.titleMedium),
      Text(examples.first.vi, style: Theme.of(context).textTheme.bodySmall),
    ],
  ];
}

class _Face extends StatelessWidget {
  const _Face({required this.front, required this.back, required this.revealed});

  final Widget front;
  final List<Widget> back;
  final bool revealed;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      front,
      if (revealed) ...[
        const Divider(height: 32),
        Column(key: const ValueKey('card_back'), spacing: 6, children: back),
      ],
    ],
  );
}

class _Missing extends StatelessWidget {
  const _Missing();

  @override
  Widget build(BuildContext context) => const Text('Nội dung không còn');
}
