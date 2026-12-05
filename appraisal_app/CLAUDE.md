# appraisal_app (Giám Định AI) — hướng dẫn cho agent

App Flutter dùng cá nhân: phân tích qua ảnh (cây cảnh, động vật, quần áo, khác) bằng Gemini (BYOK), Android-first.

Trước khi làm bất cứ task nào, đọc:
- `docs/IDEA.md` — khảo sát, phân tích chức năng, rủi ro.
- `docs/PLAN.md` — đặc tả chuẩn, milestone M0–M4.
- `docs/DEV_RULES.md` — quy tắc bắt buộc.
- `docs/DEV_CHECKLIST.md` — tiêu chí nghiệm thu.

Lệnh kiểm tra (chạy trong `appraisal_app/`): `flutter analyze`, `flutter test`, `flutter build apk --debug`.
Tham khảo (chỉ đọc / sao chép): `../cooking_app/lib/core/ai/` (GeminiClient, SecureKeyStore, AiSettings).
