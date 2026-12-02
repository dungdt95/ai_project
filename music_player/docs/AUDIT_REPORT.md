# Báo cáo Khảo sát & Đề xuất Cải tiến: Dự án `music_player`

## 1. Tổng quan hiện trạng dự án

Dự án [music_player](file:///d:/workspace/ai_project/music_player) là một ứng dụng Flutter nghe nhạc offline tích hợp tải nhạc từ YouTube, được tổ chức theo cấu trúc **Feature-first** khá gọn gàng và dễ bảo trì:

- **Tech Stack:** Flutter, Riverpod (`flutter_riverpod`), Hive (`hive_flutter`), `just_audio` + `audio_service`, `youtube_explode_dart`, `on_audio_query`, `palette_generator`, `file_picker`.
- **Các tính năng đã có:**
  - Quét nhạc trên máy Android qua MediaStore (`on_audio_query`) & chọn file thủ công (`file_picker`).
  - Tìm kiếm & tải nhạc từ YouTube (hỗ trợ cả từ khóa và dán link), có tiến trình tải, huỷ tải, timeout 20s chống treo và thông báo lỗi tiếng Việt thân thiện.
  - Phát nhạc dưới nền qua `AudioService`, điều khiển màn hình khóa, MiniPlayer, màn hình `NowPlayingScreen` đổi màu nền động theo ảnh bìa, Shuffle/Repeat, Queue và quản lý Playlist (tạo/đổi tên/xoá/thêm bài).

---

## 2. Các lỗi kỹ thuật & Vấn đề cần sửa ngay (Ưu tiên P0)

> [!CAUTION]
> Các lỗi dưới đây ảnh hưởng trực tiếp đến trải nghiệm phát nhạc nền, hiệu năng pin và độ ổn định khi sử dụng thực tế.

### 2.1. Sai thông tin bài hát khi tự động chuyển bài (`audio_handler.dart`)
- **Vị trí:** [audio_handler.dart](file:///d:/workspace/ai_project/music_player/lib/core/audio/audio_handler.dart#L8-L13)
- **Nguyên nhân:** `MusicAudioHandler` không lắng nghe `_player.currentIndexStream`. Biến `mediaItem` chỉ được cập nhật thủ công trong `skipToNext()`, `skipToPrevious()`, `skipToQueueItem()`.
- **Hậu quả:** Khi nghe hết bài 1 và `ConcatenatingAudioSource` tự chuyển sang bài 2 (hoặc khi bật Shuffle), **màn hình khóa, MiniPlayer và NowPlayingScreen vẫn bị kẹt hiển thị tên & ảnh bìa bài cũ**. Ngoài ra, việc gọi `skipToNext()` khi `ProcessingState.completed` là không cần thiết vì sự kiện này chỉ nổ ra khi đã hết toàn bộ danh sách phát.
- **Cách sửa:** Lắng nghe `_player.currentIndexStream` để tự động đồng bộ `mediaItem.add(queue.value[index])` mỗi khi bài hiện tại thay đổi.

### 2.2. Rebuild toàn bộ màn hình 5 lần/giây & rò rỉ Stream (`player_provider.dart`)
- **Vị trí:** [player_provider.dart](file:///d:/workspace/ai_project/music_player/lib/core/audio/player_provider.dart#L155-L162), [library_screen.dart](file:///d:/workspace/ai_project/music_player/lib/features/library/presentation/library_screen.dart#L87)
- **Nguyên nhân:** `PlayerNotifier` đẩy `positionStream` (cập nhật ~5 lần/giây) vào chung `PlayerState`. Mọi màn hình gọi `ref.watch(playerProvider)` (`LibraryScreen`, `YoutubeScreen`, `PlaylistDetailScreen`, `NowPlayingScreen`) đều bị **rebuild toàn bộ cây widget 5 lần mỗi giây**, kèm theo lời gọi `File(path!).existsSync()` (đọc ổ đĩa đồng bộ ngay trong `build()`) ở mỗi `SongTile`.
- **Hậu quả:** Tốn pin, có thể gây giật/khựng khi cuộn danh sách nhạc dài. Ngoài ra, 4 `StreamSubscription` trong `PlayerNotifier` không được huỷ trong `dispose()`.
- **Cách sửa:**
  - Tách riêng `positionStream` thành một `StreamProvider<Duration>` độc lập (chỉ `_SeekBar` và thanh progress của `MiniPlayer` mới `watch` nó).
  - Dùng `ref.watch(playerProvider.select(...))` tại `LibraryScreen` và `YoutubeScreen`.
  - Lưu và `cancel()` các `StreamSubscription` trong `dispose()`.

### 2.3. Nhạc tải từ YouTube không có ảnh bìa (`youtube_repo.dart`)
- **Vị trí:** [youtube_repo.dart](file:///d:/workspace/ai_project/music_player/lib/features/youtube/data/youtube_repo.dart#L175-L183)
- **Nguyên nhân:** Khi lưu `Song` vào Hive, trường `artworkPath` bị bỏ trống (`null`) dù `video.thumbnails.highResUrl` có sẵn.
- **Hậu quả:** Toàn bộ nhạc tải từ YouTube đều hiển thị icon nốt nhạc mặc định, màn hình khóa không có ảnh bìa và hiệu ứng màu nền động (`PaletteGenerator`) không hoạt động.
- **Cách sửa:** Tải thêm ảnh thumbnail về thư mục cache `artworks/<videoId>.jpg` và gán vào `artworkPath`.

### 2.4. Xóa bài hát không dọn file trên đĩa & ID rác trong Playlist (`local_music_repo.dart`)
- **Vị trí:** [local_music_repo.dart](file:///d:/workspace/ai_project/music_player/lib/features/library/data/local_music_repo.dart#L135-L137)
- **Nguyên nhân:** `removeSong(id)` chỉ xoá bản ghi trong Hive. File `.m4a`/`.webm` tải từ YouTube vẫn nằm vĩnh viễn trong thư mục `MusicPlayer/`, file ảnh bìa cache không bị xoá, và `songId` vẫn còn trong `Playlist.songIds`.
- **Cách sửa:** Khi xoá bài tải từ YouTube (nằm trong thư mục riêng của app), hỏi người dùng có muốn xoá luôn file gốc để giải phóng dung lượng hay không, đồng thời gỡ `songId` khỏi tất cả playlist.

### 2.5. Trùng lặp bài hát khi tải lại từ YouTube (`download_notifier.dart` & `player_provider.dart`)
- **Vị trí:** [player_provider.dart](file:///d:/workspace/ai_project/music_player/lib/core/audio/player_provider.dart#L24), [download_notifier.dart](file:///d:/workspace/ai_project/music_player/lib/features/youtube/presentation/download_notifier.dart#L46)
- **Nguyên nhân:** `libraryProvider.notifier.addSongs([song])` nối thẳng vào list hiện tại `[...state, ...songs]` mà không kiểm tra trùng `id`. Nếu tải lại cùng 1 video YouTube, bài hát sẽ hiện **2 lần** trên UI cho tới khi khởi động lại app.
- **Cách sửa:** Khử trùng theo `id` (upsert) trong `LibraryNotifier.addSongs`.

### 2.6. Thiếu cấu hình Android 13+ & Audio Focus (`AndroidManifest.xml`, `pubspec.yaml`)
- **Vị trí:** [AndroidManifest.xml](file:///d:/workspace/ai_project/music_player/android/app/src/main/AndroidManifest.xml), [pubspec.yaml](file:///d:/workspace/ai_project/music_player/pubspec.yaml)
- **Vấn đề:**
  1. Thiếu quyền `<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />` cho Android 13+ (cần thiết để hiển thị notification điều khiển nhạc).
  2. `<receiver>` đang khai báo `androidx.media.session.MediaButtonReceiver` thay vì `com.ryanheise.audioservice.MediaButtonReceiver` theo khuyến nghị của `audio_service`.
  3. Chưa cấu hình `audio_session` để tự tạm dừng nhạc khi rút tai nghe (becoming noisy) hoặc xử lý Audio Focus khi có cuộc gọi/app khác phát âm thanh.
  4. `pubspec.yaml` có `just_audio_background` (thừa và dễ xung đột với `audio_service`), thiếu khai báo trực tiếp `uuid` (đang import ở `player_provider.dart` nhờ transitive dependency), và `permission_handler` chưa được dùng.

### 2.7. Các lỗi nhỏ khác về UI & Dữ liệu
- [now_playing_screen.dart](file:///d:/workspace/ai_project/music_player/lib/features/player/presentation/now_playing_screen.dart#L26-L31): Khi chuyển từ bài có ảnh bìa sang bài **không có ảnh bìa**, `_bgColor` không reset về màu mặc định mà giữ màu của bài trước.
- [local_music_repo.dart](file:///d:/workspace/ai_project/music_player/lib/features/library/data/local_music_repo.dart#L89): Chọn file bằng `pickFiles()` luôn để `durationMs: 0` (không đọc độ dài file).
- [main.dart](file:///d:/workspace/ai_project/music_player/lib/main.dart#L74-L90): `MiniPlayer` đang bị lặp lại ở cả `LibraryScreen` và `YoutubeScreen` thay vì đặt cố định 1 lần ở `_HomeShell` ngay phía trên `BottomNavigationBar`.
- [test/Screenshot_20260914_011228.jpg](file:///d:/workspace/ai_project/music_player/test/Screenshot_20260914_011228.jpg): Ảnh chụp màn hình lỗi cũ bị bỏ quên trong thư mục `test/`, nên xoá để repo gọn hơn.

---

## 3. Đề xuất cải tiến tính năng & Trải nghiệm (P1 & P2)

### Ưu tiên P1 – Nâng tầm trải nghiệm cốt lõi
| # | Cải tiến | Mô tả & Giá trị mang lại |
| :---: | :--- | :--- |
| 1 | **Nhận diện bài đã tải trên tab YouTube** | Đối chiếu `video.id` với `HiveBoxes.songs` để luôn hiển thị dấu tick xanh ("Đã có trong thư viện") kể cả sau khi tắt mở lại app, tránh tải trùng. |
| 2 | **Ghi nhớ trạng thái nghe (Resume)** | Lưu bài đang nghe, vị trí giây, hàng đợi, trạng thái Shuffle/Repeat vào Hive để mở lại app có thể nhấn Play nghe tiếp ngay. |
| 3 | **Tải cả Playlist YouTube & Hàng đợi tải** | Khi dán link có `list=...`, cho phép chọn tải 1 bài hoặc cả playlist, chạy tải tuần tự từng bài (tránh bị YouTube giới hạn tốc độ / chặn IP). |
| 4 | **Nghe thử (Stream) trên YouTube** | Cho phép bấm vào kết quả tìm kiếm YouTube để nghe thử trực tuyến trước khi quyết định tải về máy. |
| 5 | **Kiểm tra file tồn tại trước khi phát** | Nếu file nhạc bị xoá bởi trình quản lý file bên ngoài, thông báo rõ và tự bỏ qua sang bài tiếp theo thay vì đứng trình phát. |

### Ưu tiên P2 – Tiện ích nâng cao cho nghe nhạc cá nhân
- **Sleep Timer (Hẹn giờ tắt nhạc):** 15 phút, 30 phút, 60 phút, hoặc "Hết bài hiện tại" (rất tiện nghe trước khi ngủ).
- **Quản lý hàng đợi nâng cao:** Kéo thả sắp xếp lại thứ tự trong `QueueView` (`ReorderableListView`), thêm tùy chọn **"Phát tiếp theo" (Play Next)** và **"Thêm vào hàng đợi"** trong menu 3 chấm của `SongTile`.
- **Chỉnh sửa thông tin bài hát (Edit Metadata):** Cho phép sửa nhanh tên bài hát / ca sĩ (loại bỏ các đoạn thừa như `| Official MV`, `[Lyrics Video]` từ tiêu đề YouTube).
- **Cử chỉ vuốt trên MiniPlayer:** Vuốt trái/phải ngay trên `MiniPlayer` để qua bài / lùi bài nhanh.
- **Lớp trừu tượng cho YouTube Extractor:** Tách `YoutubeRepo` qua interface để nếu sau này `youtube_explode_dart` bị YouTube chặn dài ngày, có thể dễ dàng chuyển/bổ sung engine `youtubedl-android` (`yt-dlp`) mà không phải sửa UI.

---

## 4. Lộ trình thực hiện khuyến nghị

1. **Đợt 1 (Sửa toàn bộ lỗi P0 – Ổn định & mượt mà):**
   - Sửa đồng bộ `currentIndexStream` trong `MusicAudioHandler` + cấu hình `audio_session`.
   - Tách `positionStream` để hết rebuild 5 lần/giây + dọn `StreamSubscription`.
   - Tải kèm thumbnail cho nhạc YouTube + khử trùng bài khi tải lại + dọn file khi xoá bài.
   - Chuẩn hoá `pubspec.yaml` & `AndroidManifest.xml` (quyền Android 13+, bỏ `just_audio_background`).
2. **Đợt 2 (Tính năng P1):**
   - Đánh dấu bài đã tải trên tab YouTube, lưu/khôi phục trạng thái phát nhạc, đưa `MiniPlayer` lên `_HomeShell`, hỗ trợ tải Playlist YouTube.
3. **Đợt 3 (Tính năng P2):**
   - Sleep Timer, Reorderable Queue + Play Next, Edit Metadata, nghe thử trực tuyến YouTube.

---

## 5. Rà soát lại báo cáo (2026-12-02)

Đã đối chiếu từng mục với code. Lộ trình mục 4 được thay bằng `IMPLEMENTATION_PLAN.md` v2.

### 5.1. Xác nhận đúng
2.1 (kẹt `mediaItem` khi tự chuyển bài), 2.2 (rebuild 5 lần/giây + `existsSync()` trong `build()`), 2.3 (nhạc YouTube không có ảnh bìa), 2.4 (xoá bài không dọn file/playlist), 2.5 (trùng bài khi tải lại), 2.6.2 (sai `MediaButtonReceiver`), 2.7.

### 5.2. Cần chỉnh
| Mục | Nhận định gốc | Thực tế |
| :--- | :--- | :--- |
| 2.2 – rò rỉ Stream | 4 `StreamSubscription` không huỷ | `playerProvider` sống suốt vòng đời app nên gần như vô hại. Vẫn sửa cho sạch nhưng không phải P0. |
| 2.6.1 – `POST_NOTIFICATIONS` | Cần để hiện notification điều khiển nhạc | Notification gắn MediaSession được **miễn** quyền này trên Android 13+. Khai báo vẫn được (chuẩn bị cho thông báo tải), nhưng không phải nguyên nhân lỗi nào. |
| 2.6.3 – Audio focus / rút tai nghe | Chưa xử lý | `just_audio` mặc định `handleInterruptions: true` đã tạm dừng khi rút tai nghe và khi bị ngắt. Chỉ cần `AudioSession.configure(music())` tường minh. |
| 2.6.4 – pubspec | — | Thêm: `permission_handler` cũng không được import ở đâu → gỡ. |

### 5.3. Lỗi bị bỏ sót
1. **File chọn bằng `file_picker` nằm trong cache**: trên Android, plugin copy file vào thư mục cache của app; `Song.filePath` trỏ vào đó → có thể mất khi hệ thống dọn cache.
2. **Thư viện chỉ được nạp trong `LibraryScreen.initState`**: các tính năng phụ thuộc thư viện (đánh dấu đã tải, resume) không nên dựa vào việc một màn hình đã build.
3. **Xoá bài đang phát / đang trong hàng đợi** không được xử lý.
4. **Ảnh bìa lưu trong cache** (`getApplicationCacheDirectory`) – có thể bị dọn; với nhạc YouTube không có nguồn tạo lại.
5. **ID trùng không gian**: file chọn tay dùng `path.hashCode` (chuỗi số) – cùng dạng với ID MediaStore; có thể đụng nhau (xác suất thấp).
6. Không có test thật nào (`test/widget_test.dart` chỉ là placeholder).
