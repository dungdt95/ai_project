import 'package:jpack_core/jpack_core.dart' show Example;

import '../../core/clock.dart';
import '../content/content_repository.dart';
import '../content/study_models.dart';
import '../mistakes/mistake_repository.dart';
import '../progress_db/progress_database.dart';
import 'commute_models.dart';
import 'commute_playlist_builder.dart';

/// Gom mục học cho playlist Nghe rảnh tay. Chỉ ĐỌC `srs_cards`/`mistake_bank`; không ghi gì
/// (nghe thụ động không phải ôn FSRS — DEV_RULES §8.1).
class CommuteRepository {
  CommuteRepository({required this.progress, required this.content, required this.mistakes, required this.clock});

  final ProgressDatabase progress;
  final ContentRepository content;
  final MistakeRepository mistakes;
  final Clock clock;

  Future<List<CommuteCard>> _cards() async => [
    for (final r in await progress.select(progress.srsCards).get())
      CommuteCard(uid: r.itemUid, type: r.itemType, lapses: r.lapses, dueAt: r.dueAt),
  ];

  /// Mục của [source]; [lessonUid] bắt buộc với [CommuteSource.lesson]. Thứ tự tất định.
  Future<List<CommuteItem>> items(CommuteSource source, {String? lessonUid}) async {
    switch (source) {
      case CommuteSource.lesson:
        final lesson = lessonUid == null ? null : await content.lessonContent(lessonUid);
        if (lesson == null) return const [];
        return [for (final v in lesson.vocabs) _vocab(v), for (final g in lesson.grammars) _grammar(g)];
      case CommuteSource.forgetful:
        final mistakeUids = {for (final m in await mistakes.unresolved()) ...MistakeRepository.itemUidsOf(m)};
        final uids = pickForgetfulUids(await _cards(), mistakeUids);
        return [
          for (final i in await _resolve(uids))
            if (i.hasAudioRef) i,
        ];
      case CommuteSource.due:
        return _resolve(pickDueUids(await _cards(), clock.nowMs()));
    }
  }

  /// uid → mục (giữ thứ tự [uids]); bỏ uid không còn hoặc thuộc gói đang tắt. Dừng khi đủ [commuteMaxItems] * 2
  /// để không nạp hàng nghìn mục khi chỉ dùng 40.
  Future<List<CommuteItem>> _resolve(List<String> uids) async {
    final out = <CommuteItem>[];
    for (final uid in uids) {
      if (out.length >= commuteMaxItems * 2) break;
      final v = await content.vocab(uid);
      if (v != null) {
        out.add(_vocab(v));
        continue;
      }
      final g = await content.grammar(uid);
      if (g != null) out.add(_grammar(g));
    }
    return out;
  }

  static String? _exampleAudio(List<Example> examples) {
    for (final e in examples) {
      if (e.audioRef != null && e.audioRef!.isNotEmpty) return e.audioRef;
    }
    return null;
  }

  static CommuteItem _vocab(VocabItem v) => CommuteItem(
    uid: v.row.uid,
    type: 'vocab',
    label: v.row.word,
    meaningVi: v.row.meaningVi,
    mediaDir: v.mediaDir,
    wordAudioRef: v.row.audioPath,
    exampleAudioRef: _exampleAudio(v.examples),
  );

  static CommuteItem _grammar(GrammarItem g) => CommuteItem(
    uid: g.row.uid,
    type: 'grammar',
    label: g.row.pattern,
    meaningVi: g.row.meaningVi,
    mediaDir: g.mediaDir,
    exampleAudioRef: _exampleAudio(g.examples),
  );
}
