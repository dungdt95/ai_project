# Build bản release – `quanlychitieu`

## Ký APK
- Keystore: `C:\Users\User\quanlychitieu-release.jks` (alias `quanlychitieu`).
- Mật khẩu + đường dẫn: `android/key.properties` (đã `.gitignore`, **không commit**).
- **Sao lưu cả 2 file trên ra nơi an toàn** (Drive cá nhân / USB). Mất keystore thì mọi bản sau
  không cài đè được lên app đã cài → người dùng phải gỡ app (mất dữ liệu nếu chưa backup).
- Thiếu `key.properties` → Gradle in cảnh báo và ký bằng khóa debug (chỉ dùng để thử).

Lịch sử: bản ≤ 1.0.0 (v6) ký bằng debug key của máy khác (SHA-256 `3267b29f…f69c`), không còn
key đó → lên 2.0.0 phải gỡ app một lần. Từ 2.0.0 dùng keystore release ở trên
(SHA-256 `72:27:75:5D:…:2E:39`).

## Các bước
1. Tăng `version:` trong `pubspec.yaml` (versionCode phải tăng) và `kAppVersion` trong
   `lib/core/constants/app_info.dart`.
2. `flutter build apk --release` (universal) hoặc
   `flutter build apk --release --split-per-abi --target-platform android-arm64` (nhẹ, máy 64-bit).
3. Đổi tên file: `build/app/outputs/flutter-apk/app-release.apk` → `QuanLyThuChi-v<version>.apk`.
4. Kiểm tra: `apksigner verify --print-certs <apk>` phải ra SHA-256 `72:27:75:5D…`.
