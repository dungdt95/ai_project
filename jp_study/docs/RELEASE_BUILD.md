# Build APK release ký bằng khoá riêng (M5.4)

Mục tiêu: tạo APK `JP Study` ký bằng **keystore của bạn** để cài lên điện thoại và dùng đăng nhập Google Drive ổn định.

> **Quy tắc sống còn:** keystore (`*.jks`, `*.keystore`) và `android/key.properties` **không bao giờ** được commit hay gửi cho ai. Hai thứ này đã nằm trong `.gitignore`. Mất keystore = không thể cập nhật app đã cài (phải gỡ rồi cài lại, mất dữ liệu nếu chưa sao lưu), nên hãy **sao lưu keystore + mật khẩu** ở nơi an toàn (ví dụ trình quản lý mật khẩu).

Phiên bản app lấy từ `app/pubspec.yaml`, dòng `version: 1.0.0+1`: phần trước dấu `+` là `versionName`, phần sau là `versionCode` (số nguyên, **phải tăng** mỗi lần phát hành bản mới để Android cho phép cập nhật đè). Khi đổi phiên bản, sửa luôn hằng số `appVersion` trong `app/lib/core/app_version.dart` (có test nhắc nếu hai chỗ lệch nhau).

## 1. Tạo keystore (làm một lần, lưu NGOÀI repo)

Cần `keytool` (có trong JDK / Android Studio; xem `docs/GOOGLE_CLOUD_SETUP.md` nếu không có trong PATH).

Windows (cmd):

```bat
keytool -genkeypair -v -keystore %USERPROFILE%\jpstudy-release.jks -alias jpstudy -keyalg RSA -keysize 2048 -validity 10000
```

PowerShell:

```powershell
keytool -genkeypair -v -keystore "$env:USERPROFILE\jpstudy-release.jks" -alias jpstudy -keyalg RSA -keysize 2048 -validity 10000
```

`keytool` sẽ hỏi mật khẩu keystore, họ tên/đơn vị (điền gì cũng được với app cá nhân) và mật khẩu khoá (có thể trùng mật khẩu keystore). Ghi nhớ: đường dẫn file, **alias** (`jpstudy`), hai mật khẩu.

Đặt keystore ở thư mục cá nhân như trên, **không** để trong `c:\workspace\ai_project`.

## 2. Tạo `app/android/key.properties`

Tạo file `app/android/key.properties` (đã được git bỏ qua) với nội dung:

```properties
storeFile=C:\\Users\\<tên-bạn>\\jpstudy-release.jks
storePassword=<mật khẩu keystore>
keyAlias=jpstudy
keyPassword=<mật khẩu khoá>
```

- Dùng **đường dẫn tuyệt đối**; trong file `.properties` dấu `\` phải viết đôi `\\` (hoặc dùng `/`: `C:/Users/<tên-bạn>/jpstudy-release.jks`).
- Thiếu một trong 4 dòng, hoặc không có file này: Gradle in cảnh báo `CẢNH BÁO: không tìm thấy android/key.properties hợp lệ…` và **ký bằng khoá debug** để vẫn build được (chỉ dùng để thử, không phát hành, và đăng nhập Google sẽ dùng SHA-1 debug).

## 3. Lấy SHA-1 của khoá release và thêm vào OAuth client

Đăng nhập Google Drive chỉ hoạt động với APK có SHA-1 đã đăng ký. APK release có SHA-1 khác APK debug nên cần thêm một OAuth client Android nữa.

```bat
keytool -list -v -keystore %USERPROFILE%\jpstudy-release.jks -alias jpstudy
```

Sao chép dòng `SHA1:` (dạng `AB:CD:12:...`). Rồi làm theo **Bước 4a** trong `docs/GOOGLE_CLOUD_SETUP.md`: tạo OAuth client loại **Android** mới, package name `com.personal.jpstudy`, dán SHA-1 release (đặt tên `jpstudy-android-release`). Web client ID đã nhập vào app thì giữ nguyên. Đợi vài phút cho hiệu lực.

## 4. Build

```bash
cd app
flutter pub get
flutter build apk --release --split-per-abi
```

Kết quả nằm ở `app/build/app/outputs/flutter-apk/`:

| File | Dùng cho |
|---|---|
| `app-arm64-v8a-release.apk` | Hầu hết điện thoại Android hiện nay (64-bit) |
| `app-armeabi-v7a-release.apk` | Máy cũ 32-bit |
| `app-x86_64-release.apk` | Máy ảo/Chromebook |

Nếu không chắc máy thuộc loại nào, dùng `flutter build apk --release` (không `--split-per-abi`) để có một file `app-release.apk` chạy được mọi máy (lớn hơn).

Muốn chắc APK đã ký bằng khoá release: `keytool -printcert -jarfile app-arm64-v8a-release.apk` → SHA-1 phải khớp bước 3 (nếu hiện `Android Debug` nghĩa là Gradle đã rơi về khoá debug do thiếu `key.properties`).

## 5. Cài APK lên điện thoại

1. Chép file `.apk` sang máy (cáp USB, Google Drive, Zalo của chính bạn…).
2. Trên máy, mở file bằng trình quản lý tệp. Lần đầu Android hỏi quyền **cài ứng dụng từ nguồn không xác định** cho ứng dụng đang mở file → bật cho ứng dụng đó rồi quay lại cài.
3. Hoặc qua USB (đã bật Tuỳ chọn nhà phát triển → Gỡ lỗi USB): `adb install -r app-arm64-v8a-release.apk` (`-r` giữ nguyên dữ liệu khi cập nhật).

Cập nhật bản mới: tăng `versionCode` (số sau dấu `+`), build lại **bằng cùng keystore** rồi cài đè. Khác keystore hoặc `versionCode` thấp hơn → Android từ chối cài đè.

## 6. Trước khi chuyển sang máy mới / gỡ app

Dữ liệu học nằm trong app. Hãy mở **Cài đặt → Sao lưu & khôi phục** để sao lưu ra `.jpbackup` hoặc lên Google Drive trước khi gỡ app hoặc "Xoá dữ liệu".

## Web client ID khi build

Tạo file `app/dart_defines.json` (đã được git bỏ qua):

```json
{
  "GOOGLE_SERVER_CLIENT_ID": "<web-client-id>.apps.googleusercontent.com",
  "DRIVE_FOLDER_ID": "<id thư mục JP_Study_Packs, tuỳ chọn — điền sẵn khi chưa nhập trong app>"
}
```

Rồi build: `flutter build apk --release --split-per-abi --dart-define-from-file=dart_defines.json`. Không có file này thì nhập Web client ID trong app (màn hình Google Drive → Cấu hình đăng nhập Google).
