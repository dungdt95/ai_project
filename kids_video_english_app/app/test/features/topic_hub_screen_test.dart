import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/topic_progress.dart';

import 'feature_test_helpers.dart';

Future<TopicCatalog> _catalog() async =>
    TopicCatalog(topics: [fakeTopic('t01_hello')]);

void main() {
  testWidgets('2 nút lớn >= 120dp điều hướng đúng', (tester) async {
    final router = await pumpApp(
      tester,
      catalog: _catalog,
      location: '/topic/t01_hello',
    );
    expect(
      tester.getSize(find.byKey(const Key('hub_video'))).height,
      greaterThanOrEqualTo(120),
    );
    expect(
      tester.getSize(find.byKey(const Key('hub_play'))).height,
      greaterThanOrEqualTo(120),
    );

    await tester.tap(find.byKey(const Key('hub_video')));
    await tester.pumpAndSettle();
    expect(currentUri(router), '/topic/t01_hello/video');
    router.pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('hub_play')));
    await tester.pumpAndSettle();
    expect(currentUri(router), '/topic/t01_hello/play');
  });

  testWidgets('4 nút game lẻ điều hướng kèm tham số game', (tester) async {
    final router = await pumpApp(
      tester,
      catalog: _catalog,
      location: '/topic/t01_hello',
    );
    for (final g in ['tapFind', 'balloonPop', 'feedMomo', 'memoryMatch']) {
      final finder = find.byKey(Key('game_$g'));
      expect(tester.getSize(finder).height, greaterThanOrEqualTo(64));
      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(currentUri(router), '/topic/t01_hello/play?game=$g');
      router.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('hiện sao và đã xem; nút về quay lại Home', (tester) async {
    final router = await pumpApp(
      tester,
      catalog: _catalog,
      progress: {
        't01_hello': const TopicProgress(videoWatched: true, bestStars: 3),
      },
    );
    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();
    expect(currentUri(router), '/topic/t01_hello');
    // Hub có 3 sao sáng; thẻ Home bên dưới cũng còn trong cây nên chỉ kiểm nhãn Hub.
    expect(find.text('Đã xem video'), findsOneWidget);
    await tester.tap(find.byKey(const Key('hub_back')));
    await tester.pumpAndSettle();
    expect(currentUri(router), '/');
  });

  testWidgets('chủ đề không tồn tại -> màn lỗi thân thiện, về Home', (
    tester,
  ) async {
    final router = await pumpApp(
      tester,
      catalog: _catalog,
      location: '/topic/khong_co',
    );
    expect(find.text('Không tìm thấy chủ đề'), findsOneWidget);
    await tester.tap(find.text('Về trang chủ'));
    await tester.pumpAndSettle();
    expect(currentUri(router), '/');
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('lỗi tải -> Thử lại', (tester) async {
    var calls = 0;
    await pumpApp(
      tester,
      catalog: () async {
        calls++;
        if (calls == 1) throw Exception('x');
        return TopicCatalog(topics: [fakeTopic('t01_hello')]);
      },
      location: '/topic/t01_hello',
    );
    expect(find.text('Thử lại'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Xem Video'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    for (final size in const [Size(360, 640), Size(640, 360)]) {
      testWidgets('Hub không overflow ${size.width}x${size.height} ${b.name}', (
        tester,
      ) async {
        await pumpApp(
          tester,
          catalog: _catalog,
          progress: {
            't01_hello': const TopicProgress(videoWatched: true, bestStars: 3),
          },
          location: '/topic/t01_hello',
          size: size,
          brightness: b,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Chơi Game'), findsOneWidget);
      });
    }
  }
}
