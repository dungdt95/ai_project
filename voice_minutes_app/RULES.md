# Development Rules — AI Voice Minutes & Live Translator (`voice_minutes_app`)

All agents and contributors working on `d:\workspace\ai_project\voice_minutes_app` MUST strictly follow these rules.

## 1. Tech Stack & Architecture
- **Framework:** Flutter (Dart 3, strict null-safety).
- **Architecture:** Feature-first clean structure matching `PLAN.md`:
  - `lib/core/` (config, theme, database, services)
  - `lib/models/` (immutable data models with `fromJson`, `toJson`, `copyWith`)
  - `lib/features/` (`library`, `recorder`, `meeting_detail`, `live_translate`, `settings`)
- **State Management:** `flutter_riverpod` (avoid `setState` for shared/async business logic; keep widgets focused on UI).
- **Routing:** `go_router` with clean bottom navigation shell for the 4 main tabs (**Thư viện**, **Ghi âm**, **Nghe dịch**, **Cài đặt**) and push routes for **Chi tiết cuộc họp**.
- **Local Persistence:** `sqflite` (+ `sqflite_common_ffi` for unit tests on Windows/desktop) + `shared_preferences` for settings.

## 2. Language & Domain Rules (Việt – Nhật – Anh)
- **App UI Language:** Tiếng Việt tự nhiên, rõ ràng, chuyên nghiệp.
- **Target Languages:** Tập trung tối ưu cho **Tiếng Việt (`vi`)**, **Tiếng Nhật (`ja`)**, và **Tiếng Anh (`en`)**.
- **Meeting Summary Output:** Luôn tóm tắt bằng **tiếng Việt** với cấu trúc chuẩn:
  1. Tổng quan (`overview`)
  2. Ý chính (`keyPoints`)
  3. Quyết định đã chốt (`decisions`)
  4. Việc cần làm (`actionItems`: `assignee`, `task`, `dueDate`)
  5. Câu hỏi mở / Rủi ro (`openQuestions`)
- **Japanese-Specific UX:**
  - Transcript hỗ trợ hiển thị `reading` (Furigana/Romaji) tùy chọn cho câu tiếng Nhật.
  - Nghe dịch 2 chiều sang tiếng Nhật hỗ trợ chọn văn phong: **Công sở (Keigo / Desu-Masu)** hoặc **Thân mật (Casual)**.
  - Cài đặt có mục **Từ điển thuật ngữ / Tên riêng** (chèn vào system prompt Gemini để nhận diện đúng tên dự án, tên người, từ Katakana IT).

## 3. Gemini AI & Network Rules
- **No Hardcoded Secrets:** Tuyệt đối KHÔNG hardcode `GEMINI_API_KEY` trong code. Đọc mặc định từ `String.fromEnvironment('GEMINI_API_KEY')` và cho phép người dùng nhập/lưu key cục bộ trong màn hình **Cài đặt**.
- **Model:** Sử dụng `gemini-2.5-flash` qua `dio` REST API (File API cho file ghi âm dài + `generateContent` với `responseMimeType: 'application/json'` và `responseSchema`).
- **Resilience:**
  - Mọi lời gọi AI phải có timeout hợp lý, thông báo lỗi tiếng Việt dễ hiểu (mất mạng, thiếu API key, sai key, vượt quota).
  - File ghi âm luôn được lưu cục bộ vào SQLite với trạng thái `recorded` TRƯỚC khi upload; nếu upload/phân tích lỗi thì chuyển trạng thái `failed` để người dùng bấm **Phân tích lại** mà không mất dữ liệu.
  - Parse JSON an toàn (strip markdown code fences nếu có, xử lý field null/thiếu mà không crash app).

## 4. Audio, Background & Permissions Rules
- Khai báo đầy đủ quyền trong `android/app/src/main/AndroidManifest.xml` (`RECORD_AUDIO`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS`, `INTERNET`) và `ios/Runner/Info.plist` (`NSMicrophoneUsageDescription`, `UIBackgroundModes: audio`).
- Ghi âm định dạng nén AAC/M4A (`16000 Hz`, mono, ~`32000–48000 bps`).
- Luôn `dispose()` đúng cách các `AudioRecorder`, `AudioPlayer`, `StreamSubscription`, `Timer`, `TextEditingController`.
- Sử dụng `wakelock_plus` khi đang ở chế độ **Nghe dịch liên tục (Live Subtitle)** và tắt khi rời màn hình.

## 5. Code Quality & Verification Gates
- Tuân thủ `flutter_lints`. Không để lại code chết, print debug bừa bãi (dùng `debugPrint` khi cần), hay TODO chưa xử lý ở luồng chính.
- Giao diện Material 3 sạch sẽ, hỗ trợ Dark/Light mode, không bị `RenderFlex overflow` trên màn hình nhỏ.
- **Bắt buộc chạy và pass trước khi bàn giao review:**
  1. `flutter pub get`
  2. `flutter analyze` → **0 errors, 0 warnings**
  3. `flutter test` → **100% tests pass** (bao gồm unit test cho models, JSON parsing, SQLite repository, export Markdown, và widget test cho các màn hình chính).
  4. Cập nhật trạng thái `[x]` đầy đủ vào `CHECKLIST.md`.
