# KẾ HOẠCH XÂY DỰNG ỨNG DỤNG "BÉ VUI TIẾNG ANH – VIDEO & GAME" (`kids_video_english_app`)

> **Thư mục dự án mới:** `d:\workspace\ai_project\kids_video_english_app\`  
> **Kế thừa từ:** `d:\workspace\ai_project\kids_english_app\` (chỉ đọc/copy tài nguyên và tham khảo mô-đun chọn lọc; **không chỉnh sửa** dự án cũ).  
> **Đối tượng:** Trẻ mầm non **4–6 tuổi** (ưu tiên 4 tuổi).  
> **Nền tảng:** Flutter (Android / iOS), hoạt động **100% Offline**.  
> **Kiến trúc triển khai tách biệt 2 phần:** **(I) Dựng khung App nhẹ** và **(II) Nạp chủ đề (Video + Game) từ file `.kvpack` / `.zip`**.

---

## 1. Mục tiêu & Tư duy thiết kế 2 lớp

### 1.1. Hai trải nghiệm cốt lõi cho bé
1. **Xem Video Học Từ Vựng (`Watch & Learn`):**
   - Bé xem video MP4 của chủ đề ở chế độ toàn màn hình, điều khiển tối giản (Phát/Tạm dừng lớn, Tua lại 10s, Xem lại từ đầu).
   - Xem đạt **≥ 80% thời lượng** → tự ghi nhận *"Đã xem xong"* và hiện nút nổi bật **"Chơi Game kiểm tra ngay!"**.
2. **Chơi Game Kiểm Tra (`Play & Check`):**
   - Kiểm tra nhận diện nghe – hình cho các từ vựng vừa xem qua **4 mini-game trực quan** kế thừa từ `kids_english_app`:
     1. **Nghe & Chạm (`Tap & Find`)**
     2. **Đập Bóng Bay (`Balloon Pop`)**
     3. **Cho Momo Ăn (`Feed Momo`)**
     4. **Lật Thẻ Nhớ (`Memory Match`)**
   - Kết thúc phiên chơi: chấm **1–3 sao**, bắn pháo giấy (`confetti`), tặng **Sticker chủ đề** và lưu tiến độ.

### 1.2. Tách biệt 2 phần: Khung App vs. Nạp Chủ Đề từ File
Vì mỗi video chủ đề MP4 nặng ~6–13 MB (nếu nhồi 10–25 chủ đề vào APK sẽ làm app phình lên hàng trăm MB), dự án được tách rõ thành 2 phần:
- **PHẦN I – Dựng khung App (Core App Shell):**
  - Chứa UI, logic Video Player, 4 Game kiểm tra, Mascot Momo, giọng hướng dẫn/khen ngợi & SFX dùng chung, và **chỉ đóng gói sẵn 1 chủ đề mẫu nhẹ (`t01_hello`)** (hoặc chạy được ngay cả khi danh sách chủ đề trống + nút hướng dẫn phụ huynh nạp gói).
  - Tích hợp sẵn **Trình nạp gói chủ đề từ file** (`PackInstaller` + `file_picker`) trong Khu Phụ huynh.
- **PHẦN II – Nạp chủ đề từ file (`.kvpack` / `.zip`) & Tool đóng gói:**
  - Mọi chủ đề mới (Chủ đề 2, 3, 4, 5… 25) được đóng gói thành 1 file `.kvpack` (định dạng ZIP chuẩn) gồm: `topic.json` + `video.mp4` + ảnh từ vựng/sticker + audio từ vựng.
  - Phụ huynh chỉ cần chọn file `.kvpack` từ bộ nhớ máy trong Khu Phụ huynh → app giải nén an toàn, kiểm tra hợp lệ và hiển thị ngay chủ đề mới (đủ cả Video lẫn Game) mà **không cần build lại APK**.

---

## 2. Luồng màn hình (User Flow)

```mermaid
flowchart LR
    A["HomeScreen\n(Chủ đề sẵn có + Chủ đề đã nạp)"] --> B["TopicHubScreen\n(2 nút lớn: Xem Video / Chơi Game)"]
    B --> C["TopicVideoScreen\n(Phát Video MP4 toàn màn hình)"]
    C -->|"Xem xong -> Chơi ngay"| D["GameSessionScreen\n(4 Game kiểm tra)"]
    B --> D
    D --> E["ResultCelebrateScreen\n(Chấm 1-3 sao + Tặng Sticker)"]
    E -->|"Chơi lại"| D
    E -->|"Về chủ đề"| B
    A -->|"Góc Phụ huynh (khóa 3s)"| P["ParentZoneScreen\n(Tiến độ + Nạp/Gỡ file .kvpack)"]
```

---

## 3. Cấu trúc thư mục dự án mới

```text
kids_video_english_app/
├── docs/
│   └── PLAN.md                              # Tài liệu kế hoạch này (handoff độc lập)
├── tools/
│   ├── video/
│   │   └── render_topic_video.py            # Script Python render video MP4 từ dữ liệu chủ đề
│   └── pack/
│       └── build_topic_pack.py              # Script Python đóng gói <topic_id>.kvpack (ZIP)
└── app/                                     # Dự án Flutter độc lập (Khung App)
    ├── pubspec.yaml
    ├── assets/
    │   ├── content/
    │   │   └── topics/
    │   │       └── t01_hello.json           # 1 chủ đề mẫu tích hợp sẵn (built-in)
    │   ├── images/
    │   │   ├── common/                      # Momo (momo_wave, momo_cheer, momo_idle...)
    │   │   ├── map/                         # island_t01_hello.png (mẫu)
    │   │   ├── stickers/                    # stk_t01_1..4.png (mẫu)
    │   │   └── topics/t01_hello/            # 8 hình từ vựng mẫu
    │   ├── audio/
    │   │   ├── instructions/                # warmup_start, where_is, tap_find_intro, praise_1..4, celebrate_sticker
    │   │   ├── sfx/                         # tap_pop, correct_ding, wrong_boing, celebrate_fanfare...
    │   │   └── words/                       # t01_*.mp3 (mẫu)
    │   └── videos/
    │       └── t01_hello_video.mp4          # Video mẫu built-in (tùy chọn nén 720p ~5-7MB)
    ├── lib/
    │   ├── main.dart
    │   ├── app/
    │   │   ├── app.dart                     # MaterialApp + GoRouter
    │   │   ├── providers.dart               # Riverpod DI providers + bumpDataVersion
    │   │   └── theme.dart                   # Theme pastel trẻ em (hỗ trợ Light/Dark)
    │   ├── domain/                          # Logic thuần (KHÔNG import package:flutter)
    │   │   ├── models/
    │   │   │   ├── video_topic.dart         # VideoTopic, TopicWord, MediaSource (asset vs file)
    │   │   │   ├── quiz_models.dart         # GameType, QuizRound, QuizResult
    │   │   │   └── topic_progress.dart      # VideoWatched, BestStars, UnlockedStickers
    │   │   └── logic/
    │   │       ├── topic_validator.dart     # Validate topic.json an toàn khi nạp gói
    │   │       ├── quiz_generator.dart      # Sinh câu hỏi ngẫu nhiên, không trùng, tính 1-3 sao
    │   │       └── video_progress_policy.dart # Quy tắc đánh dấu đã xem (>= 80%)
    │   ├── data/
    │   │   ├── topic_repository.dart        # Hợp nhất chủ đề built-in + chủ đề nạp trong packs/
    │   │   ├── pack_installer.dart          # Cài/ghi đè/gỡ gói .kvpack/.zip (chống zip-slip, atomic)
    │   │   ├── progress_storage.dart        # Lưu tiến độ bằng Hive CE (interface + impl)
    │   │   └── media_resolver.dart          # Giải quyết đường dẫn ảnh/audio/video (asset hoặc file)
    │   ├── services/
    │   │   ├── audio_service.dart           # Phát audio từ asset/file + fallback flutter_tts
    │   │   └── video_player_gateway.dart    # Abstraction bọc video_player để mock khi test
    │   └── features/
    │       ├── home/
    │       │   └── home_screen.dart         # Danh sách chủ đề (kèm trạng thái trống nếu chưa có)
    │       ├── topic_hub/
    │       │   └── topic_hub_screen.dart    # 2 thẻ lớn: "Xem Video" & "Chơi Game"
    │       ├── video_player/
    │       │   └── topic_video_screen.dart  # Trình phát video toàn màn hình cho bé
    │       ├── game_quiz/
    │       │   ├── game_session_screen.dart # Điều phối phiên kiểm tra (6 câu)
    │       │   ├── games/
    │       │   │   ├── tap_find_game.dart
    │       │   │   ├── balloon_pop_game.dart
    │       │   │   ├── feed_momo_game.dart
    │       │   │   └── memory_match_game.dart
    │       │   └── result_celebrate_screen.dart
    │       └── parent/
    │           ├── parent_zone_screen.dart  # Khóa giữ 3s, tab Tiến độ + tab Nạp chủ đề
    │           └── topic_packs_tab.dart     # Nút "Nạp file .kvpack/.zip", danh sách gói, nút Xóa
    └── test/
        ├── domain/
        │   ├── topic_validator_test.dart
        │   ├── quiz_generator_test.dart
        │   └── video_progress_policy_test.dart
        ├── data/
        │   ├── pack_installer_test.dart     # Test zip hợp lệ, thiếu topic.json, zip-slip, ghi đè, gỡ
        │   ├── topic_repository_test.dart
        │   └── progress_storage_test.dart
        └── features/
            ├── home_screen_test.dart
            ├── topic_hub_screen_test.dart
            ├── topic_video_screen_test.dart
            └── game_session_screen_test.dart
```

---

## 4. Công nghệ & Package (`pubspec.yaml`)

| Package | Mục đích |
|---|---|
| `flutter_riverpod` | Quản lý state, DI & cơ chế refresh sau khi nạp/xóa gói |
| `go_router` | Điều hướng màn hình |
| `hive_ce` + `path_provider` | Lưu tiến độ cục bộ & xác định thư mục `<appDocDir>/packs/` |
| `video_player` | Phát video MP4 từ cả `asset` lẫn `File` cục bộ |
| `just_audio` + `flutter_tts` | Phát audio từ vựng/SFX (từ asset hoặc file) + fallback TTS |
| `archive` + `file_picker` | Chọn và giải nén gói chủ đề `.kvpack` / `.zip` |
| `flutter_animate` + `confetti` | Hiệu ứng trực quan thân thiện trẻ 4 tuổi |

---

## 5. Đặc tả chi tiết 2 phần: Khung App & Gói Chủ Đề (`.kvpack`)

### 5.1. Phần I – Khung App (Core Shell)
- **Home (`HomeScreen`):**
  - Hợp nhất danh sách chủ đề built-in và các chủ đề đã cài trong `<appDocDir>/packs/`. Nếu trùng `topic_id`, bản nạp từ file ưu tiên ghi đè bản built-in.
  - Mỗi thẻ chủ đề hiển thị: ảnh đảo/icon, tên tiếng Anh + phụ đề tiếng Việt, nhãn **Đã xem video** (icon mắt xanh) và **Số sao (0–3 sao)**.
- **Topic Hub (`TopicHubScreen`):**
  - 2 nút lớn (`≥ 120dp`) chiếm trung tâm: **"Xem Video"** và **"Chơi Game"**.
  - Hàng icon nhỏ phía dưới để chọn nhanh 1 trong 4 game riêng lẻ (*Nghe & Chạm*, *Đập Bóng Bay*, *Cho Momo Ăn*, *Lật Thẻ Nhớ*).
- **Trình phát Video (`TopicVideoScreen`):**
  - Hỗ trợ phát cả `VideoPlayerController.asset(...)` (chủ đề built-in) và `VideoPlayerController.file(...)` (chủ đề nạp từ `.kvpack`).
  - Nút lớn cho bé (`≥ 64dp`): Quay lại, Tua lùi 10s, Phát/Tạm dừng, Xem lại từ đầu.
  - Tự đánh dấu `videoWatched = true` khi xem `≥ 80%`; khi phát hết hiện Momo cổ vũ + nút **"Chơi Game kiểm tra ngay!"**.
  - Nếu gói không có file video hoặc file lỗi: báo thân thiện *"Chủ đề này chưa có video"* + nút **Chơi Game luôn**.
- **Bộ 4 Game Kiểm Tra (`GameSessionScreen`):**
  - Phiên mặc định gồm 6 câu hỏi trộn từ 2–3 kiểu game, lấy toàn bộ từ vựng của chủ đề đang mở.
  - Có nút loa lớn (`🔊`) nghe lại từ, gợi ý sáng nhẹ đáp án sau 2 lần chọn nhầm, không báo đỏ gắt.
  - Chấm sao: đúng lần đầu ≥ 85% → 3 sao; 60–84% → 2 sao; hoàn thành → tối thiểu 1 sao + mở khóa Sticker.

### 5.2. Phần II – Chuẩn Gói Chủ Đề (`.kvpack` / `.zip`) & Cơ chế Nạp
- **Cấu trúc file `<topic_id>.kvpack` (định dạng ZIP chuẩn):**
  ```text
  t02_colors.kvpack
  ├── topic.json              # Bắt buộc: metadata chủ đề + danh sách words + đường dẫn video
  ├── video.mp4               # Khuyến nghị: video MP4 của chủ đề (khai báo ở field "video")
  ├── icon.png                # Icon đại diện chủ đề (512x512)
  ├── images/
  │   ├── words/              # Ảnh từng từ vựng (red.png, blue.png...)
  │   └── stickers/           # Ảnh sticker thưởng (stk_1.png...)
  └── audio/
      ├── words/              # Audio đọc từng từ (.mp3) - tùy chọn, thiếu sẽ fallback TTS
      └── sentences/          # Audio câu ví dụ (.mp3) - tùy chọn
  ```
- **Schema tối thiểu của `topic.json`:**
  ```json
  {
    "schema_version": 1,
    "id": "t02_colors",
    "order": 2,
    "title_en": "Colors",
    "title_vi": "Màu sắc quanh bé",
    "icon": "icon.png",
    "video": "video.mp4",
    "sticker": "images/stickers/stk_t02_1.png",
    "words": [
      {
        "id": "t02_red",
        "text": "Red",
        "vi": "Màu đỏ",
        "image": "images/words/red.png",
        "audio": "audio/words/t02_red.mp3"
      }
    ]
  }
  ```
- **An toàn & Tin cậy khi nạp (`PackInstaller` – kế thừa từ `kids_english_app/app/lib/data/pack_installer.dart`):**
  - Kiểm tra `topic.id` chỉ gồm `^[a-z0-9_]+$`.
  - Chặn **zip-slip** (từ chối đường dẫn chứa `..`, đường dẫn tuyệt đối, ký tự null).
  - Giới hạn dung lượng giải nén tối đa (`300 MB/gói`).
  - Giải nén vào thư mục tạm `.tmp_<id>` rồi đổi tên **atomic** sang `<appDocDir>/packs/<id>` (giữ bản backup `.old_<id>` và rollback nếu lỗi).
  - Cho phép **ghi đè cập nhật** chủ đề cũ và **xóa gói** (có hộp thoại xác nhận, kiểm tra đường dẫn nằm trong `packsRoot` bằng `p.isWithin`).
  - Sau khi cài/xóa thành công → gọi `bumpDataVersion` để `HomeScreen` cập nhật ngay lập tức.

---

## 6. Nguồn dữ liệu kế thừa & Quy trình chạy Tool (Handoff độc lập cho phiên khác)

> **Mục tiêu:** Agent ở phiên trò chuyện mới chỉ cần đọc file `PLAN.md` này là có đủ đường dẫn nguồn, cách copy tài nguyên và lệnh chạy tool tạo video + đóng gói `.kvpack` mà **không cần ngữ cảnh từ phiên trước**.

### 6.1. Bảng ánh xạ tài nguyên kế thừa từ `kids_english_app` (chỉ đọc/copy, KHÔNG sửa dự án cũ)

| Thành phần | Đường dẫn nguồn (`d:\workspace\ai_project\kids_english_app\...`) | Đường dẫn đích (`d:\workspace\ai_project\kids_video_english_app\...`) | Ghi chú |
|---|---|---|---|
| **Nội dung JSON 5 chủ đề** | `app/assets/content/topics/t01_hello.json` .. `t05_body.json` | `t01_hello.json` → `app/assets/content/topics/` (built-in); `t02..t05` dùng làm nguồn cho tool đóng gói `.kvpack` | Nguồn dữ liệu chung cho App & Tool |
| **Hình ảnh dùng chung** | `app/assets/images/common/` (Momo), `map/island_t01_hello.png`, `stickers/stk_t01_*.png`, `topics/t01_hello/` | `app/assets/images/...` | Đóng gói sẵn cho khung app + 1 chủ đề mẫu |
| **Âm thanh dùng chung** | `app/assets/audio/instructions/`, `sfx/`, và `words/t01_*.mp3` | `app/assets/audio/...` | Giọng Momo, SFX, âm thanh mẫu Chủ đề 1 |
| **Ảnh nền 16:9 tạo video** | `docs/video_inputs/t01_hello/_bg/` (`bg_ocean_map.png`, `bg_kid_default.png`, `bg_rainbow_hills.png`) | `docs/video_inputs/_shared_bg/` | Nền 16:9 dùng chung để render video mọi chủ đề |
| **Video mẫu Chủ đề 1** | `docs/video_outputs/t01_hello_video.mp4` | `app/assets/videos/t01_hello_video.mp4` | Video MP4 đã render sẵn cho chủ đề mẫu |
| **Script render video** | `tools/video/render_topic_video.py` | `tools/video/render_topic_video.py` | Xuất video MP4 từ dữ liệu chủ đề |
| **Code tham khảo để port** | `app/lib/data/pack_installer.dart`, `app/lib/features/activities/` (`tap_find_activity.dart`, `balloon_pop_activity.dart`, `feed_momo_activity.dart`, `memory_match_activity.dart`, `celebrate_activity.dart`), `app/lib/app/theme.dart`, `app/lib/core/media.dart` | Tham khảo để viết lại sạch vào `app/lib/` | Tách bỏ phụ thuộc lesson cũ & Google Drive |

### 6.2. Cách chạy Tool tạo Video MP4 & Đóng gói `.kvpack`

- **Môi trường Python (chỉ cài 1 lần):**
  ```powershell
  python -m pip install pillow imageio-ffmpeg
  ```
- **Bước 1 – Render video MP4 cho chủ đề bất kỳ (`t01_hello` .. `t05_body`):**
  - Dữ liệu script tự đọc: `app/assets/content/topics/<topic_id>.json`, `app/assets/images/`, `app/assets/audio/`, nền 16:9 trong `--veo-dir` (`_bg/`), và tùy chọn 3 clip Veo (`clip_01..03*.mp4`) nếu có.
  ```powershell
  # Ví dụ xuất video 720p gọn nhẹ (~5-7MB) cho Chủ đề 2 (Colors)
  python -u kids_video_english_app/tools/video/render_topic_video.py `
    --topic t02_colors `
    --res 1280x720 --fps 24 `
    --veo-dir kids_video_english_app/docs/video_inputs/_shared_bg `
    --out kids_video_english_app/docs/video_outputs/t02_colors_video.mp4
  ```
- **Bước 2 – Đóng gói thành 1 file `<topic_id>.kvpack` (tạo ở Milestone M6):**
  ```powershell
  # Gom topic.json + video.mp4 + icon.png + images/ + audio/ thành 1 file .kvpack duy nhất
  python -u kids_video_english_app/tools/pack/build_topic_pack.py `
    --source-assets d:\workspace\ai_project\kids_english_app\app\assets `
    --topic t02_colors `
    --video kids_video_english_app/docs/video_outputs/t02_colors_video.mp4 `
    --out kids_video_english_app/docs/packs/t02_colors.kvpack
  ```
- **Bước 3 – Nạp vào App:** Copy `t02_colors.kvpack` vào điện thoại → mở **Khu Phụ huynh** → bấm **"Nạp chủ đề từ file"** → chơi & xem ngay!

---

## 7. Lộ trình triển khai chia 2 Giai đoạn (M0 → M6)

### GIAI ĐOẠN A – DỰNG KHUNG APP (Core App Shell)
| Milestone | Phạm vi công việc | Tiêu chí hoàn thành (DoD) |
|---|---|---|
| **M0 – Khởi tạo khung App** | Tạo Flutter project tại `kids_video_english_app/app/`, cấu hình `pubspec.yaml`, copy tài nguyên dùng chung + 1 chủ đề mẫu `t01_hello` + `tools/video/render_topic_video.py`. | `flutter pub get` & `flutter analyze` sạch (0 lỗi). |
| **M1 – Domain, Data & Storage** | Xây dựng models (`VideoTopic`, `MediaSource`, `QuizRound`, `TopicProgress`), `TopicValidator`, `QuizGenerator`, `VideoProgressPolicy`, `TopicRepository`, `MediaResolver`, `ProgressStorage` (Hive CE). | Unit test đạt 100% (ca thành công, ca biên, JSON lỗi). |
| **M2 – Home & Topic Hub** | Xây dựng `HomeScreen` (hiển thị chủ đề built-in + đã nạp, trạng thái trống thân thiện) và `TopicHubScreen` (2 thẻ lớn: Xem Video / Chơi Game + 4 nút chọn game). | Widget test pass; không overflow trên `360×640 dp`. |
| **M3 – Phần Xem Video** | Xây dựng `VideoPlayerGateway` + `TopicVideoScreen` (hỗ trợ cả `asset` và `file`, nút lớn cho bé, tua lùi 10s, đánh dấu đã xem ≥ 80%, nút *"Chơi Game ngay!"* khi kết thúc, fallback khi thiếu video). | Widget test với fake gateway pass; phát mượt `t01_hello_video.mp4`. |
| **M4 – Phần 4 Game Kiểm Tra** | Port & tinh gọn 4 game (`Tap & Find`, `Balloon Pop`, `Feed Momo`, `Memory Match`), `GameSessionScreen`, `AudioService` (hỗ trợ asset & file + fallback TTS), `ResultCelebrateScreen` (1–3 sao, confetti, sticker). | Widget test cho phiên game & màn kết quả pass; lưu đúng tiến độ Hive. |

### GIAI ĐOẠN B – NẠP CHỦ ĐỀ TỪ FILE & TOOL ĐÓNG GÓI
| Milestone | Phạm vi công việc | Tiêu chí hoàn thành (DoD) |
|---|---|---|
| **M5 – Trình nạp gói `.kvpack` trong App** | Port & nâng cấp `PackInstaller` (chống zip-slip, validate `topic.json` + kiểm tra `video.mp4`, cài atomic, ghi đè, gỡ gói), xây dựng `ParentZoneScreen` (khóa nhấn giữ 3s) + `TopicPacksTab` (`file_picker`, danh sách gói đã nạp, nút Xóa có xác nhận). | Unit test `PackInstaller` đầy đủ (hợp lệ, lỗi JSON, zip-slip, quá dung lượng, ghi đè, gỡ); Widget test luồng nạp/gỡ pass. |
| **M6 – Tool đóng gói `.kvpack` & Nghiệm thu tổng thể** | Viết `tools/pack/build_topic_pack.py`, xuất thử gói `t02_colors.kvpack` (gồm video 720p + ảnh + audio + `topic.json`), chạy nghiệm thu toàn dự án. | `flutter analyze` (0 error/warning), `flutter test` (100% pass), `flutter build apk --debug` thành công, test nạp thử `t02_colors.kvpack` trơn tru. |

---

## 8. Quy chuẩn kỹ thuật & Điều phối Agent

- Tuân thủ nghiêm ngặt `.agents/rules/flutter-rules.md` và `.agents/rules/flutter-checklist.md`:
  - UI không gọi trực tiếp Hive / `File` / platform plugin; mọi truy cập đi qua repository/service qua Riverpod.
  - Kiểm tra `mounted` sau mọi `await`; `dispose()` đầy đủ `VideoPlayerController`, `AnimationController`, `Timer`, `AudioPlayer`.
  - Không dùng `print()`, không dùng API deprecated (`withValues` thay `withOpacity`).
  - Hỗ trợ đầy đủ trạng thái **Loading / Empty / Error có nút thử lại** và **Light/Dark Mode**.
- Khi giao cho phiên trò chuyện khác:
  - Dùng `flutter-coder` để code từng milestone theo thứ tự `M0 → M6`.
  - Dùng `flutter-tester` để viết/chạy test nghiệm thu sau mỗi milestone.

---

## 9. KẾT QUẢ QA & QUYẾT ĐỊNH CHỐT (bổ sung 2026-12-06) — **ƯU TIÊN CAO HƠN các mục 1–8 nếu mâu thuẫn**

Đối chiếu plan với nguồn thực tế trong `kids_english_app` phát hiện các điểm sau. Agent thực thi phải làm theo mục này.

### 9.1. Tài nguyên & tool
| # | Vấn đề phát hiện | Quyết định |
|---|---|---|
| Q1 | SFX `correct_ding`, `wrong_boing`, `celebrate_fanfare` **không tồn tại**; `audio/sfx/` chỉ có `tap_pop.mp3`. | Chỉ copy `tap_pop.mp3`. Đúng → phát `praise_1..4.mp3` (ngẫu nhiên); sai → `try_again_1/2.mp3`; kết thúc → `celebrate_sticker.mp3`. Không tham chiếu file không có. |
| Q2 | Instructions chỉ cần cho 4 game: copy `warmup_start, where_is, tap_find_intro, memory_intro, praise_1..4, try_again_1..2, celebrate_sticker` (không copy cmd_*, simon, repeat…). | Như bên trái. |
| Q3 | `render_topic_video.py` dùng `Path(__file__).parents[2]/app/assets` → khi copy sang dự án mới sẽ đọc `kids_video_english_app/app/assets` (chỉ có t01, thiếu `audio/sentences`, `audio/songs`) ⇒ **render t02..t05 sẽ lỗi**. | Thêm tham số `--assets-dir` (mặc định `d:/workspace/ai_project/kids_english_app/app/assets` tính tương đối theo repo: `<repo>/kids_english_app/app/assets`). Tool đọc dữ liệu nguồn từ dự án cũ (chỉ đọc). |
| Q4 | Script tìm nền ở `<veo-dir>/_bg/`, plan lại copy nền vào `docs/video_inputs/_shared_bg/` và truyền `--veo-dir _shared_bg` ⇒ **không thấy nền**, rơi về màu trơn. | Copy nền vào `kids_video_english_app/docs/video_inputs/_shared/_bg/*.png`, truyền `--veo-dir kids_video_english_app/docs/video_inputs/_shared`. |
| Q5 | Video mẫu t01 thực tế là **1080p, 3m11s, 24 MB** (plan ghi 5–7 MB). Nhúng vào APK là quá nặng. | M0: transcode bằng ffmpeg của `imageio-ffmpeg` → `app/assets/videos/t01_hello_video.mp4` 1280x720, H.264 CRF ~28, AAC 96k, `+faststart`, mục tiêu **≤ 12 MB**. |
| Q6 | JSON nguồn dùng `map_icon`, đường dẫn `images/topics/<id>/x.png`, có `song/lessons/commands/sentences`; **không có field sticker**. Sticker theo quy ước `stk_<tXX>_1..4.png`. Schema gói (5.2) lại dùng `icon`, `images/words/...`, `sticker` đơn. | Chốt **schema v1 duy nhất** (9.2) cho cả built-in lẫn gói. Built-in `t01_hello.json` trong app mới được **chuyển đổi** sang schema v1 (bỏ song/lessons/commands). Tool đóng gói phải **ánh xạ lại đường dẫn** khi copy. |

### 9.2. Schema `topic.json` v1 (chốt)
```json
{
  "schema_version": 1,
  "id": "t02_colors",              // ^[a-z0-9_]{1,40}$
  "order": 2,
  "title_en": "Colors",
  "title_vi": "Màu sắc quanh bé",
  "icon": "icon.png",              // bắt buộc
  "video": "video.mp4",            // tùy chọn (null/thiếu → màn fallback "chưa có video")
  "stickers": ["images/stickers/stk_1.png", "..."],   // 1..4 file, bắt buộc ≥1
  "words": [ { "id": "t02_red", "text": "Red", "vi": "Màu đỏ",
               "image": "images/words/red.png",        // bắt buộc
               "audio": "audio/words/t02_red.mp3" } ] // tùy chọn → fallback TTS
}
```
- Mọi đường dẫn là **tương đối, dùng `/`**, không `..`, không tuyệt đối. Built-in: gốc = `assets/` (ví dụ `images/topics/t01_hello/hello.png` → `assets/images/topics/t01_hello/hello.png`). Gói: gốc = `<packsRoot>/<id>/`.
- Validator: `schema_version == 1`; 4 ≤ số từ ≤ 30; `word.id` không trùng; `text` không rỗng; với gói, mọi file bắt buộc (`icon`, `image`, `stickers`) phải **tồn tại trong archive**; `video`/`audio` khai báo mà thiếu file → báo lỗi (khai báo sai), không khai báo → hợp lệ.
- Field lạ bị bỏ qua (tương thích tiến).

### 9.3. Game & chấm điểm
| # | Vấn đề | Quyết định |
|---|---|---|
| Q7 | "6 câu" nhưng Memory Match không phải câu hỏi 1 từ. | Phiên = **6 vòng**; mỗi vòng là 1 instance game. Tap&Find / Balloon / Feed Momo: 1 từ đích, 3 lựa chọn (đích + 2 nhiễu, không trùng). Memory Match: 1 vòng = 3 cặp (6 thẻ); "đúng lần đầu" nếu số lần lật sai ≤ 2. |
| Q8 | Ngưỡng 85% với 6 vòng ⇒ 5/6 (83%) chỉ 2 sao — quá khắt khe với trẻ 4 tuổi. | 3 sao: ≥ 5/6 đúng lần đầu (≥ 80%); 2 sao: ≥ 3/6 (≥ 50%); hoàn thành: 1 sao. Tính theo tỉ lệ để dùng được với số vòng khác. |
| Q9 | Phiên "trộn 2–3 kiểu" & nút chọn 1 game lẻ chưa rõ. | Nút "Chơi Game": trộn ngẫu nhiên 3 kiểu (không 2 vòng liên tiếp cùng kiểu nếu có thể). Chọn 1 game lẻ: 6 vòng cùng kiểu đó. `QuizGenerator` nhận `Random` seed để test được; mỗi từ đích không lặp lại trong phiên khi đủ từ. |
| Q10 | Sticker: 4 sticker/chủ đề nhưng plan nói "tặng sticker". | Mỗi phiên hoàn thành mở khóa **sticker kế tiếp chưa có** trong `stickers`; đủ hết thì chỉ khen. Lưu `unlockedStickers` theo topicId. |
| Q11 | Sai 2 lần → gợi ý sáng đáp án; không màu đỏ gắt, không trừ điểm ngoài cờ "đúng lần đầu". | Giữ nguyên. |

### 9.4. Nạp gói & nền tảng
| # | Vấn đề | Quyết định |
|---|---|---|
| Q12 | `PackInstaller.install(Uint8List)` cũ nạp **toàn bộ file vào RAM**; giới hạn 300 MB ⇒ nguy cơ OOM trên máy yếu. `file_picker` với `withData: true` cũng vậy. | Cài **từ đường dẫn file** (`installFromFile(String path)`) dùng `InputFileStream` + `ZipDecoder().decodeStream`, ghi từng entry ra đĩa theo luồng. Giới hạn **200 MB giải nén**, số entry ≤ 2000. `file_picker`: `withData: false`. Giữ thêm `install(Uint8List)` mỏng cho test nếu cần. |
| Q13 | `FileType.custom` với đuôi lạ `kvpack` không ổn định trên Android (lọc MIME). | Dùng `FileType.any`, sau đó tự kiểm tra đuôi `.kvpack/.zip` + magic `PK\x03\x04`; báo lỗi thân thiện nếu sai. |
| Q14 | Video 16:9 vs app dọc 360×640. | App mặc định dọc. `TopicVideoScreen` cho phép xoay ngang + immersive (`SystemChrome`), **khôi phục** orientation/UI mode trong `dispose`. Không có thanh tua (bé không kéo tới 80% được); ≥ 80% tính theo `position/duration` khi `duration > 0`, hoặc khi phát xong. |
| Q15 | Gỡ gói thì tiến độ? | Giữ tiến độ Hive theo topicId (nạp lại vẫn còn). Gói trùng id built-in thì ghi đè hiển thị; gỡ gói → hiện lại bản built-in. |
| Q16 | Định danh app chưa có. | Flutter project name `kids_video_english`, `applicationId = "com.dtd.kidsvideoenglish"`, tên hiển thị "Bé Vui Tiếng Anh Video". Android trước; iOS không build trong phạm vi. |
| Q17 | File nhị phân lớn. | Thêm `kids_video_english_app/.gitignore`: `docs/video_outputs/`, `docs/packs/`, `*.kvpack`. Video built-in t01 (≤12MB) được commit. |
| Q18 | Rule "UI không gọi `File`" vs `Image.file`/`VideoPlayerController.file`. | `MediaResolver` trả `ImageProvider` / `MediaSource` (asset|file); UI chỉ dùng kết quả đó; gateway video tự tạo controller theo `MediaSource`. |
| Q19 | `TopicRepository` / `PackInstaller` / Hive phụ thuộc `path_provider`. | Inject `packsRoot` & box qua provider; test dùng thư mục tạm + Hive init ở temp dir; widget test override provider bằng fake. |

### 9.5. Điều chỉnh lệnh tool (thay cho 6.2)
```powershell
python -u kids_video_english_app/tools/video/render_topic_video.py `
  --topic t02_colors --res 1280x720 --fps 24 `
  --assets-dir kids_english_app/app/assets `
  --veo-dir kids_video_english_app/docs/video_inputs/_shared `
  --out kids_video_english_app/docs/video_outputs/t02_colors_video.mp4

python -u kids_video_english_app/tools/pack/build_topic_pack.py `
  --source-assets kids_english_app/app/assets `
  --topic t02_colors `
  --video kids_video_english_app/docs/video_outputs/t02_colors_video.mp4 `
  --out kids_video_english_app/docs/packs/t02_colors.kvpack
```
`build_topic_pack.py`: đọc JSON nguồn → sinh `topic.json` v1 (ánh xạ `images/topics/<id>/x.png` → `images/words/x.png`, `images/map/island_<id>.png` → `icon.png`, `stk_<tXX>_1..4.png` → `images/stickers/stk_1..4.png`, `audio/words/*.mp3` giữ nguyên), video → `video.mp4`, nén ZIP (ảnh/mp4 dùng `ZIP_STORED`, json dùng `DEFLATED`), tự validate lại gói vừa tạo (dùng cùng quy tắc 9.2) và in kích thước. Script hỗ trợ `--no-video`.

### 9.6. Xác nhận của chủ dự án (Chốt 2026-12-06 – Sẵn sàng triển khai)
- **Đồng ý toàn bộ 19 điểm QA (`Q1–Q19`)** ở mục 9.1 – 9.5; các quyết định ở Mục 9 có hiệu lực cao hơn Mục 1–8.
- **Chủ đề mẫu built-in (`Q5 & Q17`):** **Chốt nhúng sẵn 1 chủ đề mẫu `t01_hello`** trong APK (transcode `t01_hello_video.mp4` xuống `1280×720`, H.264 CRF ~28, AAC 96k, `+faststart`, mục tiêu `≤ 12 MB`) để cài xong dùng được ngay; các chủ đề khác nạp qua `.kvpack`.
  - *(Lưu ý kỹ thuật nhỏ: bản gốc `kids_english_app/docs/video_outputs/t01_hello_video.mp4` hiện dài `03:04`, 1080p, `13.46 MB` → sau khi transcode 720p ở M0 sẽ còn ~5–8 MB.)*
- **Định danh & tên hiển thị (`Q16`):** **Chốt giữ nguyên theo QA** — tên hiển thị `"Bé Vui Tiếng Anh Video"`, Flutter project name `kids_video_english`, Android `applicationId = "com.dtd.kidsvideoenglish"`.
- **Trạng thái:** Đã chốt xong toàn bộ đặc tả & QA — phiên QA có thể bắt đầu triển khai luôn từ **M0 → M6**.
