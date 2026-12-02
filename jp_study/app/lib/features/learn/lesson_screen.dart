import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../data/content/study_models.dart';
import 'learn_widgets.dart';

/// Bài học: 3 tab Từ vựng / Kanji / Ngữ pháp + lối vào flashcard, bài tập, thêm cả bài vào ôn tập.
class LessonScreen extends ConsumerWidget {
  const LessonScreen({super.key, required this.lessonUid});

  final String lessonUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(lessonContentProvider(lessonUid));
    return Scaffold(
      appBar: AppBar(title: Text(content.asData?.value?.lesson.title ?? 'Bài học')),
      body: asyncBody(content, (c) => _LessonBody(content: c)),
    );
  }
}

class _LessonBody extends ConsumerWidget {
  const _LessonBody({required this.content});

  final LessonContent content;

  Future<void> _addAll(BuildContext context, WidgetRef ref) async {
    final items = [
      for (final v in content.vocabs) (uid: v.row.uid, type: 'vocab'),
      for (final k in content.kanjis) (uid: k.row.uid, type: 'kanji'),
      for (final g in content.grammars) (uid: g.row.uid, type: 'grammar'),
    ];
    final added = await ref.read(srsRepositoryProvider).addCards(items);
    if (context.mounted) showAddedSnack(context, added, items.length);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = content.lesson.uid;
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('open_flashcards'),
                  onPressed: content.vocabs.isEmpty ? null : () => context.push(Routes.flashcards(uid)),
                  icon: const Icon(Icons.style_outlined),
                  label: const Text('Flashcard'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('open_exercises'),
                  onPressed: content.grammars.isEmpty ? null : () => context.push(Routes.exercises('lesson', uid)),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Bài tập'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('add_all_lesson'),
                  onPressed: () => _addAll(context, ref),
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('Thêm cả bài'),
                ),
              ],
            ),
          ),
          TabBar(
            tabs: [
              Tab(text: 'Từ vựng (${content.vocabs.length})'),
              Tab(text: 'Kanji (${content.kanjis.length})'),
              Tab(text: 'Ngữ pháp (${content.grammars.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _list(content.vocabs.isEmpty, 'Bài này chưa có từ vựng.', [
                  for (final v in content.vocabs)
                    ListTile(
                      key: ValueKey('vocab_${v.row.uid}'),
                      title: Text('${v.row.word}  ${v.row.reading}', style: const TextStyle(fontSize: 18)),
                      subtitle: Text(v.row.meaningVi),
                      trailing: AudioButton(mediaDir: v.mediaDir, audioRef: v.row.audioPath),
                      onTap: () => context.push(Routes.vocab(v.row.uid)),
                    ),
                ]),
                _list(content.kanjis.isEmpty, 'Bài này chưa có Kanji.', [
                  for (final k in content.kanjis)
                    ListTile(
                      key: ValueKey('kanji_${k.row.uid}'),
                      leading: Text(k.row.character, style: const TextStyle(fontSize: 32)),
                      title: Text([if (k.row.hanViet != null) k.row.hanViet!, k.row.meaningVi].join(' · ')),
                      subtitle: Text([...k.onyomi, ...k.kunyomi].join('、')),
                      onTap: () => context.push(Routes.kanji(k.row.uid)),
                    ),
                ]),
                _list(content.grammars.isEmpty, 'Bài này chưa có ngữ pháp.', [
                  for (final g in content.grammars)
                    ListTile(
                      key: ValueKey('grammar_${g.row.uid}'),
                      title: Text(g.row.pattern, style: const TextStyle(fontSize: 18)),
                      subtitle: Text(g.row.meaningVi),
                      onTap: () => context.push(Routes.grammar(g.row.uid)),
                    ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(bool empty, String emptyText, List<Widget> children) =>
      empty ? Center(child: Text(emptyText)) : ListView(children: children);
}
