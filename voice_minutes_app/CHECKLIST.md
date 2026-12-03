# Development & Review Checklist — `voice_minutes_app`

> **Hướng dẫn:** Dev agent đánh dấu `[x]` khi hoàn thành từng hạng mục. Reviewer sẽ kiểm tra lại, fix bug (nếu có) và ký xác nhận ở cuối file.

---

## Phase 1: Khởi tạo Project & Kiến trúc nền
- [x] Khởi tạo Flutter project trong `d:\workspace\ai_project\voice_minutes_app`
- [x] Cấu hình `pubspec.yaml` với đầy đủ packages (`flutter_riverpod`, `go_router`, `sqflite`, `path_provider`, `shared_preferences`, `dio`, `record`, `just_audio`, `flutter_tts`, `wakelock_plus`, `file_picker`, `share_plus`, `intl`, `uuid`, `sqflite_common_ffi` cho test)
- [x] Khai báo đầy đủ quyền Microphone, Foreground Service, Internet trong `AndroidManifest.xml` và `Info.plist`
- [x] Thiết lập `AppTheme` (Light & Dark Material 3) và `GoRouter` (4 tab chính + màn hình Chi tiết cuộc họp)
- [x] Cấu hình `AppConfig` đọc `GEMINI_API_KEY` từ `--dart-define` và `SharedPreferences`

## Phase 2: Data Models & SQLite Offline Database
- [x] Models: `Meeting`, `MeetingStatus`, `TranscriptSegment` (có `languageCode`, `originalText`, `reading`, `viText`), `MeetingSummary`, `ActionItem`, `MeetingBookmark`, `MeetingChatMessage`, `LiveTurn`, `AppSettings`
- [x] SQLite `AppDatabase` với các bảng: `meetings`, `transcript_segments`, `action_items`, `meeting_bookmarks`, `meeting_chats`
- [x] Hỗ trợ tìm kiếm toàn văn (search theo tiêu đề, tóm tắt, transcript, tags) và lọc theo trạng thái / đánh dấu sao
- [x] `MeetingRepository` đầy đủ CRUD (tạo, cập nhật trạng thái, lưu kết quả AI, đổi tên speaker hàng loạt, toggle hoàn thành action item, xóa cuộc họp kèm file audio)

## Phase 3: Ghi âm Cuộc họp & Import Audio (`features/recorder`)
- [x] `AudioRecorderService`: ghi âm M4A/AAC (16kHz mono), pause/resume, stream amplitude để vẽ sóng âm
- [x] Màn hình Ghi âm: đồng hồ thời lượng, biểu đồ sóng âm trực quan, nút Pause/Resume, nút **Đánh dấu mốc (Bookmark)** kèm ghi chú nhanh
- [x] Nút **Import file ghi âm** (`.m4a`, `.mp3`, `.wav`) tạo bản ghi mới
- [x] Lưu bản ghi vào SQLite ngay khi dừng ghi âm, sau đó cho phép bấm/tự động kích hoạt phân tích AI

## Phase 4: AI Pipeline Cuộc họp Đa ngôn ngữ (`vi` / `ja` / `en`)
- [x] `GeminiMeetingService`:
  - [x] Upload file audio qua **Gemini File API** (có callback tiến trình upload)
  - [x] Gọi `gemini-2.5-flash` với **Structured Output (JSON Schema)** tối ưu cho Việt–Nhật–Anh (kèm bookmarks & từ điển thuật ngữ người dùng)
  - [x] Parse JSON an toàn ra `MeetingSummary` (tiếng Việt) + `List<TranscriptSegment>` (có `reading` cho tiếng Nhật) + `List<ActionItem>`
  - [x] `askMeetingQuestion(...)`: hỏi đáp AI trên ngữ cảnh cuộc họp
  - [x] Xử lý lỗi rõ ràng + hỗ trợ bấm **Phân tích lại** khi trạng thái `failed` hoặc `recorded`

## Phase 5: Thư viện & Chi tiết Cuộc họp (`features/library`, `features/meeting_detail`)
- [x] **Thư viện (`LibraryScreen`):** tìm kiếm, lọc theo tag/yêu thích, hiển thị badge ngôn ngữ (`VI`, `JA`, `EN`), trạng thái phân tích, xóa/đánh dấu sao
- [x] **Chi tiết cuộc họp (`MeetingDetailScreen`):**
  - [x] Trình phát audio (`just_audio`): play/pause, thanh seek, tua ±15s, tốc độ `1.0x / 1.5x / 2.0x`
  - [x] **Tab Tóm tắt (Tiếng Việt):** Tổng quan, Ý chính, Quyết định chốt, Câu hỏi mở, Action Items (tick hoàn thành)
  - [x] **Tab Transcript song ngữ:** Badge ngôn ngữ, tùy chọn bật/tắt Furigana/Romaji cho tiếng Nhật, **chạm vào câu nhảy audio tới đúng giây đó**, đổi tên Speaker hàng loạt
  - [x] **Tab Hỏi AI:** Khung chat hỏi đáp lưu lịch sử vào SQLite
  - [x] **Export / Share:** Xuất biên bản Markdown sạch đẹp qua `share_plus` hoặc Copy clipboard

## Phase 6: Nghe dịch Hội thoại Trực tiếp (`features/live_translate`)
- [x] `GeminiLiveTranslateService`: nhận đoạn audio ngắn (inline base64) hoặc text kèm 3 câu ngữ cảnh gần nhất → trả về JSON `{detectedLang, originalText, reading, translatedText}`
- [x] **Chế độ Hội thoại 2 chiều:**
  - [x] Chọn nhanh 3 cặp: `Việt ↔ Nhật`, `Việt ↔ Anh`, `Nhật ↔ Anh` (hoặc Tự động nhận diện)
  - [x] Tùy chọn văn phong tiếng Nhật (**Công sở / Keigo** vs **Thân mật**)
  - [x] 2 nút nói rõ ràng, hiển thị song ngữ, nút lật nửa màn hình cho người đối diện, nút đọc TTS (`flutter_tts`)
- [x] **Chế độ Nghe dịch liên tục (Live Subtitle):**
  - [x] Bật `wakelock_plus`, tự động cắt đoạn theo nhịp nghỉ giọng nói (VAD dựa trên amplitude) hoặc khoảng thời gian ngắn → hiển thị phụ đề song ngữ liên tục
  - [x] Nút **"Lưu & Tóm tắt tiếng Việt"**: lưu phiên nghe dịch thành 1 cuộc họp trong Thư viện và gọi AI tóm tắt

## Phase 7: Cài đặt (`features/settings`)
- [x] Nhập & lưu `GEMINI_API_KEY` (ẩn/hiện key) + nút **Kiểm tra kết nối API**
- [x] Cài đặt ngôn ngữ cặp mặc định, văn phong tiếng Nhật mặc định, bật/tắt Furigana/Romaji, bật/tắt tự động đọc TTS
- [x] Quản lý **Từ điển thuật ngữ / Tên riêng** (IT, dự án, tên đồng nghiệp Nhật/Việt)
- [x] Chọn giao diện Sáng / Tối / Theo hệ thống

## Phase 8: Kiểm thử & Bàn giao
- [x] Unit tests: Models & JSON parsing, SQLite `MeetingRepository` CRUD & search, `ExportService` Markdown, `GeminiMeetingService` JSON response parsing
- [x] Widget tests: Smoke test app shell & các màn hình chính
- [x] `flutter analyze` đạt **0 errors, 0 warnings**
- [x] `flutter test` đạt **100% pass**

---

## Reviewer Verification (Dành cho Reviewer)
- [x] Đọc soát code toàn bộ `lib/` theo `RULES.md`
- [x] Kiểm tra & fix các bug phát hiện được (UI overflow, lifecycle/dispose, async race condition, JSON parsing edge cases, permissions)
- [x] Chạy lại `flutter analyze` và `flutter test` sau khi fix
- [x] Báo cáo kết quả chi tiết cho người dùng

---

## Phase 2: Nâng cấp nâng cao (4 chức năng)

### 2.1. Nghe dịch siêu nhanh bằng Gemini Live API (WebSocket)
- [x] Thêm `web_socket_channel` và xây dựng `GeminiLiveWebsocketService` kết nối `BidiGenerateContent` WebSocket
- [x] Hỗ trợ thu PCM 16kHz mono stream (`AudioRecorder.startStream`) gửi `realtimeInput` theo thời gian thực và nhận phụ đề streaming
- [x] Cho phép chọn engine **Live WebSocket** / **VAD REST** trong `LiveTranslateScreen` + tự fallback an toàn khi WebSocket lỗi

### 2.2. Xử lý cuộc họp siêu dài (> 45–90 phút) bằng chia block tự động
- [x] Tự động kích hoạt chế độ chia block 25 phút trong `GeminiMeetingService` khi thời lượng cuộc họp dài
- [x] Gọi bóc băng từng block theo khung giờ `[start..end]` trên file đã upload Gemini File API, hợp nhất & chuẩn hóa segments
- [x] Tổng hợp thành 1 bản tóm tắt tiếng Việt thống nhất (overview, keyPoints, decisions, actionItems, openQuestions)

### 2.3. Thông báo nhắc việc cho Action Items
- [x] Thêm `flutter_local_notifications` + `timezone`, nâng SQLite schema lên v2 (`onUpgrade` thêm cột `reminder_at` cho `action_items`)
- [x] Xây dựng `NotificationService` đặt/hủy lịch thông báo nhắc việc (có xử lý quyền thông báo & tự hủy khi tick hoàn thành)
- [x] Thêm nút chuông 🔔 chọn ngày & giờ nhắc trên từng Action Item trong `MeetingDetailScreen` (gợi ý sẵn từ `dueDate`)

### 2.4. Sao lưu & Khôi phục dữ liệu (Backup & Restore)
- [x] Xây dựng `BackupService`: xuất toàn bộ dữ liệu cuộc họp + cài đặt (tuyệt đối KHÔNG xuất API Key) ra file `.json` để lưu/chia sẻ lên Drive/iCloud
- [x] Hỗ trợ khôi phục từ file backup qua `file_picker` (merge an toàn theo `id`, tự đồng bộ lại bảng FTS5)
- [x] Tích hợp UI Sao lưu & Khôi phục trong `SettingsScreen`

### 2.5. Kiểm thử Phase 2 & Reviewer Verification
- [x] Unit tests cho Live WebSocket protocol/parsing, Long-meeting chunked merge, SQLite v1→v2 migration & reminder persistence, Backup/Restore roundtrip (không lộ API Key)
- [x] `flutter analyze` đạt 0 errors, 0 warnings & `flutter test` 100% pass
- [x] Reviewer kiểm tra code Phase 2, fix bug (nếu có) và báo cáo kết quả
