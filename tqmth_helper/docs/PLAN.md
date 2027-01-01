# Kế hoạch Triển khai Ứng dụng Mobile — **Trợ Lý TQMĐTH** (`tqmth_helper`)

- **Thư mục dự án:** `D:\workspace\ai_project\tqmth_helper`
- **Branch Git:** `feature/tqmth-helper-app` *(tách từ `main` theo `.agents/rules/git-workflow.md`)*
- **Công nghệ chuẩn theo `ai_project` (`quanlychitieu` & `flutter-rules.md`):**
  - Flutter + `flutter_riverpod` (`^2.5.1`)
  - SQLite (`sqflite ^2.3.3`, test in-memory `sqflite_common_ffi >=2.3.5 <2.4.0` tương thích Windows App Control)
  - Gemini Free Tier REST (`http ^1.6.0`, mặc định `gemini-flash-lite-latest`, API key lưu duy nhất trong `flutter_secure_storage ^11.2.0`, gửi qua header `x-goog-api-key`)
  - `image_picker ^1.2.4`, `shared_preferences ^2.2.3`, `intl ^0.19.0`, `path ^1.9.0`, `path_provider ^2.1.3`
  - Icon tùy chỉnh: `tool/gen_icon.dart` + `flutter_launcher_icons ^0.14.4`

---

## 1. Phân tích Chức năng & Trải nghiệm Mobile (5 Tab chính)

| Tab | Tên màn hình | Chức năng cốt lõi | Hoạt động Offline? |
| :---: | :--- | :--- | :---: |
| **1** | **Đội Hình** | Xem/sửa 5 đội hình (đúng 5 mục: Tướng, Trận hình, Vị trí, Binh pháp, Thao lược + Đồ/Ngựa + Kèo ăn chắc/Kèo né), cảnh báo trùng lặp real-time, **Đề xuất đội hình thông minh** (chọn chế độ `PVP` / `NPC` / `Hybrid 2+3`, `BAN` tướng, `LOCK` đội). | **Có** (Offline Optimizer) + **AI** (Gemini Free) |
| **2** | **Mô Phỏng** | Chạy **Monte Carlo 8 hiệp** (port chuẩn từ `combat_sim.py v2.0`) trên `Isolate.run` không đơ UI: 1v1 (200–500 trận/kèo) vs **Top 7 Meta Server** hoặc **3 đạo NPC**, chế độ **Liên chiến Gauntlet (3–5 trận)**, và **Auto-Grid Search** thử đổi 1 ô chiến pháp. | **100% Offline** |
| **3** | **Quét Ảnh AI** | Chọn ảnh chụp màn hình game (`Chiến báo PvP`, `Tướng / Chiến pháp`, `Trang bị / Ngựa`, `Thao Lược`) → Gemini Free trích xuất JSON chuẩn theo `responseSchema` → hiện **Preview & Xác nhận** trước khi lưu vào SQLite. Có chế độ **nhập tay** khi offline. | Nhập tay Offline · Quét ảnh dùng Gemini Free |
| **4** | **Kho Đồ** | Danh mục có tìm kiếm không dấu & lọc: Tướng (25+), Chiến pháp (45+), Trang bị (26+), Ngựa (24+), Từ điển Địch (tách riêng, không lẫn vào kho sở hữu). | **100% Offline** |
| **5** | **Chiến Báo & Ghi Chú** | Hệ thống `chien_bao` 2 tầng: **Ghi chú & Quy luật khắc chế** (pin/thêm/sửa), **Đội Meta Server (≤8 đội)** dùng trực tiếp cho Simulator, **Nhật ký Chiến báo PvP**, kèm **Cài đặt Gemini Free API Key** (hướng dẫn lấy key miễn phí 30s, test kết nối), Dark Mode, Backup/Restore JSON (không xuất API key). | **100% Offline** (trừ test AI) |

---

## 2. Thiết kế Chiến lược Dùng AI Bản Free (Gemini Free Tier)
1. **Model mặc định tối ưu quota free:** `gemini-flash-lite-latest` (cho phép chọn `gemini-2.5-flash` trong Cài đặt).
2. **Tiết kiệm token & tránh lỗi parse:**
   - Mọi tác vụ OCR ảnh & đề xuất đội dùng `responseMimeType: 'application/json'` + `responseSchema` chặt chẽ, `temperature: 0.1`.
   - Khi gọi AI đề xuất đội hình: chỉ gửi **gói dữ liệu thô rút gọn** (đã xóa đội cũ, dưới 3,000 token) → nhận JSON đội hình → app tự kiểm tra 0 trùng lặp & chạy **Dart Monte Carlo** chấm điểm thật trên máy!
3. **Chống mất dữ liệu / lỗi mạng:**
   - Xử lý rõ các mã lỗi `401/403` (sai key), `429` (hết quota phút của bản free — báo đợi 60s), `timeout 30s`, mất mạng.
   - 100% tính năng xem đội, sửa đội, mô phỏng Monte Carlo, tra cứu kho và ghi chú đều chạy mượt khi **không có mạng & chưa nhập API key**.

---

## 3. Kiến trúc Mã nguồn (Tuân thủ `flutter-rules.md`)

```text
tqmth_helper/
├── pubspec.yaml
├── analysis_options.yaml
├── assets/
│   ├── data/seed_data.json              # Dữ liệu khởi tạo sẵn từ tài khoản zDiệpMẫn (25 tướng, 45 CP, 26 đồ, 24 ngựa, 5 đội V2, 7 Meta, 9 ghi chú)
│   └── icon/                            # Icon tùy chỉnh tạo từ tool/gen_icon.dart
├── tool/gen_icon.dart                   # Sinh icon app chủ đề Tam Quốc (đỏ son + vàng kim)
├── lib/
│   ├── main.dart
│   ├── app.dart                         # MaterialApp, Theme Light/Dark, 5-tab NavigationBar
│   ├── core/
│   │   ├── constants/                   # app_info.dart, enums.dart, formations.dart
│   │   ├── theme/                       # app_themes.dart, theme_provider.dart
│   │   ├── utils/                       # text_normalizer.dart (bỏ dấu tiếng Việt), duplicate_checker.dart (pure Dart)
│   │   └── providers/                   # data_version_provider.dart, app_providers.dart
│   ├── domain/
│   │   └── simulator/                   # PURE DART (không import package:flutter!)
│   │       ├── sim_models.dart          # SimUnit, SimTeam, SimMatchupResult, GauntletResult
│   │       ├── combat_engine.dart       # Port đầy đủ combat_sim.py v2.0 (8 hiệp, 16 đặc kỹ, thao lược, 7 Meta + 3 NPC)
│   │       └── lineup_optimizer.dart    # Offline heuristic + Monte Carlo optimizer (PVP/NPC/Hybrid, BAN/LOCK, 0 trùng)
│   ├── data/
│   │   ├── database/                    # app_database.dart, schema.dart (SQLite v1, parameterized ?, transaction)
│   │   ├── models/                      # general.dart, tactic.dart, gear_item.dart, horse_item.dart, team_lineup.dart, battle_report.dart, tactical_note.dart, meta_team.dart
│   │   └── repositories/                # inventory_repository.dart, team_repository.dart, intel_repository.dart, settings_repository.dart, seed_loader.dart
│   ├── services/
│   │   ├── ai/                          # ai_client.dart, gemini_client.dart, ai_config_service.dart, ai_game_assistant.dart (OCR ảnh + đề xuất đội + phân tích chiến báo)
│   │   └── backup_service.dart          # Export/Import JSON (không xuất API key)
│   └── features/
│       ├── teams/                       # teams_screen.dart, team_editor_sheet.dart, auto_suggest_sheet.dart
│       ├── simulator/                   # simulator_screen.dart (1v1 + Gauntlet + Grid Search trên Isolate.run)
│       ├── scanner/                     # ai_scanner_screen.dart (chọn ảnh → OCR → Preview & Confirm)
│       ├── inventory/                   # inventory_screen.dart (4 tab lọc + tìm kiếm không dấu + thêm/sửa)
│       └── intel/                       # intel_screen.dart (Ghi chú, Meta Server, Nhật ký Chiến báo, Cài đặt AI/Theme/Backup)
└── test/
    ├── domain/combat_engine_test.dart   # Test 8 hiệp, Đào Viên vs Meta, đặc kỹ, Gauntlet, deterministic seed
    ├── domain/lineup_optimizer_test.dart# Test 0 trùng lặp, BAN/LOCK, 3/3 phe
    ├── core/text_normalizer_test.dart   # Test bỏ dấu tiếng Việt & duplicate checker
    ├── data/repositories_test.dart      # SQLite in-memory (sqflite_common_ffi) CRUD + seed + transaction
    ├── services/ai_service_test.dart    # Fake http.Client test 200/401/429/timeout/malformed JSON + OCR parsing
    └── widget/app_smoke_test.dart       # Widget test 5 tab, loading/empty/error states, Dark Mode
```

---

## 4. Tiêu chí Nghiệm thu Bắt buộc (theo `flutter-checklist.md`)
1. `dart run tool/gen_icon.dart` + `dart run flutter_launcher_icons` tạo xong icon đại diện (không để icon Flutter mặc định).
2. `flutter analyze` → **0 error, 0 warning**.
3. `flutter test` → **100% pass** (đủ unit test cho `combat_engine`, `lineup_optimizer`, `text_normalizer`, SQLite repository, Fake AI client, và widget smoke test).
4. `flutter build apk --debug` → **thành công**.
5. Sau khi subagent hoàn thành: điều phối viên kiểm chứng lại, chạy commit + push lên branch `feature/tqmth-helper-app` (tuyệt đối không stage file ngoài `tqmth_helper/`).
