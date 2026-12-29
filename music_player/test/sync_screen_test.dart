import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/theme/app_theme.dart';
import 'package:music_player/features/lyrics/domain/lyrics_data.dart';
import 'package:music_player/features/sync/domain/sync_models.dart';
import 'package:music_player/features/sync/presentation/sync_provider.dart';
import 'package:music_player/features/sync/presentation/sync_screen.dart';

class _FakeSyncNotifier extends SyncNotifier {
  _FakeSyncNotifier(super.ref, SyncState initialState) {
    state = initialState;
  }

  SyncDirection? lastSetDirection;
  int previewCalls = 0;
  int startSyncCalls = 0;
  int cancelSyncCalls = 0;
  int toggleServerCalls = 0;

  @override
  void setDirection(SyncDirection direction) {
    lastSetDirection = direction;
    state = state.copyWith(direction: direction);
  }

  @override
  Future<void> previewSync() async {
    previewCalls++;
  }

  @override
  Future<void> startSync() async {
    startSyncCalls++;
  }

  @override
  void cancelSync() {
    cancelSyncCalls++;
  }

  @override
  Future<void> toggleServer() async {
    toggleServerCalls++;
  }
}

Widget _buildApp(_FakeSyncNotifier Function(Ref ref) factory) {
  return ProviderScope(
    overrides: [
      syncProvider.overrideWith((ref) => factory(ref)),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      home: const SyncScreen(),
    ),
  );
}

SyncSongItem _song(String id, String title) => SyncSongItem(
      id: id,
      title: title,
      artist: 'Nghệ sĩ',
      album: 'Album',
      durationMs: 180000,
      addedAtMs: 1700000000000,
      fileName: '$id.mp3',
      fileSize: 1024,
      hasAudioFile: true,
    );

void main() {
  Future<void> pumpWithSize(
    WidgetTester tester,
    Size size,
    SyncState initialState, {
    void Function(_FakeSyncNotifier notifier)? onCreated,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      _buildApp((ref) {
        final n = _FakeSyncNotifier(ref, initialState);
        onCreated?.call(n);
        return n;
      }),
    );
    await tester.pumpAndSettle();
  }

  group('SyncScreen responsive & states', () {
    for (final entry in <String, Size>{
      'Mobile 360x640': const Size(360, 640),
      'Desktop 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets(
          '${entry.key}: hiển thị máy chủ đang bật, PIN, IP và nhật ký không overflow',
          (tester) async {
        const state = SyncState(
          serverRunning: true,
          serverPin: '482910',
          serverPort: 45890,
          serverAddresses: ['192.168.1.15', '10.0.0.8'],
          serverLogs: [
            '[12:00:01] Máy chủ đã bật trên cổng 45890 (PIN: 482910)',
            '[12:00:10] Đã gửi danh sách thư viện (12 bài).',
          ],
          discoveredDevices: [
            SyncDeviceInfo(
              deviceName: 'Pixel 8',
              platform: 'android',
              host: '192.168.1.25',
              port: 45890,
            ),
          ],
        );

        await pumpWithSize(tester, entry.value, state);

        expect(tester.takeException(), isNull);
        expect(find.text('Chế độ Máy chủ (Nhận kết nối)'), findsOneWidget);
        expect(find.text('482910'), findsOneWidget);
        expect(find.text('192.168.1.15:45890'), findsOneWidget);
        expect(find.text('Pixel 8 (192.168.1.25:45890)'), findsOneWidget);
      });

      testWidgets(
          '${entry.key}: hiển thị thông báo lỗi tiếng Việt rõ ràng và nút Thử lại',
          (tester) async {
        late _FakeSyncNotifier notifier;
        const state = SyncState(
          host: '192.168.1.20',
          port: 45890,
          pin: '000000',
          error: 'Sai mã PIN. Vui lòng kiểm tra lại mã PIN trên máy chủ.',
        );

        await pumpWithSize(
          tester,
          entry.value,
          state,
          onCreated: (n) => notifier = n,
        );

        expect(tester.takeException(), isNull);
        expect(
          find.text('Sai mã PIN. Vui lòng kiểm tra lại mã PIN trên máy chủ.'),
          findsOneWidget,
        );
        final retryBtn = find.widgetWithText(TextButton, 'Thử lại');
        expect(retryBtn, findsOneWidget);
        await tester.scrollUntilVisible(
          retryBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(retryBtn);
        await tester.pump();
        expect(notifier.previewCalls, 1);
      });

      testWidgets(
          '${entry.key}: hiển thị xem trước kế hoạch đồng bộ (SyncPlan preview)',
          (tester) async {
        final plan = SyncPlan(
          songsToDownload: [_song('r1', 'Bài trên điện thoại')],
          songsToUpload: [_song('l1', 'Bài trên PC'), _song('l2', 'Bài 2')],
          localSongUpdates: const [
            SyncSongMetadataUpdate(
              songId: 'l3',
              isFavorite: true,
              playCount: 5,
            ),
          ],
          remoteSongUpdates: const [],
          playlistsToPull: const [],
          playlistsToPush: const [],
          playlistsToMerge: const [
            SyncPlaylistItem(
              id: 'pl1',
              name: 'Nhạc chill',
              songIds: ['l1', 'r1'],
              createdAtMs: 100,
            ),
          ],
          lyricsToPull: const {
            'l1': LyricsEntry(raw: '[00:01.00] Hello'),
          },
          lyricsToPush: const {},
        );

        final state = SyncState(
          host: '192.168.1.25',
          port: 45890,
          pin: '123456',
          remoteDeviceName: 'Pixel 8',
          previewPlan: plan,
        );

        await pumpWithSize(tester, entry.value, state);

        expect(tester.takeException(), isNull);
        expect(find.text('Xem trước đồng bộ với "Pixel 8"'), findsOneWidget);
        expect(find.text('• Tải về máy này: 1 bài hát'), findsOneWidget);
        expect(find.text('• Gửi lên máy chủ: 2 bài hát'), findsOneWidget);
        expect(
          find.text('• Cập nhật yêu thích/lượt nghe: 1'),
          findsOneWidget,
        );
        expect(find.text('• Playlist đồng bộ: 1'), findsOneWidget);
        expect(find.text('• Lời bài hát đồng bộ: 1'), findsOneWidget);
      });
    }

    testWidgets('hiển thị và chuyển đổi 3 chế độ chiều đồng bộ',
        (tester) async {
      late _FakeSyncNotifier notifier;
      await pumpWithSize(
        tester,
        const Size(1280, 800),
        const SyncState(),
        onCreated: (n) => notifier = n,
      );

      expect(find.text('2 chiều (Gộp)'), findsOneWidget);
      expect(find.text('Chỉ nhận về máy này'), findsOneWidget);
      expect(find.text('Chỉ gửi lên máy chủ'), findsOneWidget);

      await tester.tap(find.text('Chỉ nhận về máy này'));
      await tester.pumpAndSettle();
      expect(notifier.lastSetDirection, SyncDirection.pullFromServer);

      await tester.tap(find.text('Chỉ gửi lên máy chủ'));
      await tester.pumpAndSettle();
      expect(notifier.lastSetDirection, SyncDirection.pushToServer);

      await tester.tap(find.text('2 chiều (Gộp)'));
      await tester.pumpAndSettle();
      expect(notifier.lastSetDirection, SyncDirection.twoWay);
    });

    testWidgets('hiển thị SyncPlan đã khớp hoàn toàn và tóm tắt kết quả',
        (tester) async {
      const emptyPlan = SyncPlan(
        songsToDownload: [],
        songsToUpload: [],
        localSongUpdates: [],
        remoteSongUpdates: [],
        playlistsToPull: [],
        playlistsToPush: [],
        playlistsToMerge: [],
        lyricsToPull: {},
        lyricsToPush: {},
      );

      await pumpWithSize(
        tester,
        const Size(360, 640),
        const SyncState(
          remoteDeviceName: 'Laptop PC',
          previewPlan: emptyPlan,
          summary: SyncSummary(
            downloadedSongs: 2,
            uploadedSongs: 1,
            updatedSongs: 3,
            syncedPlaylists: 1,
            syncedLyrics: 2,
            errors: ['Tải "Bài lỗi" thất bại: Lỗi kết nối'],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.text('Dữ liệu giữa máy này và "Laptop PC" đã khớp hoàn toàn.'),
        findsOneWidget,
      );
      expect(find.text('Đồng bộ hoàn tất'), findsOneWidget);
      expect(find.text('Lưu ý (1 lỗi):'), findsOneWidget);
    });

    testWidgets('hiển thị tiến trình đang đồng bộ và nút Huỷ đồng bộ',
        (tester) async {
      late _FakeSyncNotifier notifier;
      await pumpWithSize(
        tester,
        const Size(360, 640),
        const SyncState(
          syncing: true,
          progress: SyncProgress(
            stage: 'Đang tải về',
            completed: 1,
            total: 3,
            currentItem: 'Lạc Trôi - Sơn Tùng M-TP',
          ),
        ),
        onCreated: (n) => notifier = n,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Đang tải về (1/3)'), findsOneWidget);
      final cancelBtn = find.widgetWithText(FilledButton, 'Huỷ đồng bộ');
      expect(cancelBtn, findsOneWidget);
      await tester.scrollUntilVisible(
        cancelBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(cancelBtn);
      await tester.pump();
      expect(notifier.cancelSyncCalls, 1);
    });
  });
}
