# Rules & Checklist phát triển: Đa Ngôn Ngữ (Multi-Language)

> Tài liệu nguồn: [KE_HOACH_DA_NGON_NGU.md](KE_HOACH_DA_NGON_NGU.md). Khi kế hoạch và file này khác nhau, **file này thắng** (đã đối chiếu với code ngày 25/11/2026, commit `eef7643`).
> Thư mục làm việc: `kids_english_app/app/`.

## 0. Phạm vi đợt này

| Giai đoạn kế hoạch | Đợt này? | Ghi chú |
|---|---|---|
| **GĐ1 – Lõi đa ngôn ngữ (code + test)** | **CÓ** | Toàn bộ 6 bước mục 3 của kế hoạch |
| GĐ2 – Sản xuất 5 gói tiếng Nhật `ja_t01..ja_t05` | Không | Làm sau khi GĐ1 được duyệt (cần sinh giọng đọc, bài hát Suno) |
| GĐ3 – 20 chủ đề Nhật + ngôn ngữ thứ 3 | Không | |

GĐ1 phải chạy được **dù máy chưa có gói tiếng Nhật nào** (trạng thái rỗng thân thiện).

---

## 1. Quy tắc chung

- **R1 – Tương thích ngược tuyệt đối.** Chế độ `en` phải giống hệt hiện tại: cùng chuỗi tiếng Anh, cùng file audio `audio/instructions/*.mp3`, cùng ID chủ đề/bài/từ, dữ liệu Hive cũ (tiến độ, Leitner, cài đặt) dùng tiếp không migrate. JSON không có `lang` = `'en'`.
- **R2 – Không thêm dependency.** Không dùng `flutter_localizations`/ARB cho đợt này (chuỗi học nằm trong `LanguageConfig`, Khu phụ huynh vẫn tiếng Việt).
- **R3 – Không `if (lang == 'ja')` trong widget.** Mọi khác biệt theo ngôn ngữ đi qua `LanguageConfig` / `LanguagePrompts`. Thêm `zh`/`ko` sau này chỉ là thêm 1 mục cấu hình.
- **R4 – Không `print` mới**; `flutter analyze` giữ đúng 8 info `avoid_print` cũ.
- **R5 – Không commit.** Không sửa `content_packs/`, `docs/packs/`, `assets/`, `ios/`, `android/`.
- **R6 – Test tất định**, không gọi mạng/plugin thật (dùng fake như các test hiện có).
- **R7 – Giao diện:** Khu của bé hiển thị 100% ngôn ngữ đang học (+ gợi ý tiếng Việt qua `viHints` như cũ). Khu phụ huynh luôn tiếng Việt.

---

## 2. `LanguageConfig` (`lib/data/languages.dart`)

- **L1 –** `LanguageConfig { code, ttsLocale, nameVi, nativeName, flag, ttsRate, showReading, prompts, locale }` (`locale` = `Locale(code)` dùng cho hiển thị chữ – xem L6).
- **L2 –** `LanguagePrompts` chứa **mọi** câu Momo nói/hiển thị trong khu của bé, gồm cả các câu **chưa có trong kế hoạch** nhưng đang viết cứng trong code. Bắt buộc rà toàn bộ bằng grep; danh sách tối thiểu:
  - `warmup_activity`, `discover_activity`, `tap_find_activity`, `memory_match_activity`, `drag_drop_activity`, `repeat_record_activity` ("Say: …", "I'm listening!"… "I can't hear you! Let's try again!", "Good try! Let's keep going!", "Awesome! You sound great!", "Tap to Speak", "Listening…", "That's you!"), `simon_says_activity`, `celebrate_activity`, `balloon_pop_activity`, `feed_momo_activity`, `review_session_screen` ("You are a Review Super Star!", hộp thoại "Quit review?"/Yes/No), `lesson_player_screen` (hộp thoại thoát), `bedtime_sleep_screen`, `screens.dart` (nút "Review", "Sing Song", nhãn khác trong khu của bé), `song_karaoke_screen`.
  - Câu có từ vựng dùng **template** `{word}` + hàm format; không nối chuỗi trong widget.
  - Mỗi câu Momo **nói** có kèm bản tiếng Việt (`…Vi`) khi hiện tại code đã có `viText`.
- **L3 –** `'en'`: chuỗi **giống hệt từng ký tự** chuỗi hiện có; `instructionDir = 'audio/instructions'`.
- **L4 –** `'ja'`: câu ngắn, Hiragana (Katakana cho từ mượn), giọng thân thiện cho trẻ 4 tuổi; `ttsLocale 'ja-JP'`, `showReading: true`, `instructionDir = 'audio/instructions/ja'` (chưa có file → `AudioService` tự rơi xuống TTS `ja-JP`, **không bao giờ phát mp3 tiếng Anh trong chế độ `ja`**).
- **L5 –** `LanguageRegistry.of(code)` trả cấu hình; mã lạ/không hỗ trợ → `'en'` (không crash). `kSupportedLanguages` = `en`, `ja`.
- **L6 –** Chữ của ngôn ngữ học (từ, câu, lời bài hát, prompt) hiển thị với `TextStyle(locale: config.locale)` để Kanji không bị vẽ theo glyph tiếng Trung.

## 3. Models (`lib/data/models.dart`)

- **M1 –** `Topic.lang` (mặc định `'en'`); tiêu đề đọc `title_en ?? title` (giữ tên field Dart `titleEn` để không phá code).
- **M2 –** `Word.reading` ← `reading ?? romaji ?? pinyin`; `LyricLine.reading` tuỳ chọn.
- **M3 –** Quy ước ID: ngôn ngữ ≠ `en` có tiền tố `<lang>_` cho topic/lesson/word/sentence id. `validateTopic` cảnh báo (trả lỗi) nếu `lang != 'en'` mà `topic.id` không bắt đầu bằng `'<lang>_'`.

## 4. Audio (`lib/core/media.dart`)

- **A1 –** `AudioService` nhận thêm `String Function() activeLanguageCode`; TTS fallback dùng `ttsLocale` + `ttsRate` của ngôn ngữ đang học; đổi locale chỉ khi khác locale đang đặt (`_activeTtsLocale`).
- **A2 –** Gợi ý tiếng Việt vẫn `vi-VN`; lần phát sau tự về locale ngôn ngữ học (giữ hành vi `_ttsReady = false` hiện có dưới dạng mới).
- **A3 –** Giữ nguyên cấu hình TTS iOS vừa thêm (`_configureIosTts`), không phá.
- **A4 –** `instruction(...)` nhận đường dẫn đã ghép `instructionDir`; widget không tự ghép `'audio/instructions/'`.

## 5. Trạng thái & lọc (`storage.dart`, `providers.dart`)

- **S1 –** `SettingKeys.activeLanguage` (mặc định `'en'`), `SettingKeys.enabledSyncLanguages` (List<String>, mặc định **tất cả ngôn ngữ hỗ trợ**). Đọc phòng thủ (giá trị hỏng → mặc định).
- **S2 –** `AppSettings.activeLanguage` + `setActiveLanguage`; `activeLanguageConfigProvider`.
- **S3 –** `allTopicsProvider` (mọi ngôn ngữ) và `topicsProvider` (lọc theo `activeLanguage`). Rà **mọi** nơi dùng `topicsProvider` và quyết định đúng nguồn:
  - Bản đồ, `TopicScreen`, bài học, bài hát, ôn tập (`reviewSummaryProvider`), Học cùng con, Báo cáo tiến độ → `topicsProvider`.
  - Tab Gói chủ đề, xoá gói, đồng bộ Drive → `allTopicsProvider`.
  - Mọi chỗ đang `ref.invalidate(topicsProvider)` sau khi cài/xoá gói → invalidate `allTopicsProvider` (topicsProvider tự tính lại).
- **S4 –** Đổi ngôn ngữ khi app đang chạy: bản đồ, ôn tập, báo cáo cập nhật ngay; phiên ôn tập/bài học đang mở không bị đổi giữa chừng.

## 6. Giao diện

- **U1 – Bản đồ rỗng:** ngôn ngữ đang chọn chưa có chủ đề → Momo + thông điệp thân thiện (theo ngôn ngữ học) + không có nút Review; không lỗi, không spinner vô tận.
- **U2 –** Huy hiệu cờ nhỏ cạnh tên bé trên bản đồ.
- **U3 –** `DiscoverActivity`, `SongKaraokeScreen` hiển thị `reading` (chữ nhỏ, xám) khi `showReading && reading != null/empty`.
- **U4 – Khu phụ huynh / Cài đặt:** mục "Ngôn ngữ học của bé" (thẻ chọn lớn: cờ + tên Việt + tên bản ngữ). Chọn ngôn ngữ chưa có chủ đề → thẻ gợi ý + nút sang tab "Gói chủ đề".
- **U5 – Tab Gói chủ đề:** chip lọc `Tất cả | 🇬🇧 … | 🇯🇵 …` (tự sinh theo ngôn ngữ có trong gói đã cài + ngôn ngữ hỗ trợ); cờ trên mỗi thẻ chủ đề; trong khối Drive chọn "Ngôn ngữ đồng bộ" (lưu `enabledSyncLanguages`).
- **U6 – Kho từ vựng (Báo cáo tiến độ)** chỉ hiện từ của ngôn ngữ đang học; tiêu đề ghi rõ ngôn ngữ.

## 7. Google Drive & công cụ đóng gói

- **D1 –** `index.json` có `lang` cho mỗi gói (thiếu = `'en'`).
- **D2 –** `DriveSyncService.syncNow({Set<String>? allowedLangs})`: bỏ qua gói có `lang` ngoài tập cho phép (đếm vào "bỏ qua", không phải lỗi). File không có trong `index.json` (fallback theo `modifiedTime`): suy `lang` từ tiền tố tên file `<code>_` nếu `code` thuộc ngôn ngữ hỗ trợ, ngược lại `'en'`.
- **D3 –** Nút đồng bộ tay và đồng bộ ngầm đều truyền `enabledSyncLanguages`.
- **D4 –** `tools/pack_topic.dart` ghi `lang` (`topic['lang'] ?? 'en'`) vào mục index; chạy lại trên gói `en` hiện có không đổi gì khác ngoài thêm `lang`.

---

## 8. Checklist GĐ1

**Cấu hình & model**
- [ ] `lib/data/languages.dart` (L1–L6), `en` giống hệt chuỗi cũ
- [ ] `Topic.lang`, `Word.reading`, `LyricLine.reading`, `validateTopic` kiểm tra tiền tố (M1–M3)

**Audio**
- [ ] `AudioService` đa ngôn ngữ (A1–A4); chế độ `ja` không phát mp3 hướng dẫn tiếng Anh

**Trạng thái**
- [ ] `activeLanguage`, `enabledSyncLanguages`, `activeLanguageConfigProvider` (S1–S2)
- [ ] `allTopicsProvider` / `topicsProvider` + rà mọi chỗ dùng/invalidate (S3–S4)

**Gỡ hardcode**
- [ ] Mọi chuỗi khu của bé trong danh sách L2 chuyển sang `LanguagePrompts` (kết quả grep chuỗi tiếng Anh trong `lib/features` ngoài `parent/` chỉ còn trong `languages.dart`)

**Giao diện**
- [ ] Bản đồ rỗng thân thiện, cờ ngôn ngữ (U1–U2)
- [ ] `reading` ở Discover & Karaoke (U3)
- [ ] Chọn ngôn ngữ trong Khu phụ huynh + gợi ý tải gói (U4)
- [ ] Lọc/cờ/ngôn ngữ đồng bộ ở tab Gói chủ đề (U5), Kho từ vựng theo ngôn ngữ (U6)

**Drive & công cụ**
- [ ] `lang` trong index, lọc `allowedLangs`, suy `lang` cho file fallback (D1–D3)
- [ ] `pack_topic.dart` ghi `lang` (D4)

**Test** (`test/multilang_test.dart` + cập nhật test cũ nếu cần)
- [ ] JSON không có `lang` → `'en'`; `title`/`title_en`; `reading`/`romaji`/`pinyin`
- [ ] `topicsProvider` lọc đúng theo ngôn ngữ; đổi ngôn ngữ → danh sách đổi
- [ ] `reviewSummaryProvider` tách biệt `en`/`ja` (từ `ja` không lọt vào ôn tập `en` và ngược lại)
- [ ] `LanguageRegistry.of('xx')` → `en`; prompt `en` khớp chuỗi cũ (vài câu đại diện)
- [ ] TTS fallback dùng `ja-JP` khi ngôn ngữ `ja`; về đúng locale sau gợi ý tiếng Việt
- [ ] Drive: `allowedLangs` bỏ qua gói khác ngôn ngữ; suy `lang` theo tiền tố file fallback
- [ ] Bản đồ rỗng khi ngôn ngữ chưa có chủ đề (không lỗi, không nút Review)
- [ ] Widget hiển thị `reading` khi `showReading`
- [ ] `validateTopic` bắt lỗi thiếu tiền tố `<lang>_`

**Nghiệm thu**
- [ ] `flutter analyze`: đúng 8 info cũ
- [ ] `flutter test`: 100% xanh (hiện có 98 test)
- [ ] `flutter build apk --debug` thành công

## 9. Báo cáo bàn giao (agent → reviewer)
1. File tạo/sửa (1 dòng/file). 2. Điểm lệch so với kế hoạch/rules + lý do. 3. Dòng tổng kết nguyên văn của analyze/test/build. 4. Những gì chưa kiểm chứng. 5. Kết quả grep chuỗi tiếng Anh còn sót (L2).
