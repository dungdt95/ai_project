# Kế hoạch Triển khai Nâng cấp `music_player` (bản đã rà soát – v2)

> Bản v2 (2026-12-02) thay thế bản v1. Thay đổi chính so với v1:
> - **Đảo thứ tự:** sửa lỗi P0 và P1 trước, chuyển sang `yt-dlp` ở Giai đoạn 3. Lý do: `yt-dlp` là thay đổi rủi ro cao nhất (APK lớn, `minSdk 24`, code native Kotlin), trong khi engine `youtube_explode_dart` hiện vẫn chạy. Không để các bản sửa P0 (rẻ, giá trị cao) chờ một thay đổi kiến trúc.
> - Bổ sung lỗi mà audit v1 bỏ sót (đánh dấu **[MỚI]**), chỉnh các nhận định bị phóng đại (xem `AUDIT_REPORT.md` mục 5).
> - Quy tắc làm việc: `DEV_RULES.md`. Checklist nghiệm thu: `CHECKLIST.md`.

## Quyết định đã chốt (chủ dự án xác nhận 2026-12-02)
| Vấn đề | Quyết định |
| :--- | :--- |
| Phạm vi | **Làm cả 4 giai đoạn** |
| FFmpeg | **Có nhúng** (`youtubedl-android:ffmpeg`) → luôn ra file `.m4a` (AAC) chuẩn, kèm ảnh bìa nhúng |
| Thứ tự | GĐ1 (P0) → GĐ2 (P1) → GĐ3 (yt-dlp) → GĐ4 (P2) |
| Engine YouTube | Interface `AudioDownloader`. `yt-dlp` là engine chính sau GĐ3; `youtube_explode_dart` giữ cho **tìm kiếm** và làm **fallback** khi yt-dlp lỗi |
| ABI | Chỉ `arm64-v8a`, `armeabi-v7a` (FFmpeg + Python × 4 ABI sẽ làm APK quá lớn); x86/x86_64 không đóng gói |
| Ảnh bìa | `getApplicationSupportDirectory()/artworks/` (bền), **không** ở cache |
| Nhánh | `feature/music-player-upgrade` (worktree `D:\workspace\ai_project_music_wt`) |

---

## Giai đoạn 1 – Sửa lỗi P0 (ổn định & mượt)

### Task 1A – Lõi phát nhạc & hiệu năng
- `lib/core/audio/audio_handler.dart`
  - Lắng nghe `_player.currentIndexStream` → `mediaItem.add(queue.value[index])` (kiểm tra biên). Bỏ cập nhật `mediaItem` thủ công trùng lặp trong `skipTo*`.
  - Bỏ `skipToNext()` khi `ProcessingState.completed`.
  - Cấu hình `AudioSession.instance.configure(const AudioSessionConfiguration.music())`. Không tự viết lại xử lý interruption — `just_audio` đã làm (`handleInterruptions: true` mặc định).
- `lib/core/audio/player_provider.dart`
  - Bỏ `position` khỏi `PlayerState`; thêm `playerPositionProvider` (`StreamProvider<Duration>`).
  - Giữ và `cancel()` các `StreamSubscription` trong `dispose()`.
  - `LibraryNotifier.addSongs`: upsert theo `id`.
  - **[MỚI]** `LibraryNotifier` tự nạp từ Hive khi khởi tạo (bỏ `_loadFromDb` trong `LibraryScreen`) – để tab YouTube & resume có dữ liệu kể cả khi tab Thư viện chưa build.
  - **[MỚI]** Khi `durationStream` trả về độ dài thật mà `song.durationMs == 0` → cập nhật Hive + state (sửa lỗi `pickFiles` để `durationMs: 0`).
- UI `library_screen.dart`, `youtube_screen.dart`, `playlist_detail_screen.dart`: `ref.watch(playerProvider.select(...))` chỉ lấy thứ cần. `_SeekBar` và progress của `MiniPlayer` watch `playerPositionProvider`.
- `now_playing_screen.dart`: reset `_bgColor` về mặc định khi bài mới không có ảnh bìa; chỉ tính palette khi `artworkPath` đổi.
- `song_tile.dart`, `mini_player.dart`, `now_playing_screen.dart`: bỏ `existsSync()` trong `build()` → `Image.file(..., errorBuilder:, cacheWidth:)`.
- `main.dart`: đưa `MiniPlayer` lên `_HomeShell` (1 lần, trên `BottomNavigationBar`), bỏ khỏi 2 màn hình con.

### Task 1B – Dữ liệu, file & cấu hình
- `youtube_repo.dart`: tải thumbnail (`highResUrl`, fallback `standardResUrl` → `lowResUrl`) về `appSupport/artworks/<videoId>.jpg`, gán `artworkPath`. Lỗi tải ảnh **không** được làm hỏng lần tải nhạc.
- `local_music_repo.dart`
  - `removeSong(song, {deleteFile})`: gỡ `songId` khỏi mọi playlist (Hive + state); xoá file ảnh bìa do app tạo; chỉ xoá file audio khi file nằm **trong thư mục `MusicPlayer/` của app** (tuyệt đối không xoá file nhạc người dùng quét từ MediaStore).
  - **[MỚI]** `pickFiles`: nếu đường dẫn trả về nằm trong cache (file_picker copy vào cache trên Android) → copy sang `<externalFiles>/MusicPlayer/imported/` rồi mới lưu.
- `library_screen.dart`: hộp thoại xác nhận xoá; với bài trong thư mục app có checkbox "Xoá cả file trên máy".
- **[MỚI]** Xoá bài đang nằm trong hàng đợi/đang phát: không crash, không tiếp tục phát file đã xoá.
- `pubspec.yaml`: bỏ `just_audio_background`, `permission_handler` (không được import); thêm `uuid`, `audio_session` tường minh.
- `AndroidManifest.xml`: receiver → `com.ryanheise.audioservice.MediaButtonReceiver`; thêm `POST_NOTIFICATIONS`.
- Xoá `test/Screenshot_20260914_011228.jpg`.
- Dọn các warning/info `flutter analyze` hiện có.

## Giai đoạn 2 – Trải nghiệm cốt lõi (P1)
- Tab YouTube: đánh dấu `check_circle` nếu `video.id.value` có trong `libraryProvider` (bền qua lần mở lại app). Bài đã có → không tải lại.
- Resume: Hive box `settings` (box không kiểu, mở trong `HiveBoxes.init`) lưu `queueIds`, `index`, `positionMs`, `shuffle`, `repeat`. Ghi khi đổi bài / pause / mỗi ~10s khi đang phát (không ghi mỗi tick). Mở app: nạp lại hàng đợi, seek tới vị trí, **không tự phát**.
- Kiểm tra file tồn tại trước khi phát: lọc bài mất file khỏi hàng đợi + SnackBar "N bài không còn trên máy đã bị bỏ qua".
- Vuốt ngang trên `MiniPlayer` để qua/lùi bài.

## Giai đoạn 3 – Engine tải `yt-dlp` (có FFmpeg)
### 3.1. Tách interface (Dart)
- `lib/features/youtube/data/audio_downloader.dart`: `abstract class AudioDownloader { Future<DownloadResult> download(videoId, {onProgress, cancelToken}); }`.
- `YoutubeExplodeDownloader` = code tải hiện tại. `YtDlpDownloader` = engine mới. `FallbackDownloader(primary, fallback)` – thử yt-dlp, lỗi (trừ khi người dùng huỷ) → thử youtube_explode.
- `YoutubeRepo` lo: chọn engine, ảnh bìa, tạo `Song`, lưu Hive (không đổi hành vi bên ngoài).

### 3.2. Android native
- `android/app/build.gradle`: `minSdkVersion` = max(24, flutter.minSdkVersion); `ndk { abiFilters 'arm64-v8a', 'armeabi-v7a' }`; `packagingOptions { jniLibs { useLegacyPackaging = true } }`; dependency `io.github.junkfood02.youtubedl-android:library` và `:ffmpeg` — **kiểm tra phiên bản mới nhất trên Maven Central**, không mặc định 0.18.1. Kiểm tra tương thích AGP 9.1 / Kotlin 2.4 hiện có.
- `AndroidManifest.xml`: `android:extractNativeLibs="true"` trong `<application>`.
- **[NEW]** `YoutubeDlChannel.kt` (package `com.daotrongdung.music_player`):
  - `init`: `YoutubeDL.getInstance().init(ctx)` + `FFmpeg.getInstance().init(ctx)` trên background thread, một lần; các lệnh khác chờ init xong.
  - `MethodChannel("com.daotrongdung.music_player/ytdlp")`: `downloadAudio(url, outputDir, taskId)` với `--no-playlist`, `-f bestaudio`, `-x --audio-format m4a`, output template `%(title).80B.%(id)s.%(ext)s` (trả về đường dẫn file cuối cùng); `cancelDownload(taskId)` → `destroyProcessById`; `updateYtDlp()` → `updateYoutubeDL(ctx, STABLE)` trả `DONE`/`ALREADY_UP_TO_DATE`; `version()`.
  - `EventChannel("com.daotrongdung.music_player/ytdlp_progress")`: `{taskId, progress(0–1), etaSec}`; gửi về main thread.
  - Mọi lệnh yt-dlp chạy ngoài main thread (coroutine `Dispatchers.IO`); lỗi trả `PlatformException` có `code` rõ (`INIT_FAILED`, `DOWNLOAD_FAILED`, `CANCELLED`).
- `MainActivity.kt`: đăng ký channel trong `configureFlutterEngine` (giữ kế thừa `AudioServiceFragmentActivity`).
- Lưu ý rủi ro: yt-dlp từ cuối 2025 cần JS runtime ngoài cho YouTube đầy đủ — fallback sang youtube_explode chính là lưới an toàn; ghi rõ engine nào đã tải mỗi bài trong log debug.

### 3.3. Flutter
- `lib/features/youtube/data/ytdlp_service.dart`: bọc channel, map lỗi sang tiếng Việt (bổ sung vào `friendlyYoutubeErrorMessage`).
- `youtube_screen.dart`: menu AppBar "Cập nhật lõi tải (yt-dlp)" + SnackBar kết quả; hiển thị phiên bản.
- Trên nền tảng không phải Android (test, desktop): `YtDlpDownloader` báo không khả dụng → dùng youtube_explode.

## Giai đoạn 4 – Tiện ích (P2)
- **Sleep Timer** (15/30/60 phút, hết bài hiện tại) trên `NowPlayingScreen`, có nút huỷ + hiển thị thời gian còn lại.
- **Hàng đợi**: kéo thả (`ReorderableListView`) trong `_QueueView` (đồng bộ `ConcatenatingAudioSource.move` + `queue` của handler); **Phát tiếp theo / Thêm vào hàng đợi** trong menu `SongTile`.
- **Edit Metadata**: sửa tên bài/nghệ sĩ (Hive + state + mediaItem nếu đang phát); nút "Làm sạch tiêu đề" dùng hàm thuần `cleanYoutubeTitle()` có unit test (bỏ `(Official MV)`, `[Lyrics]`, `| ...`, tách "Ca sĩ - Bài hát").
- **Tải cả playlist YouTube**: link có `list=` → hỏi "1 bài / cả playlist"; hàng đợi tải tuần tự (tối đa 1 tải cùng lúc), bỏ qua bài đã có.
- **Nghe thử trực tuyến**: phát stream URL audio (youtube_explode) qua player tạm, không ghi vào thư viện/resume.
- **ID file chọn tay**: bản ghi mới dùng `file:<hash>` để không trùng số với ID MediaStore (bản ghi cũ giữ nguyên).

---

## Kiểm thử & xác nhận
1. Mỗi task: `flutter analyze` **0 error, 0 warning**; `flutter test` pass; `flutter build apk --debug` thành công khi task chạm Android/pubspec.
2. Unit test bắt buộc cho logic thuần: upsert `addSongs`, gỡ songId khỏi playlist, quy tắc "chỉ xoá file trong thư mục app", serialize trạng thái resume, `cleanYoutubeTitle`, `FallbackDownloader`.
3. Kiểm thử tay trên máy Android: xem `CHECKLIST.md` phần "Kiểm thử thiết bị".
