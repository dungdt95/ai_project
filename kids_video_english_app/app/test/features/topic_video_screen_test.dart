import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kids_video_english/app/app.dart';
import 'package:kids_video_english/app/providers.dart';
import 'package:kids_video_english/data/progress_storage.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/topic_progress.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:kids_video_english/features/video_player/topic_video_screen.dart';
import 'package:kids_video_english/services/screen_awake.dart';
import 'package:kids_video_english/services/video_player_gateway.dart';

class FakeGateway extends VideoPlayerGateway {
  FakeGateway({this.failInit = false});

  final bool failInit;
  final ValueNotifier<VideoSnapshot> notifier = ValueNotifier(
    const VideoSnapshot(),
  );
  bool disposed = false;
  int playCalls = 0;
  int pauseCalls = 0;
  final List<Duration> seeks = [];

  @override
  ValueListenable<VideoSnapshot> get state => notifier;

  void set({
    Duration? position,
    Duration? duration,
    bool? isPlaying,
    bool? isCompleted,
  }) {
    final s = notifier.value;
    notifier.value = VideoSnapshot(
      isInitialized: true,
      isPlaying: isPlaying ?? s.isPlaying,
      isCompleted: isCompleted ?? s.isCompleted,
      position: position ?? s.position,
      duration: duration ?? s.duration,
    );
  }

  @override
  Future<void> initialize() async {
    if (failInit) throw StateError('init lỗi');
    set(duration: const Duration(seconds: 100));
  }

  @override
  Future<void> play() async {
    playCalls++;
    set(isPlaying: true, isCompleted: false);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    set(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    seeks.add(position);
    set(position: position, isCompleted: false);
  }

  @override
  Widget buildView() =>
      const ColoredBox(key: Key('fake_video'), color: Colors.blueGrey);

  @override
  Future<void> dispose() async => disposed = true;
}

class FakeScreenAwake implements ScreenAwake {
  final List<bool> calls = [];
  bool get enabled => calls.isNotEmpty && calls.last;

  @override
  Future<void> enable() async => calls.add(true);

  @override
  Future<void> disable() async => calls.add(false);
}

class CountingStorage extends InMemoryProgressStorage {
  int marks = 0;

  @override
  Future<void> markVideoWatched(String topicId) {
    marks++;
    return super.markVideoWatched(topicId);
  }
}

VideoTopic topic({String id = 't01', String? video = 'video.mp4'}) =>
    VideoTopic(
      schemaVersion: 1,
      id: id,
      order: 1,
      titleEn: 'Hello',
      titleVi: 'Xin chào',
      icon: 'images/missing.png',
      video: video,
      stickers: const ['images/stickers/a.png'],
      words: const [],
    );

class Harness {
  Harness(this.router, this.gateway, this.storage, this.container, this.awake);
  final GoRouter router;
  final FakeGateway gateway;
  final CountingStorage storage;
  final ProviderContainer container;
  final FakeScreenAwake awake;
}

Future<Harness> pumpVideo(
  WidgetTester tester, {
  VideoTopic? topicToServe,
  List<VideoTopic>? topics,
  FakeGateway? gateway,
  Size size = const Size(360, 640),
  Brightness brightness = Brightness.light,
  String location = '/topic/t01/video',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  });
  final fake = gateway ?? FakeGateway();
  final storage = CountingStorage();
  final awake = FakeScreenAwake();
  final list = topics ?? [topicToServe ?? topic()];
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('HOME')),
      ),
      GoRoute(
        path: '/topic/:id',
        builder: (_, _) => const Scaffold(body: Text('HUB')),
        routes: [
          GoRoute(
            path: 'video',
            builder: (_, s) =>
                TopicVideoScreen(topicId: s.pathParameters['id'] ?? ''),
          ),
          GoRoute(
            path: 'play',
            builder: (_, _) => const Scaffold(body: Text('PLAY')),
          ),
        ],
      ),
    ],
  );
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      topicsProvider.overrideWith((ref) async => TopicCatalog(topics: list)),
      allProgressProvider.overrideWith(
        (ref) async => const <String, TopicProgress>{},
      ),
      progressStorageProvider.overrideWith((ref) async => storage),
      videoPlayerGatewayFactoryProvider.overrideWithValue((_) => fake),
      screenAwakeProvider.overrideWithValue(awake),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: KidsVideoEnglishApp(router: router),
    ),
  );
  await tester.pumpAndSettle();
  // Vào hub rồi đẩy video để có ngăn xếp giống thật.
  router.push('/topic/t01');
  await tester.pumpAndSettle();
  router.push(location);
  await tester.pumpAndSettle();
  return Harness(router, fake, storage, container, awake);
}

double controlsOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(find.byKey(const Key('controls_opacity')))
    .opacity;

void main() {
  final platformCalls = <MethodCall>[];

  setUp(() {
    platformCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('hiển thị video, 4 nút lớn và tự phát', (tester) async {
    final h = await pumpVideo(tester);
    expect(find.byKey(const Key('fake_video')), findsOneWidget);
    expect(h.gateway.playCalls, 1);
    expect(find.byTooltip('Quay lại'), findsOneWidget);
    expect(find.byTooltip('Tua lùi 10 giây'), findsOneWidget);
    expect(find.byTooltip('Tạm dừng'), findsOneWidget);
    expect(find.byTooltip('Xem lại từ đầu'), findsOneWidget);
    for (final t in [
      'Quay lại',
      'Tua lùi 10 giây',
      'Tạm dừng',
      'Xem lại từ đầu',
    ]) {
      final size = tester.getSize(find.byTooltip(t));
      expect(size.width, greaterThanOrEqualTo(64), reason: t);
      expect(size.height, greaterThanOrEqualTo(64), reason: t);
    }
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('phát/tạm dừng', (tester) async {
    final h = await pumpVideo(tester);
    await tester.tap(find.byTooltip('Tạm dừng'));
    await tester.pump();
    expect(h.gateway.isPlaying, isFalse);
    expect(find.byTooltip('Phát'), findsOneWidget);
    await tester.tap(find.byTooltip('Phát'));
    await tester.pump();
    expect(h.gateway.isPlaying, isTrue);
  });

  testWidgets('tua lùi 10s và kẹp tại 0', (tester) async {
    final h = await pumpVideo(tester);
    h.gateway.set(position: const Duration(seconds: 30));
    await tester.pump();
    await tester.tap(find.byTooltip('Tua lùi 10 giây'));
    await tester.pump();
    expect(h.gateway.seeks.last, const Duration(seconds: 20));
    h.gateway.set(position: const Duration(seconds: 4));
    await tester.pump();
    await tester.tap(find.byTooltip('Tua lùi 10 giây'));
    await tester.pump();
    expect(h.gateway.seeks.last, Duration.zero);
  });

  testWidgets('xem lại từ đầu', (tester) async {
    final h = await pumpVideo(tester);
    h.gateway.set(position: const Duration(seconds: 50));
    await tester.pump();
    await tester.tap(find.byTooltip('Xem lại từ đầu'));
    await tester.pump();
    expect(h.gateway.seeks.last, Duration.zero);
    expect(h.gateway.isPlaying, isTrue);
  });

  testWidgets('tự ẩn nút sau 3s khi đang phát, chạm để hiện lại', (
    tester,
  ) async {
    await pumpVideo(tester);
    expect(controlsOpacity(tester), 1);
    await tester.pump(const Duration(seconds: 3, milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(controlsOpacity(tester), 0);
    await tester.tap(find.byKey(const Key('video_tap_area')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(controlsOpacity(tester), 1);
  });

  testWidgets('đang tạm dừng thì không ẩn nút', (tester) async {
    await pumpVideo(tester);
    await tester.tap(find.byTooltip('Tạm dừng'));
    await tester.pump(const Duration(seconds: 5));
    expect(controlsOpacity(tester), 1);
  });

  testWidgets('79% chưa đánh dấu, 80% đánh dấu đúng 1 lần', (tester) async {
    final h = await pumpVideo(tester);
    h.gateway.set(position: const Duration(seconds: 79));
    await tester.pump();
    expect(h.storage.marks, 0);
    h.gateway.set(position: const Duration(seconds: 80));
    await tester.pump();
    h.gateway.set(position: const Duration(seconds: 85));
    await tester.pump();
    h.gateway.set(position: const Duration(seconds: 99));
    await tester.pump();
    expect(h.storage.marks, 1);
    expect((await h.storage.get('t01')).videoWatched, isTrue);
  });

  testWidgets('phát hết: hiện nút chơi game và điều hướng đúng', (
    tester,
  ) async {
    final h = await pumpVideo(tester);
    h.gateway.set(position: const Duration(seconds: 100), isCompleted: true);
    await tester.pump();
    expect(find.text('Chơi Game kiểm tra ngay!'), findsOneWidget);
    expect(find.text('Xem lại'), findsOneWidget);
    expect(h.storage.marks, 1);
    await tester.tap(find.text('Chơi Game kiểm tra ngay!'));
    await tester.pumpAndSettle();
    expect(find.text('PLAY'), findsOneWidget);
    expect(h.gateway.disposed, isTrue);
    // Back không quay lại video đã xong.
    h.router.pop();
    await tester.pumpAndSettle();
    expect(find.text('HUB'), findsOneWidget);
  });

  testWidgets('Xem lại trên overlay phát lại từ đầu', (tester) async {
    final h = await pumpVideo(tester);
    h.gateway.set(position: const Duration(seconds: 100), isCompleted: true);
    await tester.pump();
    await tester.tap(find.text('Xem lại'));
    await tester.pump();
    expect(find.text('Chơi Game kiểm tra ngay!'), findsNothing);
    expect(h.gateway.seeks.last, Duration.zero);
  });

  testWidgets('chưa có video: fallback + Chơi Game luôn', (tester) async {
    final h = await pumpVideo(tester, topicToServe: topic(video: null));
    expect(find.text('Chủ đề này chưa có video'), findsOneWidget);
    expect(h.gateway.playCalls, 0);
    await tester.tap(find.text('Chơi Game luôn'));
    await tester.pumpAndSettle();
    expect(find.text('PLAY'), findsOneWidget);
  });

  testWidgets('khởi tạo lỗi: fallback và nút Quay lại về hub', (tester) async {
    final h = await pumpVideo(tester, gateway: FakeGateway(failInit: true));
    expect(find.text('Chủ đề này chưa có video'), findsOneWidget);
    expect(find.text('Chơi Game luôn'), findsOneWidget);
    await tester.tap(find.text('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('HUB'), findsOneWidget);
    expect(h.gateway.disposed, isTrue);
  });

  testWidgets(
    'khởi tạo lỗi: khôi phục dọc + edgeToEdge ngay, không chờ dispose',
    (tester) async {
      await pumpVideo(tester, gateway: FakeGateway(failInit: true));
      expect(find.text('Chủ đề này chưa có video'), findsOneWidget);
      // Màn video vẫn còn trên ngăn xếp (chưa dispose) mà lệnh khôi phục đã gọi.
      final orient = platformCalls.lastWhere(
        (c) => c.method == 'SystemChrome.setPreferredOrientations',
      );
      expect(orient.arguments, ['DeviceOrientation.portraitUp']);
      final mode = platformCalls.lastWhere(
        (c) => c.method == 'SystemChrome.setEnabledSystemUIMode',
      );
      expect(mode.arguments, 'SystemUiMode.edgeToEdge');
    },
  );

  testWidgets('lỗi giữa chừng khôi phục hướng màn hình ngay', (tester) async {
    final h = await pumpVideo(tester);
    platformCalls.clear();
    h.gateway.notifier.value = const VideoSnapshot(
      isInitialized: true,
      hasError: true,
    );
    await tester.pump();
    expect(
      platformCalls
          .where((c) => c.method == 'SystemChrome.setPreferredOrientations')
          .last
          .arguments,
      ['DeviceOrientation.portraitUp'],
    );
  });

  testWidgets('lỗi giữa chừng cũng ra fallback', (tester) async {
    final h = await pumpVideo(tester);
    h.gateway.notifier.value = const VideoSnapshot(
      isInitialized: true,
      hasError: true,
    );
    await tester.pump();
    expect(find.text('Chủ đề này chưa có video'), findsOneWidget);
  });

  testWidgets('chủ đề không tồn tại', (tester) async {
    await pumpVideo(
      tester,
      topics: [topic(id: 'other')],
      location: '/topic/t01/video',
    );
    expect(find.text('Không tìm thấy chủ đề'), findsOneWidget);
    expect(find.text('Về trang chủ'), findsOneWidget);
  });

  testWidgets('dispose gọi gateway.dispose và khôi phục hướng màn hình', (
    tester,
  ) async {
    final h = await pumpVideo(tester);
    expect(
      platformCalls.where(
        (c) => c.method == 'SystemChrome.setPreferredOrientations',
      ),
      isNotEmpty,
    );
    platformCalls.clear();
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(h.gateway.disposed, isTrue);
    final orient = platformCalls.lastWhere(
      (c) => c.method == 'SystemChrome.setPreferredOrientations',
    );
    expect(orient.arguments, ['DeviceOrientation.portraitUp']);
    final mode = platformCalls.lastWhere(
      (c) => c.method == 'SystemChrome.setEnabledSystemUIMode',
    );
    expect(mode.arguments, 'SystemUiMode.edgeToEdge');
  });

  testWidgets('app vào nền thì tạm dừng', (tester) async {
    final h = await pumpVideo(tester);
    for (final st in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(st);
    }
    await tester.pump();
    expect(h.gateway.pauseCalls, greaterThanOrEqualTo(1));
    expect(h.gateway.isPlaying, isFalse);
    for (final st in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(st);
    }
  });

  group('giữ màn hình sáng', () {
    testWidgets('đang phát bật; pause tắt; phát lại bật; không gọi lặp', (
      tester,
    ) async {
      final h = await pumpVideo(tester);
      expect(h.awake.calls, [true]);
      h.gateway.set(position: const Duration(seconds: 5));
      await tester.pump();
      expect(h.awake.calls, [true]);
      await tester.tap(find.byTooltip('Tạm dừng'));
      await tester.pump();
      expect(h.awake.calls, [true, false]);
      await tester.tap(find.byTooltip('Phát'));
      await tester.pump();
      expect(h.awake.calls, [true, false, true]);
    });

    testWidgets('phát xong tắt; xem lại bật', (tester) async {
      final h = await pumpVideo(tester);
      h.gateway.set(position: const Duration(seconds: 100), isCompleted: true);
      await tester.pump();
      expect(h.awake.enabled, isFalse);
      await tester.tap(find.text('Xem lại'));
      await tester.pump();
      expect(h.awake.enabled, isTrue);
    });

    testWidgets('khởi tạo lỗi không bật giữ sáng', (tester) async {
      final h = await pumpVideo(tester, gateway: FakeGateway(failInit: true));
      expect(h.awake.enabled, isFalse);
      expect(h.awake.calls.where((c) => c), isEmpty);
    });

    testWidgets('lỗi giữa chừng tắt giữ sáng', (tester) async {
      final h = await pumpVideo(tester);
      expect(h.awake.enabled, isTrue);
      h.gateway.notifier.value = const VideoSnapshot(
        isInitialized: true,
        hasError: true,
      );
      await tester.pump();
      expect(h.awake.enabled, isFalse);
    });

    testWidgets('app vào nền tắt giữ sáng', (tester) async {
      final h = await pumpVideo(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(h.awake.enabled, isFalse);
      for (final st in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(st);
      }
    });

    testWidgets('thoát màn khi đang phát thì tắt', (tester) async {
      final h = await pumpVideo(tester);
      expect(h.awake.enabled, isTrue);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(h.awake.enabled, isFalse);
      expect(h.gateway.disposed, isTrue);
    });
  });

  for (final size in [const Size(360, 640), const Size(640, 360)]) {
    for (final b in Brightness.values) {
      testWidgets('không overflow ${size.width}x${size.height} $b', (
        tester,
      ) async {
        final h = await pumpVideo(tester, size: size, brightness: b);
        expect(tester.takeException(), isNull);
        h.gateway.set(
          position: const Duration(seconds: 100),
          isCompleted: true,
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Chơi Game kiểm tra ngay!'), findsOneWidget);
      });

      testWidgets('fallback không overflow ${size.width}x${size.height} $b', (
        tester,
      ) async {
        await pumpVideo(
          tester,
          topicToServe: topic(video: null),
          size: size,
          brightness: b,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
