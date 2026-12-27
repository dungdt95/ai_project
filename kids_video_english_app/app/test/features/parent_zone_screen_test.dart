import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kids_video_english/app/app.dart';
import 'package:kids_video_english/app/providers.dart';
import 'package:kids_video_english/app/router.dart';
import 'package:kids_video_english/data/pack_installer.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/topic_progress.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:kids_video_english/services/pack_file_picker.dart';
import 'package:path/path.dart' as p;

import '../domain/test_topics.dart';
import 'feature_test_helpers.dart';

class FakePicker implements PackFilePicker {
  FakePicker(this.path, {this.throwOnPick = false});
  String? path;
  final bool throwOnPick;
  int picks = 0;
  int clears = 0;

  @override
  Future<String?> pickPackFile() async {
    picks++;
    if (throwOnPick) throw StateError('plugin lỗi');
    return path;
  }

  @override
  Future<void> clearTemporaryFiles() async => clears++;
}

/// Installer có thể giữ lại lệnh cài để kiểm tra chặn đồng thời.
class GatedInstaller extends PackInstaller {
  GatedInstaller(super.root) : super(runInIsolate: false);
  final gate = Completer<void>();
  int installs = 0;

  @override
  Future<VideoTopic> installFromFile(String path) async {
    installs++;
    await gate.future;
    return super.installFromFile(path);
  }
}

String writePack(Directory dir, String name, {Map<String, Object?>? json}) {
  final j = json ?? validTopicJson();
  final t = VideoTopic.fromJson(j);
  final a = Archive();
  void add(String n, List<int> b) => a.add(ArchiveFile(n, b.length, b));
  add('topic.json', utf8.encode(jsonEncode(j)));
  add(t.icon, [1]);
  if (t.video != null) add(t.video!, [1, 2, 3]);
  for (final s in t.stickers) {
    add(s, [4]);
  }
  for (final w in t.words) {
    add(w.image, [5]);
    add(w.audio!, [6]);
  }
  final path = p.join(dir.path, name);
  File(path).writeAsBytesSync(ZipEncoder().encode(a));
  return path;
}

late Directory tmp;
late Directory packsRoot;

late GoRouter router;

/// Provider đọc file thật nên cần xen kẽ runAsync (I/O thật) với pump.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (i >= 6 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

/// Dùng topicRepository thật (không built-in) trên thư mục tạm để Home thấy chủ đề mới.
Future<ProviderContainer> pumpParent(
  WidgetTester tester, {
  required PackFilePicker picker,
  PackInstaller? installer,
  Map<String, TopicProgress> progress = const {},
  List<VideoTopic> builtIn = const [],
  Size size = const Size(360, 640),
  Brightness brightness = Brightness.light,
  Future<List<String>> Function()? extraIssues,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  });
  final inst = installer ?? PackInstaller(packsRoot, runInIsolate: false);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      packFilePickerProvider.overrideWithValue(picker),
      packInstallerProvider.overrideWith((ref) async => inst),
      topicsProvider.overrideWith((ref) async {
        ref.watch(dataVersionProvider);
        final scan = await scanPacks(packsRoot);
        final issues = [...scan.issues, ...?await extraIssues?.call()];
        return TopicCatalog(
          topics: [...builtIn, ...scan.topics],
          issues: issues,
        );
      }),
      allProgressProvider.overrideWith((ref) async => progress),
    ],
  );
  addTearDown(container.dispose);
  router = buildRouter(initialLocation: '/');
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: KidsVideoEnglishApp(router: router),
    ),
  );
  await settle(tester);
  return container;
}

Future<void> openParentTab(WidgetTester tester, {String tab = 'Chủ đề'}) async {
  router.push('/parent');
  await settle(tester);
  if (tab != 'Tiến độ') {
    await tester.tap(find.text(tab));
    await settle(tester);
  }
}

final _installBtn = find.text('Nạp chủ đề từ file (.kvpack/.zip)');

/// File I/O thật cần runAsync trong testWidgets.
Future<void> tapInstall(WidgetTester tester) async {
  await tester.tap(_installBtn);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await settle(tester);
}

void main() {
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('kv_parent_');
    packsRoot = Directory(p.join(tmp.path, 'packs'));
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('tab Tiến độ', () {
    testWidgets('hiển thị nguồn, video, sao, sticker', (tester) async {
      final built = fakeTopic('t01_hello', en: 'Hello');
      final pack = VideoTopic.fromJson(
        validTopicJson(),
        origin: TopicOrigin.pack,
        baseDir: p.join(packsRoot.path, 't02_colors'),
      );
      await pumpParent(
        tester,
        picker: FakePicker(null),
        builtIn: [built, pack],
        progress: {
          't01_hello': const TopicProgress(
            videoWatched: true,
            bestStars: 2,
            unlockedStickers: ['images/stickers/a.png'],
          ),
        },
      );
      await openParentTab(tester, tab: 'Tiến độ');
      expect(find.text('Góc phụ huynh'), findsOneWidget);
      expect(find.text('Hello - Xin chào t01_hello'), findsOneWidget);
      expect(find.text('Có sẵn'), findsOneWidget);
      expect(find.text('Đã nạp'), findsOneWidget);
      expect(find.text('Đã xem video'), findsOneWidget);
      expect(find.text('Chưa xem video'), findsOneWidget);
      expect(find.text('Sticker 1/1'), findsOneWidget);
      expect(find.text('Sticker 0/2'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == '2 trên 3 sao',
        ),
        findsOneWidget,
      );
    });

    testWidgets('không có chủ đề: hiện trạng thái trống', (tester) async {
      await pumpParent(tester, picker: FakePicker(null));
      await openParentTab(tester, tab: 'Tiến độ');
      expect(find.textContaining('Chưa có chủ đề nào'), findsOneWidget);
    });

    testWidgets('lỗi tải: có nút Thử lại', (tester) async {
      var fail = true;
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          topicsProvider.overrideWith((ref) async {
            if (fail) throw StateError('x');
            return TopicCatalog(topics: [fakeTopic('t01_hello')]);
          }),
          allProgressProvider.overrideWith((ref) async => const {}),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: KidsVideoEnglishApp(
            router: buildRouter(initialLocation: '/parent'),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Thử lại'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Thử lại'));
      await settle(tester);
      expect(find.text('Hello - Xin chào t01_hello'), findsOneWidget);
    });

    testWidgets('đang tải hiện vòng xoay', (tester) async {
      final never = Completer<TopicCatalog>();
      final c = ProviderContainer(
        overrides: [
          topicsProvider.overrideWith((ref) => never.future),
          allProgressProvider.overrideWith((ref) async => const {}),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: KidsVideoEnglishApp(
            router: buildRouter(initialLocation: '/parent'),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('tab Chủ đề', () {
    testWidgets('nạp thành công: danh sách + Home thấy chủ đề mới', (
      tester,
    ) async {
      final file = writePack(tmp, 'colors.kvpack');
      final picker = FakePicker(file);
      await pumpParent(tester, picker: picker);
      expect(find.text('Nhờ bố mẹ nạp chủ đề nhé!'), findsOneWidget);
      await openParentTab(tester);
      expect(find.textContaining('Chép file .kvpack'), findsOneWidget);
      expect(find.text('Chưa nạp chủ đề nào.'), findsOneWidget);

      await tapInstall(tester);

      expect(find.text('Đã nạp chủ đề Màu sắc'), findsOneWidget);
      expect(find.textContaining('t02_colors'), findsOneWidget);
      expect(find.textContaining('5 từ'), findsOneWidget);
      expect(find.textContaining('có video'), findsOneWidget);
      expect(picker.clears, 1);
      // Dialog tiến trình đã đóng, nút dùng lại được.
      expect(find.text('Đang nạp chủ đề...'), findsNothing);
      // Home thấy chủ đề mới.
      await tester.tap(find.byTooltip('Về trang chủ'));
      await settle(tester);
      expect(find.text('Colors'), findsOneWidget);
    });

    testWidgets('nạp lại cùng mã: báo ghi đè gói cũ', (tester) async {
      final file = writePack(tmp, 'colors.kvpack');
      await pumpParent(tester, picker: FakePicker(file));
      await openParentTab(tester);
      await tapInstall(tester);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      await tapInstall(tester);
      expect(find.textContaining('đã ghi đè gói cũ'), findsOneWidget);
    });

    testWidgets('trùng mã bản có sẵn: báo thay bản có sẵn', (tester) async {
      final file = writePack(
        tmp,
        'hello.kvpack',
        json: validTopicJson(id: 't01_hello'),
      );
      await pumpParent(
        tester,
        picker: FakePicker(file),
        builtIn: [fakeTopic('t01_hello')],
      );
      await openParentTab(tester);
      await tapInstall(tester);
      expect(find.textContaining('đã thay bản có sẵn'), findsOneWidget);
    });

    testWidgets('hủy chọn file: không làm gì', (tester) async {
      final picker = FakePicker(null);
      await pumpParent(tester, picker: picker);
      await openParentTab(tester);
      await tapInstall(tester);
      expect(picker.picks, 1);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Chưa nạp chủ đề nào.'), findsOneWidget);
      expect(packsRoot.existsSync(), isFalse);
    });

    testWidgets('bộ chọn file ném lỗi: câu thân thiện', (tester) async {
      await pumpParent(tester, picker: FakePicker(null, throwOnPick: true));
      await openParentTab(tester);
      await tapInstall(tester);
      expect(find.text('Không mở được bộ chọn file.'), findsOneWidget);
      expect(find.textContaining('StateError'), findsNothing);
    });

    testWidgets('file sai đuôi: dialog lỗi PackException', (tester) async {
      final bad = File(p.join(tmp.path, 'a.txt'))..writeAsStringSync('hi');
      await pumpParent(tester, picker: FakePicker(bad.path));
      await openParentTab(tester);
      await tapInstall(tester);
      expect(
        find.text('Vui lòng chọn file có đuôi .kvpack hoặc .zip.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Đã hiểu'));
      await settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Chưa nạp chủ đề nào.'), findsOneWidget);
    });

    testWidgets('file zip hỏng ruột: dialog lỗi', (tester) async {
      final bad = File(p.join(tmp.path, 'a.kvpack'))
        ..writeAsBytesSync([0x50, 0x4B, 3, 4, 9, 9, 9]);
      await pumpParent(tester, picker: FakePicker(bad.path));
      await openParentTab(tester);
      await tapInstall(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Không nạp được chủ đề'), findsOneWidget);
    });

    testWidgets('lỗi không phải PackException: câu chung', (tester) async {
      final installer = _ThrowingInstaller(packsRoot);
      await pumpParent(
        tester,
        picker: FakePicker('x.kvpack'),
        installer: installer,
      );
      await openParentTab(tester);
      await tapInstall(tester);
      expect(
        find.text('Không nạp được chủ đề. Hãy kiểm tra file rồi thử lại.'),
        findsOneWidget,
      );
    });

    testWidgets('xóa: Hủy không xóa, Xóa thì gỡ và giữ tiến độ', (
      tester,
    ) async {
      final file = writePack(tmp, 'colors.kvpack');
      final c = await pumpParent(
        tester,
        picker: FakePicker(file),
        progress: {'t02_colors': const TopicProgress(bestStars: 3)},
      );
      await openParentTab(tester);
      await tapInstall(tester);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);

      await tester.tap(find.byTooltip('Xóa Màu sắc'));
      await settle(tester);
      expect(find.textContaining('Tiến độ của bé vẫn được giữ lại'), findsOne);
      await tester.tap(find.text('Hủy'));
      await settle(tester);
      expect(
        Directory(p.join(packsRoot.path, 't02_colors')).existsSync(),
        true,
      );
      expect(find.textContaining('t02_colors'), findsOneWidget);

      await tester.tap(find.byTooltip('Xóa Màu sắc'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await settle(tester);
      expect(
        Directory(p.join(packsRoot.path, 't02_colors')).existsSync(),
        false,
      );
      expect(find.text('Chưa nạp chủ đề nào.'), findsOneWidget);
      expect(find.text('Đã xóa chủ đề Màu sắc'), findsOneWidget);
      expect(
        (await c.read(allProgressProvider.future))['t02_colors']?.bestStars,
        3,
      );
    });

    testWidgets('hiển thị issues cho phụ huynh, ẩn khi không có', (
      tester,
    ) async {
      await pumpParent(
        tester,
        picker: FakePicker(null),
        extraIssues: () async => ['Gói "bad" bị hỏng.'],
      );
      await openParentTab(tester);
      expect(find.text('Gói bị lỗi, không hiển thị cho bé'), findsOneWidget);
      expect(find.textContaining('Gói "bad" bị hỏng.'), findsOneWidget);
    });

    testWidgets('không có issues: không hiện khung cảnh báo', (tester) async {
      await pumpParent(tester, picker: FakePicker(null));
      await openParentTab(tester);
      expect(find.text('Gói bị lỗi, không hiển thị cho bé'), findsNothing);
    });

    testWidgets('chặn nạp đồng thời, hiện tiến trình không đóng được', (
      tester,
    ) async {
      final file = writePack(tmp, 'colors.kvpack');
      final picker = FakePicker(file);
      final installer = GatedInstaller(packsRoot);
      await pumpParent(tester, picker: picker, installer: installer);
      await openParentTab(tester);

      await tester.tap(_installBtn);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      expect(find.text('Đang nạp chủ đề...'), findsOneWidget);
      expect(installer.installs, 1);

      // Chạm ngoài dialog và nút Back không đóng được.
      await tester.tapAt(const Offset(2, 2));
      await tester.pump();
      expect(find.text('Đang nạp chủ đề...'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Đang nạp chủ đề...'), findsOneWidget);
      expect(picker.picks, 1);
      expect(
        tester
            .widget<ButtonStyleButton>(find.byType(FilledButton).first)
            .enabled,
        isFalse,
      );

      installer.gate.complete();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await settle(tester);
      expect(find.text('Đang nạp chủ đề...'), findsNothing);
      expect(find.text('Đã nạp chủ đề Màu sắc'), findsOneWidget);
      expect(installer.installs, 1);
    });
  });

  for (final b in Brightness.values) {
    for (final size in const [Size(360, 640), Size(640, 360)]) {
      for (final tab in const ['Tiến độ', 'Chủ đề']) {
        testWidgets(
          'không overflow $tab ${size.width}x${size.height} ${b.name}',
          (tester) async {
            final file = writePack(tmp, 'colors.kvpack');
            await pumpParent(
              tester,
              picker: FakePicker(file),
              size: size,
              brightness: b,
              builtIn: [fakeTopic('t01_hello', en: 'Hello ' * 6)],
              progress: {
                't01_hello': const TopicProgress(
                  videoWatched: true,
                  bestStars: 3,
                  unlockedStickers: ['images/stickers/a.png'],
                ),
              },
              extraIssues: () async => [
                'Gói "rất_dài_${'x' * 60}" không hợp lệ: thiếu video và ảnh.',
              ],
            );
            await openParentTab(tester, tab: tab);
            if (tab == 'Chủ đề') {
              await tapInstall(tester);
              await tester.pump(const Duration(seconds: 5));
              await settle(tester);
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}

class _ThrowingInstaller extends PackInstaller {
  _ThrowingInstaller(super.root) : super(runInIsolate: false);
  @override
  Future<VideoTopic> installFromFile(String path) async =>
      throw StateError('lỗi lạ');
}
