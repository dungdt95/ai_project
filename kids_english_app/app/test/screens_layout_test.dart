import 'package:be_vui_tieng_anh/data/models.dart';
import 'package:be_vui_tieng_anh/features/screen_time/bedtime_sleep_screen.dart';
import 'package:be_vui_tieng_anh/features/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'review_ui_test.dart' show FakeAudio, FakeStorage, baseOverrides, profile, storageWith, word;

/// Bố cục các màn toàn trang ở nhiều cỡ màn hình (đã trừ thanh hệ thống).
const sizes = <Size>[Size(568, 320), Size(640, 360), Size(1280, 800)];

Lesson lesson(String id, int order) =>
    Lesson(id: id, order: order, newWords: const [], sentenceId: null, steps: const [], parentTip: null);

Topic bigTopic(String id, int order) => Topic(
  id: id,
  level: 1,
  order: order,
  titleEn: 'Wild Animals at the Zoo $order',
  titleVi: id,
  mapIcon: '',
  song: const Song(id: 's', title: 'Song', audio: '', cover: '', lyrics: []),
  words: [
    for (final w in ['a', 'b', 'c']) word('${id}_$w'),
  ],
  sentences: const [],
  lessons: [for (var i = 1; i <= 4; i++) lesson('${id}_l$i', i)],
  commands: const [],
);

final topics = [for (var i = 1; i <= 5; i++) bigTopic('t0$i', i)];

Future<void> pumpAt(WidgetTester tester, Size size, GoRouter router, {FakeStorage? storage}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final st = storage ?? storageWith(topics);
  await tester.pumpWidget(
    ProviderScope(
      overrides: baseOverrides(st, topics, audio: FakeAudio()),
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void expectInside(WidgetTester tester, Finder f, Size size, String what) {
  expect(f, findsWidgets, reason: 'không thấy $what');
  final r = tester.getRect(f.first);
  expect(
    r.top >= -0.5 && r.bottom <= size.height + 0.5 && r.left >= -0.5 && r.right <= size.width + 0.5,
    isTrue,
    reason: '$what nằm ngoài màn hình $size: $r',
  );
}

GoRouter router(String initial) => GoRouter(
  initialLocation: initial,
  routes: [
    GoRoute(path: '/home', builder: (_, _) => const KidHomeScreen()),
    GoRoute(
      path: '/topic/:id',
      builder: (_, s) => TopicScreen(topicId: s.pathParameters['id']!),
    ),
    GoRoute(path: '/sleep', builder: (_, _) => const BedtimeSleepScreen()),
    GoRoute(path: '/gate', builder: (_, _) => const ParentGateScreen()),
  ],
);

void main() {
  for (final size in sizes) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('Bản đồ $tag: đảo nằm trọn trong màn, nút Review/khoá không che đảo', (tester) async {
      await pumpAt(tester, size, router('/home'));
      expect(tester.takeException(), isNull);
      expectInside(tester, find.byType(ReviewStarButton), size, 'nút Review');
      expectInside(tester, find.byIcon(Icons.lock_outline), size, 'khoá phụ huynh');
      final review = tester.getRect(find.byType(ReviewStarButton));
      final islands = find.text(topics.first.titleEn);
      expectInside(tester, islands, size, 'tên đảo đầu tiên');
      // Đảo đầu tiên (ảnh + tên + sao) không bị nút Review đè.
      final firstIsland = tester.getRect(islands.first);
      expect(firstIsland.overlaps(review), isFalse, reason: 'nút Review đè lên đảo: $firstIsland / $review');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Chủ đề $tag: thấy đủ 4 bài và nút Sing Song, không cần cuộn', (tester) async {
      await pumpAt(tester, size, router('/topic/t01'));
      expect(tester.takeException(), isNull);
      for (var i = 1; i <= 4; i++) {
        // bài 1 mở (số), các bài sau khoá (ổ khoá) — đều phải nằm trọn trong màn.
        final f = i == 1 ? find.text('1') : find.byIcon(Icons.lock_rounded).at(i - 2);
        expectInside(tester, f, size, 'bài $i');
      }
      // Màn hẹp (< 600dp) nút chỉ còn biểu tượng (tooltip = nhãn) → tìm theo key.
      expectInside(tester, find.byKey(const Key('topic_song_button')), size, 'nút Sing Song');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Momo đi ngủ $tag: thấy nút cho phụ huynh', (tester) async {
      await pumpAt(tester, size, router('/sleep'));
      expect(tester.takeException(), isNull);
      expectInside(tester, find.textContaining('Chơi thêm'), size, 'nút phụ huynh');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Cổng phụ huynh $tag: không tràn', (tester) async {
      await pumpAt(
        tester,
        size,
        router('/gate'),
        storage: FakeStorage(profileList: [profile], stats: {}),
      );
      expect(tester.takeException(), isNull);
      expectInside(tester, find.text('Mở'), size, 'nút Mở');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
