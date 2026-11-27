import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'pack_fixtures.dart';

/// Biến nguồn gói mẫu thành "gói cũ" (trước M10): bỏ 4 trường mở rộng của ngữ pháp và `highlight` của ví dụ.
void stripGrammarExtras(Directory src) {
  editJson(src, 'data/grammar.json', (json) {
    for (final g in (json! as List).cast<Map<String, Object?>>()) {
      for (final k in ['dialogue', 'morph_steps', 'common_mistakes', 'mini_drills']) {
        g.remove(k);
      }
      for (final e in (g['examples']! as List).cast<Map<String, Object?>>()) {
        e.remove('highlight');
      }
    }
    return json;
  });
}

/// Cài gói mẫu dạng "gói cũ" (không có trường ngữ pháp mới) để test luồng 3 tab M8.
Future<void> installLegacySample(WidgetTester tester, TestEnv env) async {
  await tester.runAsync(() async => env.importer.install(await env.buildSample(mutate: stripGrammarExtras)));
}
