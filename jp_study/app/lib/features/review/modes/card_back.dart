import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../../core/widgets/ruby_text.dart';
import '../../../data/content/study_models.dart';
import '../../../data/progress_db/progress_database.dart' show PersonalNoteRow;

/// Nội dung mặt sau của từng loại thẻ (dùng chung cho các chế độ). `withHead`: thêm dòng từ/mẫu ở đầu
/// (chế độ nghe/điền khuyết không hiện từ ở mặt trước nên mặt sau phải hiện).
List<Widget> vocabBack(BuildContext context, VocabItem v, {bool withHead = false, bool withExample = true}) {
  final r = v.row;
  final t = Theme.of(context).textTheme;
  return [
    if (withHead) Text(r.word, style: t.displaySmall),
    Text(r.reading, style: t.headlineSmall),
    if (r.hanViet != null) Text('Hán Việt: ${r.hanViet}'),
    Text(r.meaningVi, style: t.titleLarge),
    if (withExample) ...exampleBlock(context, v.examples),
  ];
}

List<Widget> kanjiBack(BuildContext context, KanjiItem k) {
  final t = Theme.of(context).textTheme;
  return [
    if (k.row.hanViet != null) Text(k.row.hanViet!, style: t.headlineSmall),
    if (k.onyomi.isNotEmpty) Text('On: ${k.onyomi.join('、')}'),
    if (k.kunyomi.isNotEmpty) Text('Kun: ${k.kunyomi.join('、')}'),
    Text(k.row.meaningVi, style: t.titleLarge),
    if (k.row.mnemonicVi != null) Text(k.row.mnemonicVi!),
  ];
}

List<Widget> grammarBack(BuildContext context, GrammarItem g, {bool withHead = false, bool withExample = true}) {
  final t = Theme.of(context).textTheme;
  return [
    if (withHead) RubyText(g.row.pattern, style: t.headlineSmall),
    Text(g.row.meaningVi, style: t.titleLarge),
    if (g.row.structure != null) Text(g.row.structure!),
    if (withExample) ...exampleBlock(context, g.examples),
  ];
}

List<Widget> noteBack(BuildContext context, PersonalNoteRow n) {
  final t = Theme.of(context).textTheme;
  return [
    if (n.reading != null) Text(n.reading!, style: t.headlineSmall),
    if (n.meaningVi != null) Text(n.meaningVi!, style: t.titleLarge),
    if (n.note != null) Text(n.note!),
  ];
}

/// Ví dụ đầu tiên (ruby + nghĩa) như mặt sau cũ.
List<Widget> exampleBlock(BuildContext context, List<Example> examples) => [
  if (examples.isNotEmpty) ...[
    const SizedBox(height: 8),
    RubyText(examples.first.jp, style: Theme.of(context).textTheme.titleMedium),
    Text(examples.first.vi, style: Theme.of(context).textTheme.bodySmall),
  ],
];
