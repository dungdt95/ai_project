# Kế Hoạch Kiến Trúc & Triển Khai Chi Tiết — AI Voice Minutes & Live Translator

Tài liệu kỹ thuật và lộ trình triển khai cho các yêu cầu đã phân tích tại [REQUIREMENTS.md](./REQUIREMENTS.md).

---

## 1. Chiến lược AI (Cốt lõi kỹ thuật)

Hai tính năng chính có đặc thù độ trễ và độ dài audio khác nhau, nên cần thiết kế 2 pipeline riêng biệt:

### Pipeline 1: Ghi âm Cuộc họp Đa ngôn ngữ → Tóm tắt Tiếng Việt
- **Model đề xuất:** **Google Gemini 2.5 Flash** (Native Audio Multimodal + Gemini File API).
- **Lý do chọn:**
  - Hiểu trực tiếp file audio gốc (không cần qua bước trung gian STT dễ mất ngữ điệu/lỗi khi chuyển ngôn ngữ).
  - Xử lý cực tốt **bộ 3 ngôn ngữ trọng tâm Việt – Nhật – Anh (`vi`, `ja`, `en`)** nói xen kẽ trong cùng 1 file ghi âm dài (kể cả từ mượn Katakana và kính ngữ tiếng Nhật; hỗ trợ audio dài lên tới nhiều giờ qua File API).
  - Hỗ trợ **Structured Output (JSON Schema)** để trả về đồng thời: Transcript có timestamp + Speaker Diarization + Bản dịch tiếng Việt + Tóm tắt tiếng Việt + Action Items.

```mermaid
flowchart LR
    A["File ghi âm M4A (16kHz mono)"] --> B["Upload qua Gemini File API"]
    B --> C["Gemini 2.5 Flash (Structured JSON)"]
    C --> D["Transcript đa ngôn ngữ + Người nói + Timestamp"]
    C --> E["Tóm tắt tiếng Việt + Action Items"]
    D & E --> F["Lưu SQLite (Xem & Tìm kiếm Offline)"]
```

### Pipeline 2: Nghe dịch Hội thoại Trực tiếp (Live Translator)
- **Giai đoạn MVP (Nhanh, ổn định, dễ kiểm soát):**
  - Ghi âm theo từng đoạn hội thoại tự động cắt theo nhịp nghỉ giọng nói (**VAD — Voice Activity Detection**, khoảng 2–5 giây/đoạn hoặc khi người dùng nhả nút nói).
  - Gửi trực tiếp đoạn audio ngắn (hoặc text từ STT) sang **Gemini 2.5 Flash** với prompt siêu gọn kèm **3 câu ngữ cảnh gần nhất** để dịch tự nhiên, đúng chuyên ngành.
  - Hiển thị ngay câu gốc + bản dịch tiếng Việt, tùy chọn đọc to bằng `flutter_tts`.
- **Giai đoạn Nâng cấp (Phase 2 — Ultra Low-Latency):**
  - Chuyển sang **Gemini Multimodal Live API (WebSocket)** truyền trực tiếp luồng PCM 16kHz 2 chiều để đạt độ trễ dịch dưới 1 giây.

```mermaid
flowchart LR
    A["Mic thu âm (VAD / Nhấn giữ)"] --> B["Đoạn audio ngắn / Stream"]
    B --> C["Gemini Flash (+ 3 câu ngữ cảnh gần nhất)"]
    C --> D["Hiển thị song ngữ (Gốc + Tiếng Việt)"]
    C --> E["Tùy chọn đọc TTS"]
    D --> F["Kết thúc phiên → Lưu & Tóm tắt cuộc họp"]
```

---

## 2. Kiến trúc thư mục Flutter (Feature-First)

```text
voice_minutes_app/
├── lib/
│   ├── main.dart
│   ├── app.dart                           # Theme, GoRouter, ProviderScope
│   ├── core/
│   │   ├── config/                        # API Key (--dart-define), app constants
│   │   ├── theme/                         # Dark/Light theme rõ chữ, tối ưu đọc biên bản
│   │   ├── database/                      # SQLite (sqflite) + FTS5 tìm kiếm toàn văn
│   │   └── services/
│   │       ├── audio_recorder_service.dart    # Ghi âm nền + waveform + VAD chunking
│   │       ├── audio_player_service.dart      # Phát lại đồng bộ timestamp
│   │       ├── gemini_meeting_service.dart    # File API upload + Analyze/Summarize + Q&A
│   │       ├── gemini_live_translate_service.dart # Dịch trực tiếp kèm ngữ cảnh
│   │       ├── tts_service.dart               # Đọc bản dịch (flutter_tts)
│   │       └── export_service.dart            # Xuất Markdown / Share Zalo, Email
│   ├── models/
│   │   ├── meeting.dart                   # Meeting, MeetingStatus, Bookmark
│   │   ├── transcript_segment.dart        # speaker, startMs, endMs, lang, originalText, viText
│   │   ├── meeting_summary.dart           # overview, keyPoints, decisions, actionItems, openQuestions
│   │   └── live_turn.dart                 # 1 lượt thoại trong phiên nghe dịch trực tiếp
│   └── features/
│       ├── library/                       # Danh sách cuộc họp, thẻ nhãn, tìm kiếm toàn văn
│       ├── recorder/                      # Màn hình ghi âm nền, sóng âm, bookmark, import file
│       ├── meeting_detail/                # Audio player đồng bộ + Tab Tóm tắt / Transcript / Hỏi AI
│       ├── live_translate/                # 2 chế độ: Hội thoại 2 chiều & Phụ đề nghe trực tiếp
│       └── settings/                      # Cấu hình ngôn ngữ mặc định, từ điển chuyên ngành, API Key
└── pubspec.yaml
```

---

## 3. Thiết kế Dữ liệu & JSON Schema

### SQLite Tables
1. `meetings`: `id`, `title`, `created_at`, `duration_ms`, `audio_path`, `detected_languages`, `tags`, `status` (`recorded` | `uploading` | `processing` | `done` | `failed`), `summary_json`, `is_starred`
2. `transcript_segments`: `id`, `meeting_id`, `seq`, `speaker_label`, `start_ms`, `end_ms`, `language_code`, `original_text`, `vi_text`
3. `action_items`: `id`, `meeting_id`, `assignee`, `task`, `due_date`, `is_completed`
4. `meeting_bookmarks`: `id`, `meeting_id`, `timestamp_ms`, `note`
5. `meeting_chats`: `id`, `meeting_id`, `role`, `content`, `created_at`

### JSON Schema trả về từ Gemini (Cuộc họp đa ngôn ngữ)
```json
{
  "suggestedTitle": "Họp chốt phạm vi dự án Q4 với đối tác Nhật",
  "detectedLanguages": ["vi", "en", "ja"],
  "summaryVi": {
    "overview": "Tóm tắt ngắn 3-5 câu bằng tiếng Việt...",
    "keyPoints": [
      "Chủ đề 1: ...",
      "Chủ đề 2: ..."
    ],
    "decisions": [
      "Chốt ngày bàn giao bản Beta là 15/12."
    ],
    "actionItems": [
      {
        "assignee": "Người nói 1",
        "task": "Gửi tài liệu thiết kế API cho phía Nhật",
        "dueDate": "2026-12-08"
      }
    ],
    "openQuestions": [
      "Chưa chốt ngân sách server môi trường Production."
    ]
  },
  "segments": [
    {
      "speaker": "Người nói 1",
      "startSeconds": 0,
      "endSeconds": 12,
      "language": "ja",
      "originalText": "本日はお時間をいただきありがとうございます。",
      "viText": "Cảm ơn mọi người đã dành thời gian cho buổi họp hôm nay."
    }
  ]
}
```

---

## 4. Packages Flutter & Cấu hình Quyền

### Packages chính (`pubspec.yaml`)
- **State & Routing:** `flutter_riverpod`, `go_router`
- **Database:** `sqflite`, `path_provider`, `shared_preferences`
- **Audio & Chạy nền:**
  - `record` — ghi âm M4A/AAC chất lượng cao, hỗ trợ stream amplitude (vẽ sóng âm) và PCM stream (cho VAD).
  - `just_audio` — phát lại audio và seek chính xác tới từng mili-giây.
  - `flutter_foreground_task` — giữ dịch vụ ghi âm chạy nền trên Android khi tắt màn hình.
  - `wakelock_plus` — giữ màn hình sáng khi dùng chế độ Phụ đề trực tiếp.
- **AI & Mạng:** `dio` (upload resumable qua Gemini File API + gọi GenerateContent có timeout/retry rõ ràng).
- **Tiện ích:** `flutter_tts`, `file_picker`, `share_plus`, `flutter_local_notifications`, `intl`.

### Quyền thiết bị cần khai báo
- **Android (`AndroidManifest.xml`):** `RECORD_AUDIO`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS`, `INTERNET`.
- **iOS (`Info.plist`):** `NSMicrophoneUsageDescription`, `UIBackgroundModes` (`audio`).

---

## 5. Lộ trình Triển khai Chi tiết (7 Bước — 2 đến 3 tuần)

### Bước 1: Khởi tạo Project & Nền tảng (Ngày 1–2)
- [ ] Khởi tạo Flutter project trong `d:\workspace\ai_project\voice_minutes_app`.
- [ ] Cài đặt packages, khai báo quyền Microphone & Background Audio cho Android/iOS.
- [ ] Thiết lập `GoRouter` (4 tab chính: **Thư viện**, **Ghi âm**, **Nghe dịch**, **Cài đặt**), `ThemeData` (hỗ trợ Dark Mode dịu mắt khi họp).
- [ ] Cấu hình đọc `GEMINI_API_KEY` qua `--dart-define` (kèm màn hình nhập/test API key trong Cài đặt khi dùng cá nhân).

### Bước 2: Database Offline & Models (Ngày 3)
- [ ] Viết đầy đủ các model (`Meeting`, `TranscriptSegment`, `MeetingSummary`, `ActionItem`, `LiveTurn`).
- [ ] Tạo SQLite schema + bảng FTS5 để tìm kiếm nhanh từ khóa trong hàng trăm cuộc họp.

### Bước 3: Module Ghi âm Bền bỉ & Import Audio (Ngày 4–5)
- [ ] Xây dựng `AudioRecorderService` dùng `record` (AAC/M4A 16kHz mono) + `flutter_foreground_task` (Android) để ghi âm an toàn khi khóa màn hình.
- [ ] UI màn hình ghi âm: đồng hồ đếm giờ, biểu đồ sóng âm trực tiếp, nút **Tạm dừng/Tiếp tục**, nút **Đánh dấu mốc quan trọng (Bookmark)** kèm ghi chú nhanh.
- [ ] Chức năng **Import file ghi âm** (`.m4a`, `.mp3`, `.wav`) từ thiết bị.

### Bước 4: AI Pipeline — Phân tích Cuộc họp Đa ngôn ngữ & Tóm tắt Tiếng Việt (Ngày 6–8)
- [ ] Xây dựng `GeminiMeetingService`:
  - Upload file audio lên **Gemini File API** (có hiển thị tiến trình `%` upload và trạng thái xử lý).
  - Gọi `gemini-2.5-flash` với **Structured Output (JSON Schema)** kèm danh sách `bookmarks` của người dùng và từ điển thuật ngữ chuyên ngành (nếu có trong Cài đặt) để nhận diện tên riêng chính xác hơn.
  - Xử lý retry nếu mất mạng (file vẫn nằm an toàn ở trạng thái `recorded` để bấm "Phân tích lại" bất kỳ lúc nào).
- [ ] Lưu kết quả vào SQLite (`meetings`, `transcript_segments`, `action_items`).

### Bước 5: Màn hình Chi tiết Cuộc họp & Hỏi đáp AI (Ngày 9–11)
- [ ] Thanh **Audio Player** cố định (play/pause, tua 15s, tốc độ 1.0x / 1.5x / 2.0x).
- [ ] **Tab 1 — Tóm tắt (Tiếng Việt):** Hiển thị Tổng quan, Ý chính, Quyết định chốt, Câu hỏi mở và checklist **Action Items** (bấm tick hoàn thành, bấm tạo lịch nhắc).
- [ ] **Tab 2 — Transcript song ngữ:** Hiển thị theo từng lượt nói + nhãn ngôn ngữ (`VI`, `EN`, `JA`...), **bấm vào câu nào audio nhảy đúng tới giây đó**; cho phép bấm vào `Người nói 1` để đổi tên hàng loạt trong toàn cuộc họp.
- [ ] **Tab 3 — Hỏi AI:** Chat trực tiếp dựa trên toàn bộ nội dung cuộc họp.
- [ ] Nút **Chia sẻ / Xuất biên bản** (Markdown / Text sạch đẹp gửi Zalo, Email).

### Bước 6: Module Nghe dịch Hội thoại Trực tiếp (Ngày 12–15)
- [ ] **Chế độ 1 — Hội thoại 2 chiều:**
  - Chọn nhanh 3 cặp ngôn ngữ trọng tâm: **`Việt ↔ Nhật`**, **`Việt ↔ Anh`**, **`Nhật ↔ Anh`** (hoặc tự động nhận diện trong 3 ngôn ngữ).
  - Tùy chọn văn phong khi dịch sang tiếng Nhật (**Công sở / Keigo** vs **Thân mật**) và bật/tắt **Furigana/Romaji**.
  - Hai nút Mic rõ ràng (hoặc chế độ tự nghe liên tục), hiển thị khung chat song ngữ + nút lật màn hình cho người đối diện + nút bật/tắt đọc bản dịch (TTS tiếng Nhật/Anh/Việt).
- [ ] **Chế độ 2 — Nghe dịch liên tục (Live Subtitle):**
  - Tự động cắt đoạn theo khoảng lặng giọng nói (VAD dựa trên ngưỡng amplitude của `record`) → gửi sang `GeminiLiveTranslateService` kèm 3 câu trước làm ngữ cảnh → hiển thị phụ đề song ngữ (Nhật/Anh + Việt) chạy mượt theo thời gian thực.
  - Nút **"Kết thúc & Tóm tắt tiếng Việt"**: gom toàn bộ phiên dịch (và file audio nếu bật ghi song song) lưu thẳng vào Thư viện cuộc họp.

### Bước 7: Kiểm thử Thực tế & Đóng gói (Ngày 16–18)
- [ ] Test cuộc họp thực tế 30–60 phút có pha trộn **Việt – Nhật – Anh** (kiểm tra độ chính xác thuật ngữ IT/Katakana và sắc thái tiếng Nhật).
- [ ] Test ghi âm khi tắt màn hình, khi có cuộc gọi đến, và khi mất mạng giữa chừng.
- [ ] Test chế độ nghe dịch trực tiếp trong môi trường phòng làm việc / quán cà phê.
- [ ] Build bản release cài lên điện thoại cá nhân dùng hàng ngày.

---

## 6. Rủi ro Kỹ thuật & Giải pháp

| Rủi ro | Cách xử lý |
| :--- | :--- |
| Cuộc họp quá dài (> 90 phút) khiến JSON transcript trả về vượt giới hạn output token | Chia đoạn phân tích transcript theo từng block 20–30 phút, sau đó tổng hợp thành 1 bản **Tóm tắt tiếng Việt** thống nhất. |
| Hệ điều hành Android/iOS tự kill app khi ghi âm nền lâu | Bắt buộc dùng **Foreground Service** (kèm notification đang ghi âm) trên Android và khai báo `UIBackgroundModes: audio` trên iOS. |
| Nghe dịch trực tiếp bị cắt giữa câu khi người nói ngắt nhịp | Tinh chỉnh ngưỡng im lặng VAD (khoảng `700ms–1000ms`), luôn đính kèm 3 câu gần nhất làm ngữ cảnh để AI dịch liền mạch; nâng cấp lên **Gemini Live API (WebSocket)** ở Phase 2. |
| Nhận diện sai tên riêng / thuật ngữ công ty | Thêm mục **"Từ vựng / Tên riêng hay dùng"** trong Cài đặt (VD: tên dự án, tên đồng nghiệp, thuật ngữ nội bộ) để chèn vào system prompt của AI. |
| Mạng yếu khi upload file ghi âm dài | Lưu file cục bộ trước, hiển thị trạng thái *Chờ phân tích*, hỗ trợ bấm thử lại không mất bản ghi. |
