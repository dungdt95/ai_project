# Checklist nghiệm thu – `music_player`

Đánh `[x]` khi đạt. Người review (Claude Opus) xác nhận lại từng mục trước khi commit.

## Chung (mọi task)
- [x] `flutter analyze`: 0 error, 0 warning
- [x] `flutter test`: pass
- [x] `flutter build apk --debug`: thành công (task chạm pubspec/android)
- [x] Không sửa file ngoài `music_player/`, không commit

## GĐ1 – Task 1A: Lõi phát nhạc & hiệu năng
- [x] `audio_handler` lắng nghe `currentIndexStream`, cập nhật `mediaItem` (có kiểm tra biên)
- [x] Bỏ `skipToNext()` ở `ProcessingState.completed`
- [x] `AudioSession` cấu hình `music()` khi khởi tạo
- [x] `PlayerState` không còn `position`; có `playerPositionProvider`
- [x] Chỉ `_SeekBar` và progress `MiniPlayer` watch vị trí
- [x] Màn danh sách dùng `select`, không rebuild theo vị trí phát
- [x] Subscriptions trong `PlayerNotifier` được huỷ ở `dispose()`
- [x] `addSongs` upsert theo `id` (có unit test)
- [x] `LibraryNotifier` tự nạp từ Hive; `LibraryScreen` không còn `_loadFromDb`
- [x] Bài `durationMs == 0` được cập nhật độ dài thật khi phát
- [x] `_bgColor` reset khi bài mới không có ảnh bìa
- [x] Không còn `existsSync()` trong `build()`; `Image.file` có `errorBuilder` + `cacheWidth`
- [x] `MiniPlayer` chỉ còn ở `_HomeShell`

## GĐ1 – Task 1B: Dữ liệu, file & cấu hình
- [x] Nhạc YouTube có `artworkPath` (`appSupport/artworks/<id>.jpg`); lỗi ảnh không làm hỏng tải
- [x] Xoá bài: gỡ khỏi mọi playlist (có unit test)
- [x] Xoá bài: chỉ xoá file nằm trong thư mục app (có unit test cho hàm kiểm tra)
- [x] Hộp thoại xác nhận xoá, checkbox "Xoá cả file" chỉ hiện với file của app
- [x] Xoá bài đang phát/trong hàng đợi không crash, không phát tiếp file đã xoá
- [x] `pickFiles` copy file từ cache sang `MusicPlayer/imported/`
- [x] pubspec: bỏ `just_audio_background`, `permission_handler`; thêm `uuid`, `audio_session`
- [x] Manifest: `com.ryanheise.audioservice.MediaButtonReceiver`, `POST_NOTIFICATIONS`
- [x] Đã xoá `test/Screenshot_*.jpg`

## GĐ2 – P1
- [x] Tab YouTube đánh dấu bài đã có trong thư viện (sau khi mở lại app vẫn đúng)
- [x] Bấm tải bài đã có → không tải lại
- [x] Box `settings` lưu queue/index/position/shuffle/repeat; ghi có giới hạn tần suất
- [x] Mở app khôi phục hàng đợi + vị trí, không tự phát (unit test serialize)
- [x] Bài mất file bị lọc khỏi hàng đợi + thông báo
- [x] Vuốt ngang `MiniPlayer` qua/lùi bài

## GĐ3 – yt-dlp + FFmpeg
- [x] Interface `AudioDownloader` + `YoutubeExplodeDownloader` + `YtDlpDownloader` + `FallbackDownloader` (unit test fallback, không fallback khi người dùng huỷ)
- [x] build.gradle: minSdk ≥ 24, abiFilters arm64-v8a/armeabi-v7a, legacy packaging, dependency library + ffmpeg (ghi phiên bản)
- [x] Manifest `extractNativeLibs="true"`
- [x] `YoutubeDlChannel.kt`: init nền một lần; download/cancel/update/version; progress qua EventChannel; không chặn main thread
- [x] Kết quả `.m4a`, `--no-playlist`
- [x] Nút "Cập nhật lõi tải" + SnackBar kết quả
- [x] Lỗi yt-dlp có thông báo tiếng Việt
- [x] Ghi kích thước APK debug/release trước–sau vào báo cáo

## GĐ4 – P2
- [x] Sleep Timer (15/30/60/hết bài) + huỷ + hiển thị còn lại
- [x] Kéo thả hàng đợi đồng bộ với player
- [x] Phát tiếp theo / Thêm vào hàng đợi
- [x] Sửa metadata + `cleanYoutubeTitle()` có unit test
- [x] Tải cả playlist YouTube tuần tự, bỏ qua bài đã có
- [x] Nghe thử trực tuyến không ghi vào thư viện/resume
- [x] ID file chọn tay mới dùng tiền tố `file:`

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

---

# v3 – An toàn dữ liệu & tiện ích nghe (`IMPLEMENTATION_PLAN_V3.md`)

## Chung (mọi lượt)
- [ ] `flutter analyze`: 0 error, 0 warning
- [ ] `flutter test`: pass, có test cho mọi logic thuần mới
- [ ] `flutter build apk --debug`: thành công
- [ ] Không sửa file ngoài `music_player/`, không commit
- [ ] Dữ liệu cũ (Hive, bản sao lưu cũ) vẫn đọc được

## T0 – Ổn định trước phát hành
- [ ] Không còn `queryParameters: {'key'` trong `gemini_client.dart`; mọi request dùng header `x-goog-api-key`
- [ ] Release ký bằng `key.properties` nếu có, không có thì debug; `key.properties`/`*.jks`/`*.keystore` bị gitignore
- [ ] README tiếng Việt: tính năng, build, keystore mẫu, Gemini key
- [ ] `version: 1.1.0+2`

## T1 – Quét & dọn bài mất file
- [ ] `mapWithConcurrency` có unit test (thứ tự, giới hạn song song)
- [ ] Quét không dùng `existsSync`, ghi Hive bằng `putAll`, có tiến trình x/y
- [ ] Không nhập lại bài trùng `id` hoặc trùng `filePath`
- [ ] Hàm chọn bài mất file có unit test; hộp thoại hỏi trước khi gỡ
- [ ] Gỡ bài mất file: khỏi playlist, hàng đợi, Hive; **không xoá file nào**
- [ ] Cài đặt có "Dọn bài mất file"

## T2 – Chuyển nhạc ra thư mục Music
- [ ] `MediaExportChannel.kt` chạy nền, `IS_PENDING`, dọn bản ghi dở khi lỗi, code lỗi cố định
- [ ] Android < 10 báo rõ không hỗ trợ
- [ ] Chỉ hiện/cho phép với bài trong thư mục app; bài đang phát bị chặn có thông báo
- [ ] Thành công: `filePath` mới trong Hive + state, file cũ bị xoá, `id`/playlist/lyrics giữ nguyên
- [ ] "Chuyển tất cả" có tiến trình, báo x thành công / y lỗi
- [ ] Cảnh báo "bị xoá khi gỡ app" trong Cài đặt
- [ ] Bài đã chuyển không bị nhập lại khi quét MediaStore

## T3 – Nhớ hàng đợi tải
- [ ] Serialize/deserialize có unit test, dữ liệu hỏng không crash
- [ ] Hàng đợi lưu lại khi thêm/xong/lỗi/huỷ
- [ ] Mở app: không tự tải, hỏi "Tải tiếp"/"Bỏ"; bài đã có trong thư viện bị loại
- [ ] Tải tay và tải playlist vẫn chạy như cũ

## T4 – Yêu thích & thống kê
- [ ] Field Hive 8/9/10 có default, `song.g.dart` đọc được bản ghi cũ
- [ ] `PlayCountTracker` có unit test theo quy tắc 30s/50%
- [ ] Không đếm khi nghe thử YouTube
- [ ] Nút tim ở NowPlaying + menu SongTile + icon trên SongTile
- [ ] 3 playlist tự động (hàm chọn có unit test), chỉ đọc, phát được
- [ ] Backup ghi/đọc field mới; bản sao lưu cũ vẫn khôi phục (test)

## T5 – Tìm kiếm & Nghệ sĩ/Album
- [ ] `foldVietnamese` có unit test (gồm `đ`)
- [ ] Tìm theo title/artist/album, có cache chuỗi đã fold
- [ ] 4 tab; hàm gom nhóm có unit test; Unknown xếp cuối
- [ ] Màn nhóm: Phát tất cả / Phát ngẫu nhiên

## T6 – Tốc độ, tua, thông báo
- [ ] Tốc độ 0.5–2.0, lưu và áp lại khi mở app
- [ ] Nút ±10s trên NowPlaying; fast-forward/rewind 10s trên thông báo
- [ ] Nút Yêu thích + Shuffle trên thông báo, trạng thái đúng theo bài hiện tại
- [ ] Handler không gọi Hive trực tiếp

## Kiểm thử máy thật v3 (chủ dự án)
- [ ] Quét thư viện lớn: có tiến trình, không đơ
- [ ] Xoá 1 file bằng trình quản lý file → quét lại → được hỏi gỡ
- [ ] Chuyển 1 bài ra Music → mở app nghe nhạc khác thấy bài trong Music/MusicPlayer; gỡ app MusicPlayer → bài vẫn còn
- [ ] Tải playlist, tắt hẳn app giữa chừng → mở lại được hỏi "Tải tiếp"
- [ ] Nghe 1 bài > 30s → xuất hiện trong "Nghe gần đây"
- [ ] Bấm tim trên màn hình khoá → NowPlaying đổi theo
- [ ] Tốc độ 1.5x giữ sau khi mở lại app
- [ ] Build release với `key.properties` thật cài đè được lên bản cũ (lưu ý: đổi từ debug key sang key thật sẽ **không** cài đè được – cần gỡ bản cũ, nhớ sao lưu trước)
