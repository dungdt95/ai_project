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
- [x] `flutter analyze`: 0 error, 0 warning
- [x] `flutter test`: pass, có test cho mọi logic thuần mới
- [x] `flutter build apk --debug`: thành công
- [x] Không sửa file ngoài `music_player/`, không commit
- [x] Dữ liệu cũ (Hive, bản sao lưu cũ) vẫn đọc được

## T0 – Ổn định trước phát hành
- [x] Không còn `queryParameters: {'key'` trong `gemini_client.dart`; mọi request dùng header `x-goog-api-key`
- [x] Release ký bằng `key.properties` nếu có, không có thì debug; `key.properties`/`*.jks`/`*.keystore` bị gitignore
- [x] README tiếng Việt: tính năng, build, keystore mẫu, Gemini key
- [x] `version: 1.1.0+2`

## T1 – Quét & dọn bài mất file
- [x] `mapWithConcurrency` có unit test (thứ tự, giới hạn song song)
- [x] Quét không dùng `existsSync`, ghi Hive bằng `putAll`, có tiến trình x/y
- [x] Không nhập lại bài trùng `id` hoặc trùng `filePath`
- [x] Hàm chọn bài mất file có unit test; hộp thoại hỏi trước khi gỡ
- [x] Gỡ bài mất file: khỏi playlist, hàng đợi, Hive; **không xoá file nào**
- [x] Cài đặt có "Dọn bài mất file"

## T2 – Chuyển nhạc ra thư mục Music
- [x] `MediaExportChannel.kt` chạy nền, `IS_PENDING`, dọn bản ghi dở khi lỗi, code lỗi cố định
- [x] Android < 10 báo rõ không hỗ trợ
- [x] Chỉ hiện/cho phép với bài trong thư mục app; bài đang phát bị chặn có thông báo
- [x] Thành công: `filePath` mới trong Hive + state, file cũ bị xoá, `id`/playlist/lyrics giữ nguyên
- [x] "Chuyển tất cả" có tiến trình, báo x thành công / y lỗi
- [x] Cảnh báo "bị xoá khi gỡ app" trong Cài đặt
- [x] Bài đã chuyển không bị nhập lại khi quét MediaStore

## T3 – Nhớ hàng đợi tải
- [x] Serialize/deserialize có unit test, dữ liệu hỏng không crash
- [x] Hàng đợi lưu lại khi thêm/xong/lỗi/huỷ
- [x] Mở app: không tự tải, hỏi "Tải tiếp"/"Bỏ"; bài đã có trong thư viện bị loại
- [x] Tải tay và tải playlist vẫn chạy như cũ

## T4 – Yêu thích & thống kê
- [x] Field Hive 8/9/10 có default, `song.g.dart` đọc được bản ghi cũ
- [x] `PlayCountTracker` có unit test theo quy tắc 30s/50%
- [x] Không đếm khi nghe thử YouTube
- [x] Nút tim ở NowPlaying + menu SongTile + icon trên SongTile
- [x] 3 playlist tự động (hàm chọn có unit test), chỉ đọc, phát được
- [x] Backup ghi/đọc field mới; bản sao lưu cũ vẫn khôi phục (test)

## T5 – Tìm kiếm & Nghệ sĩ/Album
- [x] `foldVietnamese` có unit test (gồm `đ`)
- [x] Tìm theo title/artist/album, có cache chuỗi đã fold
- [x] 4 tab; hàm gom nhóm có unit test; Unknown xếp cuối
- [x] Màn nhóm: Phát tất cả / Phát ngẫu nhiên

## T6 – Tốc độ, tua, thông báo
- [x] Tốc độ 0.5–2.0, lưu và áp lại khi mở app
- [x] Nút ±10s trên NowPlaying; fast-forward/rewind 10s trên thông báo
- [x] Nút Yêu thích + Shuffle trên thông báo, trạng thái đúng theo bài hiện tại
- [x] Handler không gọi Hive trực tiếp

## Kiểm thử máy thật v3 (chủ dự án)
- [ ] Quét thư viện lớn: có tiến trình, không đơ
- [ ] Xoá 1 file bằng trình quản lý file → quét lại → được hỏi gỡ
- [ ] Chuyển 1 bài ra Music → mở app nghe nhạc khác thấy bài trong Music/MusicPlayer; gỡ app MusicPlayer → bài vẫn còn
- [ ] Tải playlist, tắt hẳn app giữa chừng → mở lại được hỏi "Tải tiếp"
- [ ] Nghe 1 bài > 30s → xuất hiện trong "Nghe gần đây"
- [ ] Bấm tim trên màn hình khoá → NowPlaying đổi theo
- [ ] Tốc độ 1.5x giữ sau khi mở lại app
- [ ] Build release với `key.properties` thật cài đè được lên bản cũ (lưu ý: đổi từ debug key sang key thật sẽ **không** cài đè được – cần gỡ bản cũ, nhớ sao lưu trước)

## T7 – Sửa chính tả lời theo LRC, khớp giọng hát
- [x] Proofread gửi/nhận theo chỉ số `i`; mốc thời gian, số dòng, thứ tự do code giữ (`mergeProofread` có unit test)
- [x] Prompt mới: bản nghe = nội dung, LRC = chính tả; có ví dụ anh↔em; không thêm/gộp/tách câu
- [x] `guardProofreadLine` có unit test: khôi phục đại từ bị đổi, giữ sửa dấu, revert câu lệch (< 0.5), câu rỗng
- [x] Xem trước thay đổi trước khi lưu; Huỷ không đổi gì; không có thay đổi → thông báo
- [x] Prompt tạo lời (full + chunked) cập nhật cùng nguyên tắc
- [ ] Máy thật: bài nam hát lại bài nữ (anh↔em) → sửa chính tả không đổi đại từ

## T8 – Rà soát lần cuối
- [x] `isValidVietnameseSyllable` có unit test (hợp lệ: "nghiêng", "khuya", "người", "quyến"; không hợp lệ: "ngiêng", "khôg", "kà", "tớc" thanh sai…)
- [x] `lintLine` có unit test: bắt "anh anh yêu em", không bắt "mãi mãi", "la la la", tiếng Anh thường gặp
- [x] `dedupeAdjacentLines` có unit test (trùng <4s bị bỏ, điệp khúc cách xa giữ)
- [x] `_finalReview`: không gọi AI khi sạch; chỉ gửi dòng lỗi + ngữ cảnh; ghép qua guard; lỗi AI không làm hỏng kết quả
- [x] Áp dụng cho sửa chính tả + tạo lời (full, chunked)
- [x] Xem trước hiển thị số chỗ rà soát sửa thêm và danh sách cần kiểm tra lại
- [ ] Máy thật: bài từng bị lặp từ → sau sửa không còn lặp

## T9 – Đối chiếu LRC lần cuối
- [x] Lint không báo từ lặp khi LRC cũng có cặp lặp đó; prompt rà soát giữ từ láy trong LRC
- [x] `matchReferenceLines` có unit test (thứ tự, điệp khúc lặp, câu không khớp)
- [x] `fillMissingWords` có unit test: "mãi" vs LRC "mãi mãi" → "mãi mãi"; thiếu 1–3 từ được chèn đúng vị trí; "anh yêu em" vs LRC "em yêu anh" KHÔNG đổi; câu lệch < 0.6 không đụng
- [x] `findMissingLines` có unit test: chèn câu thiếu với mốc chia đều; khoảng quá hẹp chỉ báo
- [x] Chạy cuối cùng cho cả sửa chính tả và tạo lời; không có LRC thì bỏ qua
- [x] UI hiện số từ/câu bổ sung, tô xanh lá, danh sách câu LRC không tìm thấy
- [ ] Máy thật: bài từng mất từ láy/thiếu từ → đủ từ sau khi sửa

## T10 – AI nghe lại để xác nhận
- [ ] `cutRange` native chạy nền, trả `actualStartMs`; không phải AAC → null; file tạm luôn dọn
- [ ] Kế hoạch nghe (gộp cửa sổ, ≤ 30s, ≤ 6 lượt, ưu tiên A) có unit test
- [ ] `applyVerification` có unit test (kẹp mốc, sung=false, phiên bản 1/2/khác, trả lời rác)
- [ ] Dự phòng một lượt cả file khi không cắt được clip
- [ ] Lỗi một lượt không làm hỏng cả bài; API key không lộ
- [ ] Công tắc trong Cài đặt AI (mặc định bật, backup đọc tuỳ chọn)
- [ ] Xem trước hiển thị kết quả nghe lại
- [ ] Máy thật: bài bản cover bỏ 1 đoạn so với LRC → không bị chèn câu không hát; bài thiếu câu thật → được chèn đúng mốc
