import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/topic_progress.dart';
import 'package:kids_video_english/features/parent_zone/parent_zone_screen.dart';

import 'feature_test_helpers.dart';

TopicCatalog _twoTopics() => TopicCatalog(
  topics: [
    fakeTopic('t01_hello', order: 1, en: 'Hello'),
    fakeTopic('t02_colors', order: 2, en: 'Colors'),
  ],
  issues: const ['Gói "x" bị hỏng.'],
);

void main() {
  testWidgets('hiện thẻ chủ đề, sao, nhãn đã xem; không lộ issues', (
    tester,
  ) async {
    await pumpApp(
      tester,
      catalog: () async => _twoTopics(),
      progress: {
        't01_hello': const TopicProgress(videoWatched: true, bestStars: 2),
      },
    );
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Colors'), findsOneWidget);
    expect(find.text('Xin chào t01_hello'), findsOneWidget);
    // t01: 2 sao sáng + 1 viền; t02: 0 sao sáng.
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(4));
    expect(find.byIcon(Icons.visibility_rounded), findsOneWidget);
    expect(find.textContaining('bị hỏng'), findsNothing);
  });

  testWidgets('nhấn thẻ mở Hub', (tester) async {
    final router = await pumpApp(tester, catalog: () async => _twoTopics());
    await tester.tap(find.text('Colors'));
    await tester.pumpAndSettle();
    expect(currentUri(router), '/topic/t02_colors');
  });

  testWidgets('trạng thái trống có lời nhắn và hướng dẫn', (tester) async {
    await pumpApp(tester, catalog: () async => const TopicCatalog(topics: []));
    expect(find.text('Nhờ bố mẹ nạp chủ đề nhé!'), findsOneWidget);
    expect(find.textContaining('Góc phụ huynh'), findsOneWidget);
  });

  testWidgets('trạng thái lỗi có nút Thử lại', (tester) async {
    var calls = 0;
    await pumpApp(
      tester,
      catalog: () async {
        calls++;
        if (calls == 1) throw Exception('hỏng');
        return _twoTopics();
      },
    );
    expect(find.text('Ôi, có lỗi rồi!'), findsOneWidget);
    expect(find.textContaining('hỏng'), findsNothing);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('trạng thái đang tải hiện vòng xoay', (tester) async {
    final never = Completer<TopicCatalog>();
    await pumpApp(tester, catalog: () => never.future, settle: false);
    await tester.pump();
    expect(find.text('Hello'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNWidgets(2));
  });

  testWidgets('giữ < 3 giây không mở Góc phụ huynh', (tester) async {
    final router = await pumpApp(tester, catalog: () async => _twoTopics());
    final g = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.lock_rounded)),
    );
    await tester.pump(const Duration(seconds: 2));
    await g.up();
    await tester.pumpAndSettle();
    expect(currentUri(router), '/');
    expect(find.byType(ParentZoneScreen), findsNothing);
  });

  testWidgets('giữ >= 3 giây mở /parent', (tester) async {
    final router = await pumpApp(tester, catalog: () async => _twoTopics());
    final g = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.lock_rounded)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3100));
    await g.up();
    await tester.pumpAndSettle();
    expect(currentUri(router), '/parent');
    expect(find.byType(ParentZoneScreen), findsOneWidget);
  });

  for (final b in Brightness.values) {
    for (final size in const [Size(360, 640), Size(640, 360)]) {
      testWidgets('không overflow ${size.width}x${size.height} ${b.name}', (
        tester,
      ) async {
        await pumpApp(
          tester,
          catalog: () async => TopicCatalog(
            topics: [
              for (var i = 0; i < 6; i++)
                fakeTopic('t0$i', order: i, en: 'A very long topic name $i'),
            ],
          ),
          progress: {
            't00': const TopicProgress(videoWatched: true, bestStars: 3),
          },
          size: size,
          brightness: b,
        );
        expect(tester.takeException(), isNull);
        await pumpApp(
          tester,
          catalog: () async => const TopicCatalog(topics: []),
          size: size,
          brightness: b,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
