# Kế hoạch Triển khai `music_player` – v3 (an toàn dữ liệu + tiện ích nghe)

> Lập ngày 2026-12-05, sau khi GĐ1–GĐ4 (plan v2) và AI/Lyrics/Backup đã merge `main`.
> Quy tắc: `DEV_RULES.md`. Nghiệm thu: `CHECKLIST.md` (mục "v3").
> Nhánh: `feature/music-player-v3` (làm trực tiếp trong `D:\workspace\ai_project`, không dùng worktree).

## Phạm vi đã chốt
| Đợt | Nội dung | Task |
| :--- | :--- | :--- |
| 0 | Phần làm được bằng code của "ổn định trước phát hành" | T0 |
| 1 | An toàn dữ liệu nhạc | T1, T2, T3 |
| 2 | Tiện ích nghe (Nhóm A) | T4, T5, T6 |

**Ngoài phạm vi v3** (để đợt sau): Equalizer/crossfade/loudnorm, widget màn hình chính, radio AI, LRCLIB, lời trên màn hình khoá, nâng cấp `hive_ce`/Riverpod `Notifier`, foreground service cho việc tải, lưu API key bằng secure storage.

## Quyết định thiết kế
| Vấn đề | Quyết định | Lý do |
| :--- | :--- | :--- |
| API key | Gửi qua header `x-goog-api-key`; vẫn lưu trong box `settings` | Key không còn lộ trong URL/log; secure storage làm phức tạp backup → để sau |
| Ký release | Đọc `android/key.properties` nếu có, **không có thì dùng debug key** | Không tạo keystore thay chủ dự án; build vẫn chạy được |
| Chuyển nhạc ra ngoài | MediaStore `Music/MusicPlayer/` (Android 10+). Android 9 trở xuống: báo "Cần Android 10 trở lên" | Không cần quyền ghi; số máy < Android 10 rất ít |
| Sau khi chuyển ra ngoài | **Di chuyển** (copy → cập nhật `Song.filePath` → xoá bản trong thư mục app), giữ nguyên `Song.id` | Không tốn gấp đôi dung lượng; playlist/lyrics/resume (khoá theo id) không bị ảnh hưởng |
| Trùng khi quét | Quét MediaStore bỏ qua bản ghi có `data` (đường dẫn) trùng `filePath` của bài đã có | Bài đã chuyển ra Music không bị nhập lại lần 2 |
| Bài mất file | Không tự xoá; hiện danh sách và hỏi trước khi gỡ khỏi thư viện | Thẻ nhớ có thể tạm tháo |
| Đếm lượt nghe | Tính 1 lượt khi bài đã phát ≥ 30s **hoặc** ≥ 50% độ dài (lấy mốc nhỏ hơn), tối đa 1 lần mỗi lần bài trở thành bài hiện tại | Tránh đếm khi lướt qua bài |
| Playlist tự động | "Yêu thích", "Nghe gần đây" (50 bài), "Nghe nhiều nhất" (50 bài, `playCount > 0`): **tính động**, không lưu Hive, không sửa/xoá được | Không có dữ liệu trùng phải đồng bộ |

---

## T0 – Ổn định trước phát hành (Đợt 0)
- `lib/core/ai/gemini_client.dart`: mọi request (generateContent, upload, poll file, xoá file, list models) bỏ `queryParameters: {'key': ...}`, gửi header `x-goog-api-key`. Gợi ý: một hàm `Options _auth(String key, [Map<String,String>? extra])`. Header upload resumable giữ nguyên. Không log key.
  - Lưu ý URL upload trả về trong header `x-goog-upload-url` có thể đã kèm key → giữ nguyên URL đó, chỉ thêm header.
- `android/app/build.gradle`: `signingConfigs.release` đọc `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`); `buildTypes.release.signingConfig` = release nếu file tồn tại, ngược lại debug. Thêm `android/key.properties`, `*.jks`, `*.keystore` vào `music_player/android/.gitignore`.
- `README.md`: viết lại tiếng Việt – tính năng, yêu cầu (Android 7+, arm), cách build debug/release (lệnh split-per-abi ở DEV_RULES §5), cách tạo keystore + `key.properties` (mẫu, không chứa mật khẩu thật), cách lấy Gemini API key.
- `pubspec.yaml`: `version: 1.1.0+2`.

## T1 – Quét nhạc nhanh & dọn bài mất file (R2 + R3)
- Thêm `lib/core/util/concurrency.dart`: `Future<List<R>> mapWithConcurrency<T, R>(Iterable<T> items, int limit, Future<R> Function(T) fn)` giữ thứ tự kết quả. Unit test (thứ tự, không vượt `limit` việc chạy đồng thời, lỗi một phần tử không làm mất kết quả khác → hàm `fn` tự bắt lỗi, test bằng `fn` trả null).
- `local_music_repo.dart` → `scanStorage({void Function(int done, int total)? onProgress})` trả `ScanResult { List<Song> added; List<Song> missing; }`:
  - Lọc ứng viên bằng `File.exists()` bất đồng bộ (không `existsSync`).
  - Bỏ qua bản ghi đã có theo `id` **hoặc** theo `filePath` (đã chuẩn hoá) của bài trong thư viện.
  - Trích ảnh bìa qua `mapWithConcurrency(..., 4, ...)`; ghi Hive một lần bằng `putAll`.
  - `missing` = bài trong thư viện mà file không còn tồn tại (kiểm tra bất đồng bộ, song song có giới hạn). Logic chọn `missing` từ (danh sách bài, tập đường dẫn tồn tại) tách thành hàm thuần có unit test.
- `library_screen.dart`: khi quét hiện tiến trình "Đang quét x/y" (thay spinner trơn). Sau khi quét: SnackBar số bài thêm; nếu `missing` không rỗng → hộp thoại liệt kê (tối đa ~10 tên + "và N bài khác") với nút "Gỡ khỏi thư viện" / "Để sau". Gỡ = dùng đúng luồng xoá bài hiện có với `deleteFile: false` (gỡ khỏi playlist, hàng đợi, Hive).
- Màn Cài đặt: thêm mục "Dọn bài mất file" chạy cùng kiểm tra `missing` (không cần quét MediaStore).

## T2 – Chuyển nhạc ra thư mục Music (R1)
- Kotlin: `MediaExportChannel.kt` (đăng ký trong `MainActivity` như `YoutubeDlChannel`), MethodChannel `music_player/media_export`:
  - `exportAudio(srcPath, displayName, mimeType)` → chạy nền; API ≥ 29: `MediaStore.Audio.Media.EXTERNAL_CONTENT_URI` (VOLUME_EXTERNAL_PRIMARY), `RELATIVE_PATH = "Music/MusicPlayer"`, `IS_PENDING` 1 → copy stream → `IS_PENDING` 0; trả đường dẫn tuyệt đối (truy vấn cột `DATA` của Uri vừa tạo). Lỗi → xoá bản ghi dở, `PlatformException` code cố định (`UNSUPPORTED`, `SOURCE_MISSING`, `WRITE_FAILED`).
  - API < 29 → `UNSUPPORTED`.
  - Tên trùng: MediaStore tự thêm hậu tố; chấp nhận.
- Dart: `lib/features/library/data/media_export_service.dart` gọi channel, map lỗi sang tiếng Việt. Hàm `exportSong(Song)`: chỉ áp dụng cho bài **nằm trong thư mục app** (`isAppOwnedFile`); thành công → cập nhật `filePath` (Hive + `libraryProvider`), cập nhật hàng đợi đang phát nếu bài có trong đó (MediaItem.id = filePath – xem ghi chú), rồi xoá file cũ trong thư mục app.
  - **Ghi chú hàng đợi:** nếu bài đang là bài hiện tại và đang phát → **không** cho chuyển (SnackBar "Hãy dừng/đổi bài trước khi chuyển"). Bài nằm trong hàng đợi nhưng không phát → thay MediaItem/nguồn tương ứng hoặc đơn giản gỡ rồi chèn lại đúng vị trí bằng API handler hiện có. Agent chọn cách an toàn hơn và ghi lại.
  - Tên file hiển thị: `"<artist> - <title>.<ext>"` đã lọc ký tự cấm `\/:*?"<>|`.
- UI:
  - `song_tile.dart` menu: "Lưu ra thư mục Music" (chỉ hiện với bài trong thư mục app).
  - Cài đặt → mục Sao lưu: dòng cảnh báo "Nhạc tải về nằm trong thư mục riêng của app và sẽ bị xoá khi gỡ app" + nút "Chuyển tất cả ra thư mục Music" (tuần tự, có tiến trình, bỏ qua bài đang phát, báo kết quả x thành công / y lỗi).
- Backup/khôi phục: không đổi định dạng; đảm bảo bài có `filePath` ngoài thư mục app vẫn được xử lý đúng như bài MediaStore hiện nay (agent kiểm tra `backup_service.dart` và ghi lại kết luận).

## T3 – Nhớ hàng đợi tải (R4)
- Box `settings`, key hằng `download_queue` (thêm vào `HiveBoxes`): danh sách map `{videoId, title, author, thumbnailUrl, durationSeconds}` của các task **đang chờ hoặc đang tải**. Ghi lại mỗi khi tập này thay đổi (thêm, xong, lỗi, huỷ).
- Serialize/deserialize tách thành hàm thuần trong `domain/` có unit test (dữ liệu hỏng → bỏ qua phần tử hỏng, không crash).
- `DownloadNotifier`: hàng đợi hiện giữ `Video` → đổi để chạy được chỉ với `videoId` (lấy `Video` bằng `YoutubeRepo.getVideo(id)` ngay trước khi tải nếu chưa có). Không phá luồng tải tay hiện có.
- Khởi động app (sau frame đầu, như `restore` của player): nếu có hàng đợi lưu → **không tự tải**; hiện ở tab YouTube banner/SnackBar "Còn N bài chưa tải xong từ lần trước" với nút "Tải tiếp" / "Bỏ". Bài đã có trong thư viện bị loại trước khi hỏi.

## T4 – Yêu thích & thống kê nghe (A1)
- `Song`: `@HiveField(8, defaultValue: false) bool isFavorite`, `@HiveField(9, defaultValue: 0) int playCount`, `@HiveField(10) DateTime? lastPlayedAt`. Chạy build_runner, commit `song.g.dart`. **Đọc được dữ liệu cũ** (thêm test đọc/ghi adapter nếu khả thi, hoặc ít nhất kiểm tra file .g.dart sinh `fields[8] as bool? ?? false`).
- `lib/core/audio/play_count_tracker.dart`: lớp thuần nhận sự kiện (bài hiện tại đổi, vị trí phát, độ dài) → gọi callback `onCounted(songId)` theo quy tắc ở bảng quyết định. Unit test đầy đủ (lướt qua < 30s không đếm, bài 40s đếm ở 20s, đếm 1 lần, repeat-one phát lại → đếm lại khi vị trí quay về đầu… agent quyết định và ghi lại cách phát hiện phát lại).
- `PlayerNotifier` gắn tracker; `LibraryNotifier` thêm `toggleFavorite(id)`, `recordPlay(id)` (tăng `playCount`, đặt `lastPlayedAt`, `save()`). Ghi Hive không quá dày (một lần mỗi lượt đếm là đủ). Không đếm khi nghe thử YouTube.
- UI: nút tim ở `NowPlayingScreen` (cạnh tiêu đề) và mục "Yêu thích/Bỏ yêu thích" trong menu `SongTile`; icon tim nhỏ trên `SongTile` khi đã yêu thích.
- Tab Playlist: 3 mục tự động ở đầu danh sách (icon khác playlist thường), mở ra màn danh sách dạng chỉ đọc, phát được cả danh sách. Hàm chọn bài cho 3 mục là hàm thuần có unit test.
- Backup: `BackupSongRecord` thêm `isFavorite`, `playCount`, `lastPlayedAtMs` (tuỳ chọn khi đọc – bản sao lưu cũ vẫn khôi phục được). Cập nhật `backup_manifest_test.dart`.
- Gợi ý (không bắt buộc): truyền danh sách bài yêu thích/nghe nhiều vào prompt `ai_playlist_service` nếu dễ; nếu làm thì ghi rõ.

## T5 – Tìm kiếm bỏ dấu & duyệt Nghệ sĩ/Album (A2 + A3)
- `lib/core/util/vi_normalize.dart`: `String foldVietnamese(String)` – về chữ thường, bỏ dấu tiếng Việt (gồm `đ → d`), gộp khoảng trắng. Unit test (`"Sơn Tùng M-TP"` khớp `"son tung"`, `"ĐEN"` khớp `"den"`, chuỗi rỗng).
- Tìm kiếm thư viện: khớp trên `title`, `artist`, `album` đã fold. Không fold lại toàn bộ thư viện ở mỗi lần gõ phím → cache chuỗi đã fold (ví dụ `Map<String id, String>` tính lại khi `libraryProvider` đổi).
- Thư viện có 4 tab: **Bài hát | Nghệ sĩ | Album | Playlist**. Hàm thuần `groupByArtist/groupByAlbum` (bỏ qua hoa/thường + dấu khi gom, hiển thị tên gốc phổ biến nhất; "Unknown"/"Unknown Album" xếp cuối) có unit test.
  - Mỗi dòng: tên, số bài, ảnh bìa của bài đầu tiên có ảnh.
  - Bấm → màn danh sách bài của nhóm (tái dùng `SongTile`), nút "Phát tất cả" và "Phát ngẫu nhiên".
  - Ô tìm kiếm hiện cho tab Bài hát/Nghệ sĩ/Album và lọc theo tab đang mở.

## T6 – Tốc độ phát, tua ±10s, nút trên thông báo (A4 + A5)
- `MusicAudioHandler`: override `setSpeed` (0.5–2.0), `fastForward`/`rewind` 10s (đặt `AudioServiceConfig.fastForwardInterval/rewindInterval` = 10s trong `main.dart`).
- `NowPlayingScreen`: nút tua lùi/tới 10s quanh nút phát; nút tốc độ (hiện "1.0x") mở bottom sheet chọn 0.5/0.75/1.0/1.25/1.5/2.0. Tốc độ lưu trong box `settings` (key hằng) và áp lại khi mở app.
- Thông báo / màn hình khoá: thêm `MediaControl.custom` cho **Yêu thích** (tim rỗng/đầy theo bài hiện tại) và **Shuffle**. Cần vector drawable trong `android/app/src/main/res/drawable/` (`ic_favorite`, `ic_favorite_border`, `ic_shuffle`, `ic_shuffle_on` hoặc tương tự). `androidCompactActionIndices` giữ 3 nút prev/play/next.
  - Handler không gọi Hive: phát sự kiện qua stream (`customEventStream` hoặc `customAction` → stream riêng); `PlayerNotifier` nghe và gọi `LibraryNotifier.toggleFavorite`; trạng thái tim đẩy ngược về handler (ví dụ `handler.setFavoriteState(bool)`) để vẽ lại control.

## Thứ tự & giao việc
| Lượt agent | Task | Ghi chú |
| :--- | :--- | :--- |
| 1 | T0 + T1 | |
| 2 | T2 + T3 | T2 có Kotlin → bắt buộc build APK debug |
| 3 | T4 | Đụng Hive model + backup |
| 4 | T5 + T6 | T6 dùng `toggleFavorite` của T4 |

Sau mỗi lượt: Opus review diff, sửa lỗi, chạy lại analyze/test/build, commit trên nhánh `feature/music-player-v3` (chưa push).

---

## T7 – Sửa chính tả lời bài hát theo LRC nhưng khớp giọng hát thực tế (bổ sung 2026-12-05)

**Vấn đề:** `proofreadLyricsWithLrcLib` (`lib/features/lyrics/data/ai_lyrics_service.dart`) bắt AI "COPY NGUYÊN VĂN" từ LRCLIB → chỗ ca sĩ hát khác bản chuẩn (đổi `anh`↔`em` khi ca sĩ khác giới hát lại, thêm/bớt "ơi", đổi vài từ) bị ghi đè sai. Ngoài ra mốc thời gian được đọc lại từ JSON AI trả về (AI có thể làm lệch/thêm/bớt dòng) và kết quả lưu đè ngay không cho xem trước.

**Nguyên tắc mới:** bản AI nghe từ file nhạc = **nguồn sự thật về NỘI DUNG** (từ nào được hát); bản LRC = **từ điển chính tả** (dấu, cách viết, từ bị nghe nhầm âm gần).

### 7.1 Ghép theo chỉ số, mốc thời gian do code giữ
- Gửi AI danh sách `{"i": <chỉ số>, "text": "..."}` (không gửi/không nhận `time`). AI trả `{"lines":[{"i":0,"text":"..."}]}`.
- Hàm thuần `mergeProofread(original: List<LyricLine>, fixedByIndex: Map<int,String>) → List<LyricLine>`: giữ nguyên thời gian + số dòng + thứ tự của bản gốc; chỉ số thiếu/rỗng/không hợp lệ → giữ câu gốc. Áp dụng cho cả lời có mốc và lời thường.

### 7.2 Prompt mới (sửa chính tả)
- Bản nghe là nội dung thật; bản LRC chỉ để sửa chính tả. Thay chữ khi: sai dấu/thiếu dấu, nghe nhầm âm gần (vd "dzậy"→"vậy", "chời"→"trời"), viết sai.
- **Giữ nguyên theo bản nghe** khi: từ phát âm khác rõ so với bản chuẩn — đặc biệt đại từ xưng hô (`anh/em/tôi/ta/mình/người/cô/chàng/nàng/...`; bài có thể do ca sĩ khác giới hát), từ đệm thêm/bớt ("ơi", "à", "này"), từ lặp, câu ad-lib/rap không có trong bản chuẩn.
- Không thêm câu từ bản chuẩn mà bản nghe không có; không gộp/tách dòng.
- Nêu ví dụ cụ thể trong prompt (anh↔em).

### 7.3 Lưới an toàn bằng code (thuần Dart, có unit test) – `lib/features/lyrics/domain/lyrics_proofread_guard.dart`
- `guardProofreadLine(heard, fixed) → ({String text, bool reverted, int restoredWords})`:
  - Tách từ, so sánh trên chuỗi đã bỏ dấu (`foldVietnamese` ở `lib/core/util/vi_normalize.dart`), căn từ bằng LCS.
  - Cặp từ bị thay mà **cả hai đều là đại từ xưng hô** (tập hằng số) và khác nhau sau khi bỏ dấu → khôi phục từ của bản nghe (giữ vị trí, giữ chữ hoa đầu câu nếu có).
  - Nếu độ khớp (số từ khớp sau bỏ dấu / max(số từ hai câu)) < 0.5 → coi AI lấy nhầm câu, trả lại nguyên câu nghe (`reverted = true`).
- `mergeProofread` gọi guard cho từng dòng; service trả về kèm thống kê `ProofreadResult { LyricsEntry entry; int changedLines; int protectedWords; int revertedLines; List<(String before, String after)> changes }`.

### 7.4 Xem trước trước khi lưu
- `lyrics_view.dart` `_proofreadWithAi`: không lưu ngay. Hiện bottom sheet/dialog "Xem thay đổi": số câu sửa, số chỗ giữ theo giọng hát, danh sách câu đổi (trước → sau, tối đa ~50, cuộn được). Nút "Áp dụng" (lưu) / "Huỷ". Không có thay đổi → SnackBar "Lời đã khớp bản chuẩn, không cần sửa".

### 7.5 Prompt tạo lời (`_generateFullSong`, `_generateChunked`)
- Sửa đoạn "Lời tham khảo" theo cùng nguyên tắc: chép theo đúng giọng hát; chỉ dùng tham khảo để viết đúng chính tả; nếu ca sĩ hát khác (đại từ anh/em, từ đệm, câu thêm) thì chép theo giọng hát.
- Áp dụng guard đại từ (7.3) không cần cho bước tạo lời (không có bản "nghe" riêng) – chỉ đổi prompt.

### Ngoài phạm vi
- Gửi lại audio ở bước sửa chính tả (tốn thêm lượt API) – để sau nếu guard + prompt chưa đủ.

---

## T8 – Bước tự rà soát lần cuối cho lời bài hát (bổ sung 2026-12-05)

**Vấn đề:** sau khi tạo lời / sửa chính tả vẫn còn **lặp từ** (vd "anh anh yêu em", "yêu yêu") và **sai chính tả**. Nguồn lặp có thể: AI nghe vấp, ghép đoạn ở chế độ cắt khúc 60s (câu nằm vắt qua mốc cắt xuất hiện ở cả 2 đoạn), AI sửa chính tả chèn thêm từ.

### 8.1 Kiểm tra máy móc (thuần Dart, unit test) – `lib/features/lyrics/domain/lyrics_lint.dart`
- `isValidVietnameseSyllable(String word) → bool`: tách phụ âm đầu (b c ch d đ g gh gi h k kh l m n ng ngh nh p ph qu r s t th tr v x, hoặc rỗng) + vần (bỏ dấu thanh) thuộc tập vần hợp lệ của tiếng Việt + kiểm tra thanh với vần tắc (vần kết thúc p/t/c/ch chỉ đi với sắc/nặng). Không phân biệt hoa thường. Chính tả ghép: `k/gh/ngh` chỉ trước i/e/ê; `c/g/ng` không đứng trước i/e/ê (trừ `gi`).
- `lintLine(String text) → List<LyricIssue>` với `LyricIssue { kind: repeatedWord | invalidSyllable, wordIndex, word }`:
  - `repeatedWord`: hai từ liền nhau giống hệt (sau `foldVietnamese`). **Không** đánh dấu khi là láy/điệp hợp lệ phổ biến: danh sách cho phép (mãi, dần, xa, hoài, từng, nhẹ, chầm, la, na, oh, ah, yeah, hey, baby…; agent bổ sung hợp lý) hoặc khi cụm lặp ≥ 3 lần (la la la).
  - `invalidSyllable`: từ có ký tự tiếng Việt đặc thù (dấu/ă/â/ê/ô/ơ/ư/đ) mà không hợp lệ; hoặc từ ASCII thuần không hợp lệ **và** không phải từ tiếng Anh thường gặp → để tránh báo nhầm tiếng Anh, chỉ báo ASCII khi chuỗi trông như tiếng Việt viết thiếu dấu bị hỏng (agent quyết định tiêu chí, ghi lại; ưu tiên ít báo nhầm).
- `dedupeAdjacentLines(List<LyricLine>) → List<LyricLine>`: bỏ dòng liền kề có chữ giống nhau (sau fold) **và** mốc thời gian cách nhau < 4s (trùng do ghép đoạn). Dòng điệp khúc lặp hợp lệ thường cách nhau xa hơn → giữ.

### 8.2 Rà soát AI lần cuối – trong `ai_lyrics_service.dart`
- Hàm `_finalReview({settings, song, lines, heardLines?, referencePlain?, onStage})`:
  1. Chạy `lintLine` cho mọi dòng. Không có vấn đề → bỏ qua gọi AI.
  2. Có vấn đề → 1 lượt `generateJson` (text, không audio), gửi **chỉ các dòng có vấn đề** kèm 1 dòng trước/sau làm ngữ cảnh, nêu rõ vấn đề từng dòng (từ lặp ở vị trí nào, từ nghi sai chính tả nào), kèm bản LRC tham khảo nếu có. Yêu cầu: chỉ sửa đúng chỗ được nêu; bỏ từ lặp do nghe vấp nhưng giữ điệp từ có chủ ý; sửa chính tả; KHÔNG đổi đại từ/từ khác; trả `{"lines":[{"i":..,"text":..}]}`.
  3. Ghép lại bằng `mergeProofread` với **bản gốc trước rà soát** làm "heard" → guard đại từ + revert câu lệch vẫn áp dụng.
  4. Lint lại; số vấn đề còn lại trả ra ngoài (`remainingIssues`).
  - Lỗi mạng/AI ở bước rà soát → không làm hỏng kết quả, dùng bản trước rà soát và ghi nhận "chưa rà soát được".
- Áp dụng:
  - `proofreadLyricsWithLrcLib`: sau merge → `_finalReview`. `ProofreadResult` thêm `reviewFixed` (số chỗ bước rà soát sửa) và `remaining` (danh sách vấn đề còn lại theo dòng).
  - `generateKaraokeLyrics` (cả full và chunked): `dedupeAdjacentLines` → `_finalReview` (heard = bản vừa tạo). Chunked: dedupe trước khi format.
  - `onStage`: "Đang rà soát lần cuối..."

### 8.3 UI
- Màn xem trước sửa chính tả: thêm dòng "Rà soát lần cuối: sửa thêm N chỗ"; nếu còn vấn đề → mục "Cần kiểm tra lại (M)" liệt kê câu + từ nghi vấn (tô màu cam). Danh sách thay đổi vẫn tính so với bản gốc ban đầu.
- Sau khi tạo lời mới: SnackBar kèm "đã rà soát, còn M chỗ cần kiểm tra" nếu M > 0.
- Màn hiển thị lời (`lyrics_view.dart`): không cần tô lỗi (ngoài phạm vi).

---

## T9 – Đối chiếu LRC lần cuối: không thiếu từ, không cắt từ láy (bổ sung 2026-12-05)

**Vấn đề:** sau T7/T8 vẫn còn **thiếu từ** (AI nghe sót) và **từ láy/điệp bị cắt mất 1 từ** ("mãi mãi" → "mãi") — có thể do AI nghe sót, hoặc bước rà soát T8 coi là "lặp do nghe vấp" rồi xoá.

**Nguyên tắc:** bản LRC là chuẩn về **đủ từ**; bản nghe là chuẩn về **từ nào được hát khi hai bên khác nhau**. Phân biệt:
- **Thiếu (deletion):** LRC có từ, bản lời KHÔNG có gì ở vị trí đó → **bổ sung** từ LRC.
- **Khác (substitution):** cả hai đều có từ nhưng khác nhau → **giữ bản lời** (ca sĩ hát khác: anh/em…), như T7.

### 9.1 Ngăn cắt từ láy ngay từ T8
- `lintLine(text, {Set<String> allowedRepeats})`: từ lặp liền kề mà chính bản LRC cũng có cặp lặp đó (so sau `foldVietnamese`) → không báo. `finalReview` truyền tập này lấy từ bản LRC.
- Prompt rà soát T8: thêm "giữ nguyên từ láy/điệp từ có trong bản LRC".

### 9.2 Đối chiếu từng câu (thuần Dart, unit test) – `lib/features/lyrics/domain/lyrics_reference_check.dart`
- `matchReferenceLines(List<LyricLine> lines, List<String> refLines) → List<int?>`: mỗi câu lời → chỉ số câu LRC khớp nhất (độ khớp từ sau bỏ dấu ≥ 0.6), ưu tiên câu LRC ngay sau câu khớp trước đó (giữ thứ tự), cho phép lặp lại câu LRC (điệp khúc hát nhiều lần). Không khớp → null.
- `fillMissingWords(String line, String refLine) → ({String text, List<String> added})`: căn từ bằng LCS (bỏ dấu, có thể tái dùng ý tưởng ở `lyrics_proofread_guard.dart`). Với mỗi khoảng chưa khớp: phía lời **rỗng** và phía LRC có 1–3 từ → chèn từ LRC (giữ chính tả LRC) đúng vị trí; khoảng có từ ở cả hai phía → giữ nguyên lời. Không chèn nếu độ khớp câu < 0.6. Giữ dấu câu/viết hoa hợp lý.
- `findMissingLines(...)`: câu LRC nằm giữa hai câu LRC đã khớp liên tiếp (lời i ↔ LRC a, lời i+1 ↔ LRC b, a < k < b) mà không câu lời nào khớp → câu thiếu; chèn với mốc thời gian chia đều giữa lời i và lời i+1 (chỉ khi khoảng cách ≥ 1.5s × số câu chèn; không đủ thì chỉ báo). Lời không có mốc → chèn vào đúng vị trí, không cần mốc.
- `referenceCheck(lines, refPlain) → ReferenceCheckResult { lines, addedWords (danh sách theo dòng), insertedLines, unmatchedRefLines (câu LRC vẫn không tìm thấy, chỉ báo) }`.

### 9.3 Gắn vào luồng – `ai_lyrics_service.dart`
- Bước cuối cùng, sau `finalReview`, **chỉ khi có bản LRC**: `referenceCheck`. Sau đó lint lại để cập nhật `remaining`.
- Áp dụng cho `proofreadLyricsWithLrcLib` và `generateKaraokeLyrics` (full + chunked). `onStage`: "Đang đối chiếu với bản LRC lần cuối...".
- Không có LRC → bỏ qua, kết quả ghi `referenceChecked = false`.

### 9.4 UI – `lyrics_view.dart`
- Xem trước sửa chính tả: dòng "Đối chiếu LRC: bổ sung N từ, M câu" (hoặc "không có bản LRC để đối chiếu"); trong danh sách thay đổi tô xanh lá các từ/câu được bổ sung; mục "Câu trong LRC không tìm thấy (K)" nếu có.
- Tạo lời mới: SnackBar thêm "bổ sung N từ, M câu từ LRC".

---

## T10 – AI nghe lại để xác nhận chỗ nghi vấn (bổ sung 2026-12-05, làm sau T9)

**Lý do:** code (T9) căn đúng từ thiếu trong câu đã khớp, nhưng **không biết** (a) câu LRC nghi thiếu có thật sự được hát không và hát lúc nào, (b) từ được bổ sung là AI nghe sót hay ca sĩ cố ý bỏ. Chỉ âm thanh trả lời được → nghe lại **đúng đoạn ngắn** quanh chỗ nghi vấn.

### 10.1 Native cắt đoạn theo mốc – `AudioChunkerNative.kt` + `audio_chunker.dart`
- Method mới `cutRange(srcPath, startMs, endMs, outPath)` (cùng channel hiện có): MediaExtractor `seekTo(startUs, SEEK_TO_PREVIOUS_SYNC)` → ghi sample đến `endUs` bằng MediaMuxer MPEG_4; trả `{path, actualStartMs, durationMs}` (`actualStartMs` = thời điểm sample đầu tiên thật sự ghi, để quy đổi mốc chính xác). Chạy nền. Chỉ hỗ trợ AAC/mp4a như `splitToChunks`; định dạng khác → trả null.
- Dart: `AudioChunker.cutRange(...)` → `AudioClip?`; file tạm trong thư mục tạm riêng, luôn dọn sau khi dùng.

### 10.2 Chọn chỗ nghi vấn (thuần Dart, unit test) – `lib/features/lyrics/domain/lyrics_verify_plan.dart`
- Từ `ReferenceCheckResult` (T9) + danh sách câu có mốc:
  - **Loại A – câu LRC nghi thiếu:** cửa sổ = [mốc câu lời i − 1s, mốc câu lời i+1 + 1s] (câu cuối: + 8s, giới hạn độ dài bài).
  - **Loại B – câu có từ được bổ sung:** cửa sổ = [mốc câu − 1s, mốc câu kế + 0.5s].
- Cửa sổ tối đa 30s (dài hơn → cắt quanh phần giữa, ghi chú); gộp các cửa sổ chồng nhau thành một lượt nghe (một clip có thể chứa nhiều câu hỏi).
- Giới hạn **tối đa 6 lượt nghe** mỗi lần chạy (ưu tiên loại A, rồi B theo số từ bổ sung giảm dần); phần dư chỉ báo.
- Lời không có mốc thời gian → không tạo kế hoạch nghe (chỉ báo như T9).

### 10.3 Gọi AI nghe – `ai_lyrics_service.dart` `verifyWithAudio(...)`
- Mỗi lượt: cắt clip (10.1) → `generateRawWithAudio` với prompt liệt kê câu hỏi:
  - A: "Câu sau có được hát trong đoạn này không: «...»? Nếu có, giây bắt đầu (tính từ đầu đoạn) và chép đúng từng từ ca sĩ hát."
  - B: "Câu này ca sĩ hát là phiên bản 1 «...» (có từ bổ sung) hay phiên bản 2 «...» (không có), hay khác? Chép đúng từng từ."
  - Trả JSON `{"answers":[{"q":0,"sung":true,"start":"05.2","text":"..."}]}`; nhắc nguyên tắc: chép đúng giọng hát, LRC chỉ để chính tả.
- Không cắt được clip (MP3, lỗi native) → **dự phòng**: gộp tất cả câu hỏi vào **một** lượt gửi cả file, mỗi câu hỏi kèm khoảng thời gian tuyệt đối "từ mm:ss đến mm:ss".
- Áp dụng kết quả:
  - A, `sung = true`: chèn câu với mốc = đầu clip thật (`actualStartMs`) + `start`, kẹp giữa mốc câu trước/sau (cách ≥ 0.3s); text qua `guardProofreadLine` với câu LRC (giữ đại từ AI nghe) rồi lint. `sung = false` → không chèn, đánh dấu "đã xác nhận không hát".
  - B: chọn phiên bản theo AI (1 → giữ từ bổ sung; 2 → bỏ từ bổ sung; khác → dùng text AI nghe qua guard với câu hiện tại).
  - Câu trả lời thiếu/không hợp lệ/lỗi mạng ở một lượt → giữ nguyên kết quả T9 cho các câu hỏi đó, không làm hỏng cả bài.
- Hàm áp dụng kết quả là thuần Dart (`applyVerification(...)` trong `lyrics_verify_plan.dart`), unit test kỹ (kẹp mốc, sung=false, phiên bản 1/2/khác, câu trả lời rác).

### 10.4 Gắn vào luồng & UI
- Thứ tự cuối cùng: ... → `finalReview` (T8) → `referenceCheck` (T9) → **`verifyWithAudio` (T10)** → lint lại. Chỉ chạy khi có LRC + lời có mốc + có chỗ nghi vấn. `onStage`: "AI đang nghe lại đoạn x/y để xác nhận...".
- Cài đặt AI: thêm công tắc "Nghe lại để xác nhận chỗ nghi vấn" (mặc định bật, lưu trong `AiSettings`, có trong backup như các field khác – đọc tuỳ chọn).
- Xem trước: dòng "Nghe lại xác nhận: chèn N câu, giữ M từ bổ sung, bỏ K từ"; câu chèn tô xanh kèm biểu tượng tai nghe; mục "Chưa xác nhận được (P)".
