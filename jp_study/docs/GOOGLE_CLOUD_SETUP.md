# Cấu hình Google Cloud để app tải gói `.jpack` từ Google Drive

Bạn chỉ phải làm **một lần** (mất khoảng 15 phút). App chỉ cần mạng khi **tải gói** (và sao lưu ở M5); học/ôn/thi hoàn toàn offline.

> Giao diện Google Cloud Console thỉnh thoảng đổi tên menu (hiện là "Google Auth Platform" với các mục *Branding / Audience / Clients / Data Access*; trước đây là "OAuth consent screen"). Các bước dưới ghi theo ý nghĩa — hãy tìm mục có tên gần giống.

Thông tin cố định của app:

| Mục | Giá trị |
|---|---|
| Package name (applicationId) | `com.personal.jpstudy` |
| Scope cần cấp | `https://www.googleapis.com/auth/drive.readonly` (đọc gói bạn upload từ PC) và `https://www.googleapis.com/auth/drive.file` (ghi bản sao lưu ở M5) |

---

## Bước 1. Tạo project và bật Drive API

1. Vào <https://console.cloud.google.com/> bằng tài khoản Google bạn dùng để lưu gói.
2. Thanh trên cùng → chọn project → **New project** → đặt tên (ví dụ `jp-study`) → **Create**.
3. Menu **APIs & Services → Library** → tìm **Google Drive API** → **Enable**.
   (Quên bước này sẽ gặp lỗi `403 accessNotConfigured` khi lấy danh sách gói.)

## Bước 2. Màn hình đồng ý OAuth (consent) — chế độ Testing

1. **APIs & Services → OAuth consent screen** (hoặc **Google Auth Platform**) → **Get started**.
2. App name: `JP Study`; User support email: email của bạn; Audience / User type: **External**; Contact: email của bạn.
3. Mục **Audience** (hoặc *Publishing status*): để **Testing** (không cần bấm "Publish").
4. **Test users → Add users** → nhập **chính địa chỉ Gmail bạn sẽ đăng nhập trong app** (thêm cả tài khoản phụ nếu có). Chỉ các email này mới đăng nhập được khi app ở chế độ Testing.
5. Mục **Data Access / Scopes → Add or remove scopes**: thêm hai scope
   - `.../auth/drive.readonly`
   - `.../auth/drive.file`

   Nếu không thấy trong danh sách, dán thẳng URL scope vào ô "Manually add scopes". `drive.readonly` là scope "restricted", nhưng với app cá nhân ở chế độ Testing bạn **không cần** gửi xác minh (Google sẽ hiện cảnh báo "Google hasn't verified this app" khi đăng nhập — bấm **Advanced → Go to JP Study (unsafe)** là được, vì app là của bạn).

> **Lưu ý token 7 ngày:** ở chế độ Testing, Google thu hồi phiên đăng nhập sau khoảng 7 ngày. App sẽ báo "Phiên đăng nhập Google đã hết hạn" — chỉ cần bấm **Đăng nhập** lại. Việc này không ảnh hưởng gói đã cài hay tiến độ học.

## Bước 3. Lấy SHA-1 của khoá ký

Google nhận diện app Android bằng **package name + SHA-1 của khoá ký**. Bản debug và bản release dùng khoá khác nhau nên có **hai SHA-1**; mỗi SHA-1 cần một OAuth client riêng (Bước 4).

### 3a. SHA-1 debug (dùng khi chạy `flutter run` / cài APK debug)

Mở **Command Prompt**:

```bat
keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey -storepass android -keypass android
```

PowerShell:

```powershell
keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
```

Trong kết quả tìm dòng `SHA1:` (dạng `AB:CD:12:...`, 20 cặp hex) và sao chép lại. (Nếu `keytool` không có trong PATH, dùng bản đi kèm JDK/Android Studio, ví dụ `"C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"`. Cách khác: trong thư mục `app/android` chạy `gradlew signingReport`.)

Nếu chưa có file `debug.keystore`: chạy app debug một lần (`flutter build apk --debug`), Android SDK sẽ tự tạo.

### 3b. SHA-1 release (dùng cho APK phát hành, làm ở M5.4)

1. Tạo khoá **bên ngoài thư mục dự án** (đừng commit khoá lên git):

   ```bat
   keytool -genkeypair -v -keystore %USERPROFILE%\jpstudy-release.keystore -alias jpstudy -keyalg RSA -keysize 2048 -validity 10000
   ```

   Ghi nhớ mật khẩu và **sao lưu file này** — mất khoá thì không cập nhật được app đã cài.
2. Lấy SHA-1:

   ```bat
   keytool -list -v -keystore %USERPROFILE%\jpstudy-release.keystore -alias jpstudy
   ```

## Bước 4. Tạo OAuth client

**APIs & Services → Credentials → Create credentials → OAuth client ID** (hoặc mục **Clients** của Google Auth Platform → **Create client**).

### 4a. Client loại **Android** (một cái cho mỗi SHA-1)

- Application type: **Android**
- Name: `jpstudy-android-debug` (và tạo thêm `jpstudy-android-release` khi có SHA-1 release)
- Package name: `com.personal.jpstudy`
- SHA-1 certificate fingerprint: dán SHA-1 ở Bước 3

Client Android **không có** "client ID" nào phải điền vào app: Google khớp theo package + SHA-1. Sau khi tạo, đợi vài phút để có hiệu lực.

### 4b. Client loại **Web application** (dùng làm `serverClientId`)

`google_sign_in` v7 trên Android dùng Credential Manager và **bắt buộc** có Web client ID làm `serverClientId`.

- Application type: **Web application**
- Name: `jpstudy-web`
- Không cần Authorized redirect URI.
- Sau khi tạo, sao chép **Client ID** (dạng `1234567890-abcdefg.apps.googleusercontent.com`). **Không cần** Client secret và **đừng** đưa secret vào app/repo. Client ID không phải bí mật.

## Bước 5. Điền vào app

Có hai cách (chọn một):

**Cách A — nhập trong app (khuyên dùng):**
1. Mở app → **Quản lý gói nội dung → Google Drive**.
2. Mở mục **Cấu hình đăng nhập Google (nâng cao)**, dán Web client ID → **Lưu client ID**.
3. **Đóng hẳn app rồi mở lại** (Google Sign-In chỉ khởi tạo một lần mỗi lần chạy).
4. Bấm **Đăng nhập**, chọn đúng tài khoản đã thêm vào Test users, đồng ý cấp quyền xem Drive.

**Cách B — truyền lúc build:**

```bat
flutter build apk --debug --dart-define=GOOGLE_SERVER_CLIENT_ID=1234567890-abcdefg.apps.googleusercontent.com
```

(Giá trị nhập trong app, nếu có, được ưu tiên hơn `--dart-define`.)

## Bước 6. Chuẩn bị thư mục Drive và Folder ID

1. Trên máy tính, tạo một thư mục trong Google Drive (ví dụ `JPStudy_Packs`) và upload các file `*.jpack` (có thể chia thư mục con: app duyệt đệ quy). File trong **Thùng rác** bị bỏ qua.
2. Mở thư mục đó trên web; URL có dạng `https://drive.google.com/drive/folders/1AbCdEfGh...` — phần sau `/folders/` là **Folder ID**.
3. Trong app (màn **Google Drive**), dán Folder ID (hoặc dán nguyên link thư mục) → **Lưu** → danh sách gói hiện ra với trạng thái:
   - ☁️ **Chưa tải** — chưa cài trên máy
   - ✅ **Đã cài** — trùng MD5/phiên bản với bản đã cài
   - 🔄 **Có bản mới** — Drive có phiên bản cao hơn hoặc nội dung (MD5) khác bản đã cài; bấm **Cập nhật** (tiến độ học được giữ nguyên)
4. Bấm **Tải** để tải (có % tiến trình, huỷ được). App kiểm MD5 file tải về trước khi cài; lệch MD5 sẽ từ chối và xoá file tạm.

Tài khoản đăng nhập trong app phải có quyền xem thư mục (thư mục của chính bạn thì mặc định có).

## Xử lý lỗi thường gặp

| Hiện tượng | Nguyên nhân & cách xử lý |
|---|---|
| "Chưa cấu hình đăng nhập Google…" / lỗi `DEVELOPER_ERROR`, mã 10 | SHA-1 hoặc package name của client Android sai, hoặc chưa nhập Web client ID. Kiểm tra lại Bước 3–5; đợi vài phút sau khi tạo client. Nhớ rằng bản debug và release cần SHA-1 riêng. |
| "Access blocked… app has not completed the Google verification process" / `access_denied` | Email chưa nằm trong **Test users** (Bước 2.4). |
| "Google hasn't verified this app" | Bình thường với app Testing; bấm Advanced → Go to JP Study. |
| `403` khi lấy danh sách (có nội dung `accessNotConfigured`) | Chưa **Enable** Google Drive API trong đúng project (Bước 1.3). |
| `403`/`404` với Folder ID | Folder ID sai, hoặc tài khoản đăng nhập không có quyền xem thư mục. |
| "Phiên đăng nhập Google đã hết hạn" | Chế độ Testing hết hạn ~7 ngày — đăng nhập lại. |
| Không có nút chọn tài khoản / "Không mở được màn hình đăng nhập" | Máy chưa có tài khoản Google hoặc thiếu Google Play Services. |
| "MD5 không khớp" | Tải bị lỗi mạng; thử tải lại. Nếu lặp lại, upload lại file lên Drive. |

## Bảo mật

- **Không commit**: keystore (`*.keystore`, `*.jks`), `key.properties`, `google-services.json`, `client_secret*.json` (đã nằm trong `.gitignore`).
- App chỉ dùng token trong bộ nhớ khi đang gọi Drive; không lưu mật khẩu Google.
- `drive.readonly` cho phép app **đọc** Drive của bạn; app chỉ đọc thư mục bạn chỉ định. Có thể thu hồi quyền bất cứ lúc nào tại <https://myaccount.google.com/permissions>.

## Ghi chú về sao lưu lên Drive
- App tạo thư mục `_Backups/` bên trong thư mục gói (`JP_Study_Packs`). Với scope `drive.file`, Google có thể không cho app ghi vào thư mục do bạn tự tạo; khi đó app tự dùng `_Backups/` ở **gốc My Drive**. Cả hai nơi đều được quét khi chọn bản khôi phục.
- Bản sao lưu chỉ chứa tiến độ (`progress.db`), không chứa gói nội dung — sau khi cài lại app, hãy nạp lại gói rồi mới khôi phục.
