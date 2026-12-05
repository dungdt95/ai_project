# Giám Định AI

App Android dùng cá nhân: chụp ảnh **cây cảnh, động vật, quần áo** (và đồ vật khác) rồi nhờ Gemini nhận dạng, đánh giá sức khoẻ / tình trạng, kiểm tra hàng hiệu, gợi ý chăm sóc và theo dõi theo thời gian.

> Kết quả do AI tạo từ ảnh và thông tin bạn cung cấp, chỉ mang tính tham khảo và có thể sai. Không thay thế bác sĩ thú y hay chuyên gia; với cây, không dùng kết quả để quyết định ăn, uống hay làm thuốc.

## Tính năng

- **Hồ sơ theo dõi**: mỗi cây / con vật / món đồ là một hồ sơ, có nhiều lần kiểm tra theo thời gian, dòng thời gian và so sánh với lần trước (tốt lên / giữ nguyên / xấu đi).
- **Chụp theo ô gợi ý + câu hỏi ngữ cảnh** (vị trí đặt, triệu chứng, tuổi…), cảnh báo ảnh mờ / tối / lóa. Ảnh lưu trên máy ≤ 2048 px, đã xoá EXIF (GPS).
- **Phân tích AI theo mô-đun**: nhận dạng, sức khoẻ (mức khẩn cấp, việc nên làm), tình trạng quần áo (hạng A–E), xác thực hàng hiệu (điểm kiểm tra, dấu hiệu đáng ngờ), chăm sóc & cảnh báo. Có chốt chặn an toàn tại máy (không kê thuốc/liều, không khẳng định ăn được…).
- **Ước giá đồ si** (quần áo, tuỳ chọn) kèm nguồn tham khảo hoặc nhãn "AI ước lượng, không có nguồn".
- **Hỏi đáp** thêm về hồ sơ, có thể đính kèm ảnh.
- **Báo cáo PDF** (A4, tiếng Việt có dấu): ảnh, ngữ cảnh, kết quả theo mô-đun, dòng thời gian, miễn trừ trách nhiệm; xem trước, chia sẻ, lưu / in.
- **Sao lưu / khôi phục** toàn bộ dữ liệu (cơ sở dữ liệu + ảnh) thành một file zip. Không chứa API key.
- Mọi chức năng không dùng AI chạy được khi không có mạng / không có key.

## Yêu cầu

- Android 7.0 trở lên (`minSdk 24`).
- Flutter 3.47 (Dart ^3.13), JDK 17 và Android SDK để build.
- API key Gemini của bạn (BYOK, không có backend).

## Lấy Gemini API key

1. Vào [Google AI Studio](https://aistudio.google.com/apikey) và đăng nhập tài khoản Google.
2. Chọn **Create API key** và sao chép key.
3. Mở app → **Cài đặt** → dán vào ô "Nhập API key mới" → **Lưu key**, rồi bấm **Kiểm tra key**.

Key chỉ được lưu trong kho bảo mật của hệ điều hành (`flutter_secure_storage`), gửi qua header `x-goog-api-key`; không nằm trong URL, log, sao lưu hay báo cáo PDF. Ảnh được gửi tới Google Gemini khi bạn bấm phân tích. Key miễn phí có thể bị giới hạn hạn mức (lỗi 429) — khi đó thử lại sau hoặc dùng key có thanh toán.

## Build

Trong thư mục `appraisal_app/`:

```bash
flutter pub get
flutter analyze
flutter test

# Debug
flutter build apk --debug

# Release (bản nhẹ theo ABI cho điện thoại 32/64-bit)
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

APK nằm ở `build/app/outputs/flutter-apk/` (`app-arm64-v8a-release.apk` cho máy 64-bit, `app-armeabi-v7a-release.apk` cho máy 32-bit). Release bật R8 (rút gọn mã) mặc định của Flutter; các plugin tự kèm luật giữ lớp nên không cần `proguard-rules.pro` riêng.

### Ký bản release

Không có `android/key.properties` thì release được ký bằng **debug key** (đủ để cài trên máy cá nhân, nhưng không cập nhật đè được lên bản ký bằng khoá khác).

Tạo keystore riêng (làm một lần, cất kỹ file và mật khẩu, **không commit**):

```bash
keytool -genkey -v -keystore giamdinh-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias giamdinh
```

Sao chép `android/key.properties.example` thành `android/key.properties` rồi điền:

```properties
storeFile=D:/khoa/giamdinh-release.jks   # đường dẫn tuyệt đối (hoặc tương đối so với android/app)
storePassword=<mật khẩu keystore>
keyAlias=giamdinh
keyPassword=<mật khẩu khoá>
```

`key.properties`, `*.jks`, `*.keystore` đã nằm trong `.gitignore`. Thiếu một trong bốn trường thì build cảnh báo và quay về debug key. Nhớ sao lưu keystore ra nơi an toàn: mất nó thì không thể cập nhật app đã cài.

## Test

```bash
flutter test
```

Bộ test mặc định không gọi mạng. Test thật với Gemini (tuỳ chọn, tốn hạn mức):

```bash
# bash
GEMINI_API_KEY=... LIVE_IMAGES_DIR=/duong/dan/anh flutter test test_live
# PowerShell
$env:GEMINI_API_KEY="..."; $env:LIVE_IMAGES_DIR="D:\anh"; flutter test test_live
```

`LIVE_IMAGES_DIR` cần có `plant.jpg`, `cat.jpg`, `jacket.jpg`; `GEMINI_MODEL` (tuỳ chọn) chọn model, mặc định `gemini-flash-lite-latest` (cũng là model mặc định của app, đổi được trong Cài đặt). Thiếu biến môi trường thì các test live tự bỏ qua; key không bị in ra.

## Sao lưu & khôi phục

**Cài đặt → Sao lưu & khôi phục.**

- *Tạo bản sao lưu* tạo `giamdinh-backup-<ngày>-<giờ>.zip` gồm `manifest.json`, `appraisal.db` và `items/**` (ảnh) rồi mở bảng chia sẻ để bạn lưu lên Drive / gửi đi.
- *Khôi phục từ file* kiểm tra file (đúng ứng dụng, đúng phiên bản, đường dẫn an toàn), hỏi xác nhận **thay thế toàn bộ dữ liệu hiện tại**, rồi thay thế; lỗi giữa chừng thì tự phục hồi dữ liệu cũ.
- Không gồm API key (nằm trong kho bảo mật), model AI và tiền tệ (cài đặt đơn giản — đặt lại sau khi chuyển máy).

## Tài liệu

[docs/IDEA.md](docs/IDEA.md) (khảo sát) · [docs/PLAN.md](docs/PLAN.md) (đặc tả) · [docs/DEV_RULES.md](docs/DEV_RULES.md) · [docs/DEV_CHECKLIST.md](docs/DEV_CHECKLIST.md) · [docs/SPIKE.md](docs/SPIKE.md)

Font PDF: Noto Sans (SIL Open Font License 1.1, xem `assets/fonts/OFL.txt`).
