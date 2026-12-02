# KẾ HOẠCH TRIỂN KHAI CHI TIẾT: KIẾN TRÚC ĐA NGÔN NGỮ MỞ RỘNG (MULTI-LANGUAGE)
## Ứng dụng "Bé Vui Ngoại Ngữ / Kids English" (Hỗ trợ Anh, Nhật & Dễ dàng mở rộng Trung, Hàn, Pháp...)

> **Ngày lập:** 25/11/2026
> **Tài liệu liên quan:**
> - [KE_HOACH_NAP_CHU_DE_GOOGLE_DRIVE.md](file:///d:/workspace/ai_project/kids_english_app/docs/KE_HOACH_NAP_CHU_DE_GOOGLE_DRIVE.md)
> - [KE_HOACH_MO_RONG_20_CHU_DE.md](file:///d:/workspace/ai_project/kids_english_app/docs/KE_HOACH_MO_RONG_20_CHU_DE.md)
> - [KE_HOACH_TRIEN_KHAI_ON_TAP_THONG_MINH.md](file:///d:/workspace/ai_project/kids_english_app/docs/KE_HOACH_TRIEN_KHAI_ON_TAP_THONG_MINH.md)

---

## 1. Mục Tiêu & Nguyên Tắc Kiến Trúc

Chuyển đổi ứng dụng từ kiến trúc đơn ngôn ngữ (hardcode Tiếng Anh `en-US`) sang **kiến trúc Đa ngôn ngữ hướng dữ liệu (Data-Driven Multi-Language)** đáp ứng 5 tiêu chí cốt lõi:

1. **Không nhiễu ngôn ngữ cho trẻ 4 tuổi (Strict Language Isolation):** Khi đang ở chế độ ngôn ngữ nào (`en`, `ja`, `zh`, `ko`...), toàn bộ Bản đồ đảo, lời chào/khen của Momo, TTS fallback, Bài hát Karaoke, Ôn tập Thông minh Leitner (`ReviewSummary`), và tab *Học cùng con* chỉ hiển thị **100% ngôn ngữ đó**.
2. **Mở rộng không giới hạn (Extensible Beyond EN/JA):** Không viết `if (lang == 'ja')` rải rác trong UI. Mọi thông số đặc thù của một ngôn ngữ (mã TTS, tốc độ đọc, cờ, dòng phiên âm Romaji/Pinyin, bộ câu thoại Momo) được tập trung trong bảng cấu hình `LanguageConfig`.
3. **Phát hành nội dung linh hoạt qua `.bvpack` trên Google Drive:** Mỗi ngôn ngữ mới được phát hành qua các gói `.bvpack` riêng (`ja_t01_hello.bvpack`, `zh_t01_hello.bvpack`...), tự do thay đổi từ vựng, văn hóa, bài hát mà **không cần cài lại APK**.
4. **Tái sử dụng 100% tài sản hình ảnh PNG:** Các từ vựng chung (Động vật, Màu sắc, Trái cây, Giao thông...) có thể dùng lại bộ 344+ ảnh PNG có sẵn, chỉ cần vẽ thêm cho các từ đặc trưng văn hóa (VD: *Sushi, Onigiri, Sakura, Shinkansen*).
5. **Tương thích ngược 100%:** Toàn bộ 25 chủ đề tiếng Anh (`t01..t25`), dữ liệu tiến độ & hộp Leitner hiện có của bé trong Hive hoạt động nguyên vẹn không cần migrate phức tạp.

---

## 2. Thiết Kế Kiến Trúc Tổng Thể

```mermaid
flowchart TD
    Settings["Cài đặt Phụ huynh: activeLanguage ('en' | 'ja' | 'zh' | 'ko')"] --> Registry["LanguageRegistry (LanguageConfig + Prompts + TTS Locale)"]
    Settings --> Filter["topicsProvider (Lọc allTopicsProvider theo activeLanguage)"]
    
    AllTopics["allTopicsProvider (Built-in Assets + Installed .bvpack)"] --> Filter
    AllTopics --> PackTab["Tab Gói chủ đề (Lọc theo ngôn ngữ + Đồng bộ Drive)"]
    
    Filter --> Map["Bản đồ Bé (KidHomeScreen - chỉ hiện đảo của ngôn ngữ đang chọn)"]
    Filter --> Review["Ôn tập Thông minh Leitner (reviewSummaryProvider - chỉ ôn từ ngôn ngữ đang chọn)"]
    Filter --> LearnTogether["Tab Học cùng con & Báo cáo tiến độ"]
    
    Registry --> Audio["AudioService (Tự chuyển TTS en-US / ja-JP / zh-CN + giữ vi-VN cho gợi ý Việt)"]
    Registry --> Activities["Activities (Warmup, Discover, DragDrop, BalloonPop, FeedMomo, Celebrate)"]
```

---

## 3. Chi Tiết Thay Đổi Kỹ Thuật Theo Từng Lớp

### Bước 1: Tạo hệ thống Cấu hình Ngôn ngữ (`lib/data/languages.dart`)
Tạo file mới `kids_english_app/app/lib/data/languages.dart` chứa toàn bộ đặc tả cho từng ngôn ngữ:

```dart
class LanguagePrompts {
  final String warmupTitle;       // EN: "Hello! Are you ready?" | JA: "こんにちは！じゅんびはいい？"
  final String warmupSpeech;      // Câu Momo đọc khi bắt đầu bài
  final String readyButton;       // EN: "I'm Ready!" | JA: "いくよ！"
  final String singSongButton;    // EN: "Sing Song" | JA: "うたおう"
  final String reviewButton;      // EN: "Review" | JA: "ふくしゅう"
  final String dragPrompt;        // Template: "Drag {word} into the box!" | "{word} を はこに いれてね！"
  final String balloonPrompt;     // Template: "Pop {word}!" | "{word} を わってね！"
  final String feedPrompt;        // Template: "Give Momo {word}!" | "モモに {word} を あげてね！"
  final String celebrateTitle;    // EN: "You are amazing!" | JA: "すごいね！やったー！"
  final String celebrateSpeech;   // Câu khen khi xong bài
  final String tryAgainSpeech;    // EN: "Oops! Try again!" | JA: "おしい！もういちど！"
  final List<String> praiseSpeeches; // Danh sách câu khen ngẫu nhiên
  final String sleepTitle;        // Màn hình Momo đi ngủ
  final String sleepSpeech;
  final String instructionDir;    // Thư mục file audio hướng dẫn: 'audio/instructions' (en) hoặc 'audio/instructions/ja'
}

class LanguageConfig {
  final String code;              // ISO 639-1: 'en', 'ja', 'zh', 'ko', 'fr'
  final String ttsLocale;         // BCP-47: 'en-US', 'ja-JP', 'zh-CN', 'ko-KR', 'fr-FR'
  final String nameVi;            // 'Tiếng Anh', 'Tiếng Nhật', 'Tiếng Trung', 'Tiếng Hàn'
  final String nativeName;        // 'English', 'にほんご', '中文', '한국어'
  final String flag;              // '🇬🇧', '🇯🇵', '🇨🇳', '🇰🇷'
  final double ttsRate;           // Tốc độ đọc chuẩn cho bé 4 tuổi (0.40 - 0.45)
  final bool showReading;         // true cho ngôn ngữ tượng hình/phi Latin (Nhật: Romaji, Trung: Pinyin, Hàn: Romanization)
  final LanguagePrompts prompts;
}
```

* **Đăng ký sẵn trong `kSupportedLanguages`:**
  * `'en'` (**Tiếng Anh** – mặc định, giữ nguyên 100% prompt & audio hiện có).
  * `'ja'` (**Tiếng Nhật** – `ja-JP`, `showReading: true` cho Romaji, bộ lời thoại Hiragana dễ thương cho trẻ 4 tuổi).
  * Sẵn sàng cấu trúc mở rộng cho `'zh'` (`zh-CN`, Pinyin), `'ko'` (`ko-KR`, Romanization), `'fr'` (`fr-FR`) khi cần mà **không phải sửa bất kỳ widget UI nào**.

---

### Bước 2: Mở rộng Data Models (`lib/data/models.dart`) — Tương thích ngược 100%

1. **`Topic`:**
   * Thêm `final String lang;` (mặc định `'en'` khi `j['lang'] == null`).
   * Đọc tiêu đề linh hoạt: `titleEn: (j['title'] ?? j['title_en']) as String` (vẫn giữ tương thích 100% với JSON tiếng Anh dùng `title_en`, đồng thời cho phép JSON tiếng Nhật/Trung dùng `title` hoặc `title_en`).
2. **`Word`:**
   * Thêm `final String? reading;` — đọc từ `(j['reading'] ?? j['romaji'] ?? j['pinyin']) as String?`.
   * Ví dụ cho Tiếng Nhật:
     ```json
     {
       "id": "ja_t04_inu",
       "text": "いぬ",
       "reading": "inu",
       "vi": "Con chó",
       "image": "images/topics/ja_t04_animals/dog.png",
       "audio": "audio/words/ja_t04_inu.mp3",
       "sentence": "いぬ だよ！わんわん！",
       "sentence_audio": "audio/sentences/ja_t04_inu_s.mp3"
     }
     ```
3. **`LyricLine` (Karaoke):**
   * Thêm `final String? reading;` (tùy chọn) để hiển thị dòng Romaji/Pinyin nhỏ bên dưới dòng lời tiếng Nhật/Trung trên màn hình `SongKaraokeScreen`, giúp bố mẹ không biết chữ Hiragana vẫn hát Karaoke cùng con được!
4. **Quy ước ID chống xung đột đa ngôn ngữ:**
   * Tiếng Anh (`en`): giữ nguyên `t01_hello`, `t01_hello_l1`, `t04_dog`.
   * Ngôn ngữ khác (`<lang>_`): gắn tiền tố mã ngôn ngữ vào `topic.id`, `lesson.id`, `word.id`, `sentence.id` (VD: `ja_t01_hello`, `ja_t01_hello_l1`, `ja_t01_konnichiwa`).
   * **Hiệu quả:** Dữ liệu tiến độ (`progress`), thống kê Leitner (`word_stats`), và thư mục giải nén `.bvpack` (`packs/<topicId>`) tự động tách biệt hoàn toàn giữa các ngôn ngữ mà **không phải sửa cấu trúc Hive**.

---

### Bước 3: Nâng cấp `AudioService` Đa Ngôn Ngữ (`lib/core/media.dart`)

* Nhận thêm callback `String Function() activeLanguageCode` (tương tự `viHintsEnabled`).
* Thay cờ `_ttsReady` bằng `String? _activeTtsLocale`:
  ```dart
  Future<void> _ensureTts(String locale, {double rate = 0.4, double pitch = 1.1}) async {
    if (_activeTtsLocale == locale) return;
    await _tts.setLanguage(locale);
    await _tts.setSpeechRate(rate);
    await _tts.setPitch(pitch);
    await _tts.awaitSpeakCompletion(true);
    _activeTtsLocale = locale;
  }
  ```
* Khi phát giọng đọc chính (`play`, `playWord`, `instruction`):
  * Ưu tiên phát file `.mp3` trong gói `.bvpack` (`baseDir/$path`) hoặc `assets/$path`.
  * Nếu rơi xuống TTS fallback $\rightarrow$ tự động dùng `LanguageRegistry.of(langCode).ttsLocale` (`en-US`, `ja-JP`, `zh-CN`...).
  * Khi bật **Gợi ý tiếng Việt (`viHints`)**: vẫn đọc nối tiếp bằng `vi-VN` như hiện tại, sau đó `_activeTtsLocale` tự động chuyển lại ngôn ngữ học ở lần phát kế tiếp!

---

### Bước 4: Quản lý Trạng thái Ngôn ngữ & Lọc Chủ đề (`lib/data/storage.dart` & `lib/app/providers.dart`)

1. **`SettingKeys` (`storage.dart`):**
   * `static const activeLanguage = 'activeLanguage';` (mặc định `'en'`).
   * `static const enabledSyncLanguages = 'enabledSyncLanguages';` (tùy chọn danh sách ngôn ngữ muốn đồng bộ từ Google Drive, mặc định `['en', 'ja']` hoặc tất cả).
2. **`AppSettings` & `SettingsNotifier` (`providers.dart`):**
   * Thêm `final String activeLanguage;` và phương thức `Future<void> setActiveLanguage(String langCode)`.
3. **Tách `allTopicsProvider` và `topicsProvider`:**
   ```dart
   /// Toàn bộ chủ đề đã cài của mọi ngôn ngữ (dùng cho màn hình Quản lý Gói chủ đề).
   final allTopicsProvider = FutureProvider<List<Topic>>(
     (ref) => ContentRegistry(ref.watch(contentSourcesProvider)).load(),
   );

   /// Chủ đề của ngôn ngữ đang chọn — tự động lọc cho Bản đồ, Ôn tập Leitner, Học cùng con, Báo cáo!
   final topicsProvider = FutureProvider<List<Topic>>((ref) async {
     final all = await ref.watch(allTopicsProvider.future);
     final lang = ref.watch(settingsProvider.select((s) => s.activeLanguage));
     return all.where((t) => t.lang == lang).toList();
   });
   ```
   > **Điểm sáng kiến trúc:** Vì `KidHomeScreen`, `reviewSummaryProvider`, `ProgressReportTab`, và `LearnTogetherTab` đều đang lắng nghe `topicsProvider`, chỉ cần lọc tập trung tại `topicsProvider` là **toàn bộ ứng dụng tự động tách biệt 100% theo ngôn ngữ** (bản đồ, ôn tập Leitner, báo cáo tiến độ, gợi ý học cùng con)!

---

### Bước 5: Gỡ Hardcode Tiếng Anh trong các Màn hình Hoạt động (UI & Lời thoại)

Cập nhật các widget để đọc chuỗi & audio từ `LanguageConfig` (`ref.watch(activeLanguageConfigProvider)`):

| File | Nội dung cập nhật |
|---|---|
| `discover_activity.dart` | Hiển thị dòng `w.reading` (Romaji/Pinyin) màu xám nhẹ bên dưới `w.text` khi `w.reading != null && w.reading!.isNotEmpty` |
| `song_karaoke_screen.dart` | Hiển thị dòng `line.reading` nhỏ bên dưới `line.text` khi có (giúp phụ huynh hát Karaoke tiếng Nhật/Trung cùng con) |
| `warmup_activity.dart` | Dùng `prompts.warmupTitle`, `prompts.readyButton`, `prompts.warmupSpeech` + `${prompts.instructionDir}/warmup_start.mp3` |
| `drag_drop_activity.dart` | Dùng `prompts.formatDrag(word.text)` thay cho chuỗi cứng `"Drag ... into the box!"` |
| `balloon_pop_activity.dart` | Dùng `prompts.formatBalloon(word.text)` thay cho `"Pop ...!"` |
| `feed_momo_activity.dart` | Dùng `prompts.formatFeed(word.text)` thay cho `"Give Momo ...!"` |
| `celebrate_activity.dart` | Dùng `prompts.celebrateTitle`, `prompts.celebrateSpeech` + `${prompts.instructionDir}/celebrate_sticker.mp3` |
| `bedtime_sleep_screen.dart` | Dùng `prompts.sleepTitle`, `prompts.sleepSpeech` |
| `screens.dart` (`TopicScreen`, `KidHomeScreen`) | Nút `"Sing Song"` dùng `prompts.singSongButton`, nút `"Review"` dùng `prompts.reviewButton`; hiển thị huy hiệu cờ ngôn ngữ nhỏ bên cạnh tên bé trên Bản đồ |

---

### Bước 6: Giao diện Chọn Ngôn Ngữ & Quản lý Gói Đa Ngôn Ngữ (Khu Phụ Huynh)

1. **Tab "Cài đặt & Hồ sơ" (`screens.dart`):**
   * Bổ sung mục **"Ngôn ngữ học của bé"** (dạng `ChoiceChip` / thẻ chọn lớn có cờ + tên tiếng Việt + tên bản ngữ: `🇬🇧 Tiếng Anh (English)`, `🇯🇵 Tiếng Nhật (にほんご)`...).
   * Nếu phụ huynh chọn ngôn ngữ mà máy chưa có chủ đề nào (VD: mới chọn Tiếng Nhật lần đầu chưa tải gói `.bvpack` tiếng Nhật), hiện thẻ gợi ý thân thiện kèm nút nhảy thẳng sang tab **"Gói chủ đề"** để tải từ Google Drive!
2. **Tab "Gói chủ đề" (`topic_packs_tab.dart`):**
   * Thêm thanh lọc chip theo ngôn ngữ: `Tất cả` | `🇬🇧 Tiếng Anh` | `🇯🇵 Tiếng Nhật` | *(tự sinh thêm nếu có ngôn ngữ mới trong các gói đã cài)*.
   * Mỗi thẻ chủ đề hiển thị thêm huy hiệu cờ ngôn ngữ (`🇬🇧` / `🇯🇵`).
   * Bổ sung tùy chọn trong khối Google Drive: **"Ngôn ngữ đồng bộ"** (cho phép phụ huynh chọn tải *Tất cả ngôn ngữ*, hoặc chỉ tải *Tiếng Anh* / *Tiếng Nhật* để tiết kiệm dung lượng bộ nhớ).
3. **Nâng cấp `DriveSyncService` (`lib/data/drive_sync_service.dart`) & `tools/pack_topic.dart`:**
   * `tools/pack_topic.dart` tự động đọc `topic['lang'] ?? 'en'` và ghi trường `"lang"` vào từng phần tử trong `index.json`:
     ```json
     {
       "id": "ja_t01_hello",
       "lang": "ja",
       "version": 1,
       "file": "ja_t01_hello.bvpack",
       "title_en": "こんにちは！",
       "title_vi": "Chào hỏi & Gia đình (Tiếng Nhật)",
       "word_count": 8
     }
     ```
   * `DriveSyncService.syncNow()` hỗ trợ tham số lọc `Set<String>? allowedLangs` (nếu gói trong `index.json` có `lang` không nằm trong `allowedLangs` thì bỏ qua, giúp phụ huynh không học tiếng Nhật không bị tải thừa gói tiếng Nhật!).

---

## 4. Lộ Trình Triển Khai 3 Giai Đoạn

### 🚀 Giai đoạn 1: Nâng cấp Lõi Đa Ngôn Ngữ cho App (Codebase & Tests)
* **Thời gian / Phạm vi:** Toàn bộ 6 bước kỹ thuật ở Mục 3.
* **Sản phẩm bàn giao:**
  * `lib/data/languages.dart` (cấu hình sẵn `en`, `ja`, kiến trúc mở cho `zh`, `ko`, `fr`).
  * Nâng cấp `models.dart`, `media.dart`, `storage.dart`, `providers.dart`, `drive_sync_service.dart`, `pack_topic.dart`, các màn hình Activity và Khu Phụ Huynh.
  * Bộ unit/widget test mới (`test/multilang_test.dart`): kiểm tra lọc `topicsProvider` theo `activeLanguage`, tách biệt hoàn toàn `reviewSummaryProvider` (Leitner) giữa `en` và `ja`, tương thích ngược 100% JSON cũ không có `lang`, và lọc đồng bộ Drive theo `lang`.

### 🚀 Giai đoạn 2: Sản xuất Bộ 5 Chủ Đề Tiếng Nhật Nền Tảng (`ja_t01` → `ja_t05`)
* **Danh sách 5 gói `.bvpack` tiếng Nhật đầu tiên (Level 1):**
  1. `ja_t01_hello.bvpack` – **こんにちは！** (*Chào hỏi & Gia đình*: `こんにちは`, `さようなら`, `おとこのこ`, `おんなのこ`, `ママ`, `パパ`, `あかちゃん`, `ともだち`)
  2. `ja_t02_colors.bvpack` – **いろ** (*Màu sắc*: `あか`, `あお`, `きいろ`, `みどり`, `オレンジ`, `ピンク`, `むらさき`, `くろ`, `しろ`, `ちゃいろ`)
  3. `ja_t03_numbers.bvpack` – **かず 1–10** (*Số đếm 1–10*: `いち`, `に`, `さん`, `よん`, `ご`, `ろく`, `なな`, `はち`, `きゅう`, `じゅう`)
  4. `ja_t04_animals.bvpack` – **どうぶつ** (*Động vật*: `いぬ`, `ねこ`, `とり`, `さかな`, `あひる`, `にわとり`, `うし`, `ぶた`, `うま`, `うさぎ`, `ねずみ`, `ひつじ`)
  5. `ja_t05_body.bvpack` – **からだ** (*Cơ thể bé*: `あたま`, `め`, `みみ`, `はな`, `くち`, `かみ`, `て`, `ゆび`, `うで`, `あし`, `おなか`)
* **Quy trình sản xuất nhanh:**
  * Tái sử dụng **100% ảnh PNG** của `t01..t05`.
  * Sinh tự động toàn bộ file giọng đọc `.mp3` bằng Edge-TTS giọng Nhật dễ thương (`ja-JP-MayuNeural` / `ja-JP-NanamiNeural`) cho 52 từ + 52 câu ví dụ + 15 câu giao tiếp phụ huynh + 20 câu hướng dẫn Momo.
  * Tạo 5 bài hát thiếu nhi tiếng Nhật trên Suno AI (lời Hiragana gốc) và căn chỉnh Karaoke chuẩn `0.1s` bằng `integrate_song.js` v2.2.
  * Đóng gói 5 file `ja_t01..ja_t05.bvpack` + cập nhật `index.json` đưa lên Google Drive để test thực tế trên máy thật!

### 🚀 Giai đoạn 3: Mở rộng 20 Chủ Đề Tiếng Nhật & Thêm Ngôn Ngữ Thứ 3 (`zh` / `ko`)
* Sản xuất tiếp 20 chủ đề tiếng Nhật (`ja_t06` → `ja_t25`, có thể bổ sung các từ đậm chất văn hóa Nhật ở chủ đề Đồ ăn, Giao thông, Lễ hội).
* Khi muốn thêm **Tiếng Trung (`zh`)** hoặc **Tiếng Hàn (`ko`)**: chỉ cần thêm 1 mục `LanguageConfig` vào `lib/data/languages.dart` (~25 dòng khai báo) và phát hành các file `zh_t01...bvpack` lên Google Drive.
