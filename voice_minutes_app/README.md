# AI Voice Minutes & Live Translator

App Flutter (Android/iOS) giúp ghi âm cuộc họp đa ngôn ngữ (Việt – Nhật – Anh), tóm tắt tự động bằng tiếng Việt và nghe dịch hội thoại trực tiếp. AI dùng Gemini với API key do người dùng tự nhập trong màn Cài đặt (không có key trong source).

## Tính năng

- **Ghi âm cuộc họp** (`features/recorder`): ghi âm bền bỉ chạy nền, import file audio có sẵn.
- **Biên bản AI** (`core/services/gemini_meeting_service.dart`): transcript, tóm tắt tiếng Việt, quyết định, việc cần làm (action item), bookmark, hỏi đáp về cuộc họp.
- **Thư viện & chi tiết cuộc họp** (`features/library`, `features/meeting_detail`): lưu offline bằng SQLite, export, phát lại audio.
- **Nghe dịch trực tiếp** (`features/live_translate`): Gemini Live API qua WebSocket, đọc bản dịch bằng TTS, tuỳ chọn kính ngữ tiếng Nhật và hiển thị cách đọc.
- **Sao lưu/khôi phục** (`core/services/backup_service.dart`): không bao giờ xuất API key ra file backup.

## Chạy và kiểm tra

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

## Tài liệu

- [REQUIREMENTS.md](REQUIREMENTS.md): phân tích yêu cầu
- [PLAN.md](PLAN.md): kiến trúc và lộ trình triển khai
- [RULES.md](RULES.md): quy tắc phát triển
- [CHECKLIST.md](CHECKLIST.md): checklist phát triển và review theo phase
