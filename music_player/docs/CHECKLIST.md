# Checklist nghiệm thu – `music_player`

Đánh `[x]` khi đạt. Người review (Claude Opus) xác nhận lại từng mục trước khi commit.

## Chung (mọi task)
- [ ] `flutter analyze`: 0 error, 0 warning
- [ ] `flutter test`: pass
- [ ] `flutter build apk --debug`: thành công (task chạm pubspec/android)
- [ ] Không sửa file ngoài `music_player/`, không commit

## GĐ1 – Task 1A: Lõi phát nhạc & hiệu năng
- [ ] `audio_handler` lắng nghe `currentIndexStream`, cập nhật `mediaItem` (có kiểm tra biên)
- [ ] Bỏ `skipToNext()` ở `ProcessingState.completed`
- [ ] `AudioSession` cấu hình `music()` khi khởi tạo
- [ ] `PlayerState` không còn `position`; có `playerPositionProvider`
- [ ] Chỉ `_SeekBar` và progress `MiniPlayer` watch vị trí
- [ ] Màn danh sách dùng `select`, không rebuild theo vị trí phát
- [ ] Subscriptions trong `PlayerNotifier` được huỷ ở `dispose()`
- [ ] `addSongs` upsert theo `id` (có unit test)
- [ ] `LibraryNotifier` tự nạp từ Hive; `LibraryScreen` không còn `_loadFromDb`
- [ ] Bài `durationMs == 0` được cập nhật độ dài thật khi phát
- [ ] `_bgColor` reset khi bài mới không có ảnh bìa
- [ ] Không còn `existsSync()` trong `build()`; `Image.file` có `errorBuilder` + `cacheWidth`
- [ ] `MiniPlayer` chỉ còn ở `_HomeShell`

## GĐ1 – Task 1B: Dữ liệu, file & cấu hình
- [ ] Nhạc YouTube có `artworkPath` (`appSupport/artworks/<id>.jpg`); lỗi ảnh không làm hỏng tải
- [ ] Xoá bài: gỡ khỏi mọi playlist (có unit test)
- [ ] Xoá bài: chỉ xoá file nằm trong thư mục app (có unit test cho hàm kiểm tra)
- [ ] Hộp thoại xác nhận xoá, checkbox "Xoá cả file" chỉ hiện với file của app
- [ ] Xoá bài đang phát/trong hàng đợi không crash, không phát tiếp file đã xoá
- [ ] `pickFiles` copy file từ cache sang `MusicPlayer/imported/`
- [ ] pubspec: bỏ `just_audio_background`, `permission_handler`; thêm `uuid`, `audio_session`
- [ ] Manifest: `com.ryanheise.audioservice.MediaButtonReceiver`, `POST_NOTIFICATIONS`
- [ ] Đã xoá `test/Screenshot_*.jpg`

## GĐ2 – P1
- [ ] Tab YouTube đánh dấu bài đã có trong thư viện (sau khi mở lại app vẫn đúng)
- [ ] Bấm tải bài đã có → không tải lại
- [ ] Box `settings` lưu queue/index/position/shuffle/repeat; ghi có giới hạn tần suất
- [ ] Mở app khôi phục hàng đợi + vị trí, không tự phát (unit test serialize)
- [ ] Bài mất file bị lọc khỏi hàng đợi + thông báo
- [ ] Vuốt ngang `MiniPlayer` qua/lùi bài

## GĐ3 – yt-dlp + FFmpeg
- [ ] Interface `AudioDownloader` + `YoutubeExplodeDownloader` + `YtDlpDownloader` + `FallbackDownloader` (unit test fallback, không fallback khi người dùng huỷ)
- [ ] build.gradle: minSdk ≥ 24, abiFilters arm64-v8a/armeabi-v7a, legacy packaging, dependency library + ffmpeg (ghi phiên bản)
- [ ] Manifest `extractNativeLibs="true"`
- [ ] `YoutubeDlChannel.kt`: init nền một lần; download/cancel/update/version; progress qua EventChannel; không chặn main thread
- [ ] Kết quả `.m4a`, `--no-playlist`
- [ ] Nút "Cập nhật lõi tải" + SnackBar kết quả
- [ ] Lỗi yt-dlp có thông báo tiếng Việt
- [ ] Ghi kích thước APK debug/release trước–sau vào báo cáo

## GĐ4 – P2
- [ ] Sleep Timer (15/30/60/hết bài) + huỷ + hiển thị còn lại
- [ ] Kéo thả hàng đợi đồng bộ với player
- [ ] Phát tiếp theo / Thêm vào hàng đợi
- [ ] Sửa metadata + `cleanYoutubeTitle()` có unit test
- [ ] Tải cả playlist YouTube tuần tự, bỏ qua bài đã có
- [ ] Nghe thử trực tuyến không ghi vào thư viện/resume
- [ ] ID file chọn tay mới dùng tiền tố `file:`

## Kiểm thử thiết bị (chủ dự án làm trên máy Android thật)
- [ ] Hết bài 1 → màn hình khoá, MiniPlayer, NowPlaying đổi sang bài 2
- [ ] Bật shuffle, chuyển bài → thông tin đúng
- [ ] Rút tai nghe / ngắt Bluetooth → tạm dừng
- [ ] Tải `https://www.youtube.com/watch?v=vvdTwjpc3JM&list=RDMMvvdTwjpc3JM` (chọn 1 bài) → chỉ 1 bài, có ảnh bìa, nền NowPlaying đổi màu
- [ ] Tải lại cùng video → không trùng
- [ ] Xoá bài YouTube có chọn "Xoá cả file" → file biến mất, playlist không còn bài
- [ ] Tắt hẳn app, mở lại → tab YouTube vẫn đánh dấu, player khôi phục bài + vị trí
- [ ] Cập nhật lõi yt-dlp thành công
- [ ] Cuộn danh sách 500+ bài khi đang phát không giật
