# JP Study

Ứng dụng học tiếng Nhật cá nhân (Android, offline, nội dung theo gói `.jpack`). Đặc tả: `KE_HOACH_TRIEN_KHAI_CHI_TIET.md`, quy tắc: `DEV_RULES.md`, nghiệm thu: `DEV_CHECKLIST.md`, định dạng gói: `docs/JPACK_SPEC.md`.

Trạng thái: **Milestone 1** (khung app Flutter, Dual-SQLite, Pack Manager, nạp gói từ file và Google Drive). M0 (chuẩn gói, `jpack_core`, builder, gói mẫu) đã xong. Học/ôn/thi bắt đầu ở M2.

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

# Đóng gói -> dist/n5_sample_v1.0.0.jpack  (counts được tính tự động, không sửa file nguồn)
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
