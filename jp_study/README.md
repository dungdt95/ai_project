# JP Study

Ứng dụng học tiếng Nhật cá nhân (Android, offline, nội dung theo gói `.jpack`). Đặc tả: `KE_HOACH_TRIEN_KHAI_CHI_TIET.md`, quy tắc: `DEV_RULES.md`, nghiệm thu: `DEV_CHECKLIST.md`, định dạng gói: `docs/JPACK_SPEC.md`.

Trạng thái: **Milestone 5 (P0)**: app đã có Học, Ôn tập SRS, Quiz, Sổ lỗi sai, Thi thử JLPT (M2–M4) cùng tiện ích M5: sao lưu/khôi phục, sổ tay, thống kê, build release ký khoá riêng. M5.5 (từ điển) và M5.6 (KanjiVG) là P1, chưa làm.

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `packages/jpack_core` | Thư viện Dart thuần: model, validator, ruby `{漢字|かな}`, chấm điểm JLPT; `jpack_io.dart`: giải nén/đọc `.jpack` an toàn (dùng chung app + builder) |
| `tools/jpack_builder` | CLI Dart: `validate` / `build` / `catalog` |
| `app` | Ứng dụng Flutter Android (`com.personal.jpstudy`): Riverpod, GoRouter, Drift (`content.db` + `progress.db`), Pack Manager, Drive |
| `tools/voice` | Node: `gen_audio.mjs` sinh MP3 (Edge TTS) còn thiếu theo `audio_ref` |
| `sample_packs/n5_sample` | Nguồn gói mẫu N5 (JSON + media) |
| `dist/` | File `.jpack` đã build (không commit) |

## Lệnh thường dùng

Cần Dart ≥ 3.13 và Node ≥ 20 (chỉ để sinh audio).

```bash
# Kiểm thử thư viện và CLI
cd packages/jpack_core   && dart pub get && dart analyze && dart test
cd tools/jpack_builder   && dart pub get && dart analyze && dart test

# Kiểm tra gói (thư mục nguồn, thư mục đã giải nén hoặc file .jpack)
cd tools/jpack_builder
dart run bin/jpack_builder.dart validate ../../sample_packs/n5_sample

# Đóng gói -> dist/n5_sample_v1.1.0.jpack  (counts được tính tự động, không sửa file nguồn)
dart run bin/jpack_builder.dart build ../../sample_packs/n5_sample --out ../../dist

# Tạo dist/catalog.json (md5, kích thước, manifest của mọi .jpack trong thư mục)
dart run bin/jpack_builder.dart catalog ../../dist

# Sinh audio còn thiếu (cần mạng; không ghi đè file có sẵn)
cd tools/voice && npm install
node gen_audio.mjs ../../sample_packs/n5_sample --dry-run   # chỉ liệt kê
node gen_audio.mjs ../../sample_packs/n5_sample
```

Mã thoát của `jpack_builder`: `0` = OK, `1` = gói/dữ liệu có lỗi, `64` = sai cách dùng. Lỗi in dạng `LỖI: data/vocab.json [12].audio_ref: file không tồn tại: ...`.

Quy trình làm gói mới: viết JSON + đặt `audio_ref` → `validate` (sẽ báo thiếu audio) → `gen_audio.mjs` → `validate` → `build` → `catalog`.

## App Flutter (M1)

```bash
cd app
flutter pub get
dart run build_runner build      # chỉ khi sửa bảng Drift; file *.g.dart được commit vào source
flutter analyze && flutter test
flutter build apk --debug        # app/build/app/outputs/flutter-apk/app-debug.apk
```

- Đăng nhập Google Drive cần cấu hình một lần: xem `docs/GOOGLE_CLOUD_SETUP.md`.
- Dữ liệu: `content.db` (gói, dựng lại được) và `progress.db` (tiến độ cá nhân) là 2 file SQLite riêng; xoá/cập nhật gói không bao giờ đụng `progress.db`.
- Test importer dùng gói mẫu `sample_packs/n5_sample` (build lại bằng `jpack_builder` trong test), DB in-memory và thư mục tạm, chạy được trên Windows.

## Tiện ích & phát hành (M5)

- **Sao lưu & khôi phục** (Cài đặt hoặc Home → *Sao lưu & khôi phục*): `progress.db` (thẻ ôn, lịch sử, điểm thi, sổ lỗi sai, sổ tay, cài đặt) được chụp bằng `VACUUM INTO` rồi nén thành `jpstudy_backup_YYYY-MM-DD_HHmm.jpbackup` (zip: `progress.db` + `meta.json`). Xuất ra file qua hộp thoại lưu của hệ thống (không cần quyền lưu trữ, chạy Android 7–15) hoặc upload lên thư mục `_Backups/` trong thư mục Drive đã nhập ở Quản lý gói. Khôi phục kiểm file kỹ (zip an toàn, schema không mới hơn app, `integrity_check`), hiện ngày/số thẻ để xác nhận, giữ bản cũ thành `progress.db.bak` và tự trả lại nếu lỗi. Không đụng `content.db`/gói. Home nhắc sao lưu nếu quá 7 ngày. Code: `app/lib/data/backup/`, `app/lib/features/backup/`.
- **Sổ tay** (Home → *Sổ tay* hoặc nút *Ghi nhanh*): ghi từ/mẫu câu vào `personal_notes`, tuỳ chọn thêm vào ôn tập (thẻ SRS `item_type = note`, nội dung lấy từ sổ tay nên không phụ thuộc gói). Code: `app/lib/data/notes/`, `app/lib/features/notes/`.
- **Thống kê** (Home → *Thống kê*): heatmap 20 tuần, chuỗi ngày học, số thẻ theo trạng thái, tỷ lệ nhớ 30 ngày, biểu đồ điểm thi (`fl_chart`). Ôn tự do (Cram) không tính vào heatmap/chuỗi/tỷ lệ nhớ, chỉ hiển thị riêng. Phần tính toán thuần ở `app/lib/data/stats/stats_calculator.dart`.
- **Build APK release**: `flutter build apk --release --split-per-abi` sau khi tạo keystore và `app/android/key.properties`; không có key thì vẫn build được nhưng ký khoá debug kèm cảnh báo. Hướng dẫn đầy đủ: `docs/RELEASE_BUILD.md`. Phiên bản hiện tại `1.0.0+1` (sửa `app/pubspec.yaml` và `app/lib/core/app_version.dart` cùng lúc).

## Chat ôn tập: AI Sensei và Bot đố offline (M12–M13)

- **Chế độ** (Home → *Chat ôn tập* → *Chat mới*): Hỏi Sensei (từ màn ngữ pháp, kết quả thi, Sổ lỗi sai), Hỏi tự do, **Sentence Coach** (đặt câu với từ/mẫu đến hạn ôn, được chấm theo khung `Đánh giá: Đúng|Gần đúng|Sai`), **Kaiwa nhập vai** (8 tình huống N5/N4, có Gợi ý câu tiếp và Kết thúc & nhận xét) và **Đố nhanh Sổ lỗi sai** (Bot đố offline, không cần mạng). Tin nhắn của Sensei có nút loa đọc phần tiếng Nhật (giọng `ja-JP` của máy; thiếu giọng thì ẩn nút).
- Các chế độ AI dùng Gemini qua API key cá nhân (BYOK, gói miễn phí). **Cách lấy key, chọn model, hạn mức, quyền riêng tư và xử lý sự cố: xem `docs/AI_SENSEI_SETUP.md`.** Key chỉ lưu mã hoá trên máy, không vào sao lưu (đổi máy phải nhập lại).
- Học/Ôn/Thi/trò chơi vẫn 100% offline; chỉ khung chat AI mới dùng mạng. Đặc tả: `docs/KE_HOACH_M12_BOT_CHAT.md`. Code: `app/lib/data/chat/`, `app/lib/features/chat/`.
