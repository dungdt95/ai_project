import 'dart:convert';
import 'dart:io';

import 'package:be_vui_tieng_anh/data/content_repository.dart';
import 'package:be_vui_tieng_anh/data/models.dart';
import 'package:be_vui_tieng_anh/data/pack_installer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nguồn 25 chủ đề tiếng Nhật (content_packs/ja_*): hợp lệ, đúng ngôn ngữ, đủ giọng đọc.
/// Ảnh còn thiếu (từ 🆕 chưa vẽ) được phép — xem docs/BAO_CAO_NOI_DUNG_TIENG_NHAT.md.
void main() {
  final dirs = Directory('../content_packs')
      .listSync()
      .whereType<Directory>()
      .where((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last.startsWith('ja_'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('có đủ 25 chủ đề tiếng Nhật ja_t01..ja_t25', () {
    expect(dirs.length, 25);
  });

  test('mỗi chủ đề: lang ja, validateTopic sạch, id không trùng, không Kanji, có reading, đủ audio', () {
    final kanji = RegExp(r'[一-鿿]');
    final ids = <String>{};
    var words = 0;
    for (final d in dirs) {
      final j = jsonDecode(File('${d.path}/topic.json').readAsStringSync()) as Map<String, dynamic>;
      final t = Topic.fromJson(j, baseDir: d.path);
      expect(t.lang, 'ja', reason: t.id);
      expect(validateTopic(t), isEmpty, reason: t.id);
      expect(t.lessons.length, 4, reason: t.id);
      for (final w in t.words) {
        words++;
        expect(ids.add(w.id), isTrue, reason: 'trùng id ${w.id}');
        expect(w.reading, isNotNull, reason: w.id);
        expect(kanji.hasMatch(w.text) || kanji.hasMatch(w.sentence), isFalse, reason: '${w.id}: ${w.text} / ${w.sentence}');
      }
      final refs = RegExp(r'"((?:images|audio)/[^"]+)"').allMatches(jsonEncode(j)).map((m) => m.group(1)!).toSet();
      for (final r in refs.where((r) => r.startsWith('audio/'))) {
        expect(r.startsWith('audio/instructions/') && !r.startsWith('audio/instructions/ja/'), isFalse,
            reason: '${t.id} dùng audio hướng dẫn tiếng Anh: $r');
        expect(File('${d.path}/$r').existsSync(), isTrue, reason: '${t.id} thiếu $r');
      }
      expect(File('${d.path}/${t.mapIcon}').existsSync(), isTrue, reason: '${t.id} thiếu map_icon');
    }
    expect(words, 266);
  });
  test('docs/packs: 25 gói ja có lang ja trong index, cài được qua PackInstaller', () async {
    final index = jsonDecode(File('../docs/packs/index.json').readAsStringSync()) as Map<String, dynamic>;
    final ja = [for (final p in index['packs'] as List) if ((p as Map)['lang'] == 'ja') p];
    expect(ja.length, 25);
    final tmp = await Directory.systemTemp.createTemp('ja_packs_');
    try {
      final installer = PackInstaller(tmp);
      for (final p in ja) {
        final bytes = await File('../docs/packs/${p['file']}').readAsBytes();
        final t = await installer.install(bytes);
        expect(t.id, p['id']);
        expect(t.lang, 'ja');
      }
      final loaded = await FileContentSource(tmp).loadTopics();
      expect(loaded.where((t) => t.lang == 'ja').length, 25);
    } finally {
      await tmp.delete(recursive: true);
    }
  });
}
