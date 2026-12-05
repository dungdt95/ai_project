# Music Player

Ứng dụng nghe nhạc offline cho Android viết bằng Flutter: quản lý thư viện nhạc trên máy, tải nhạc từ YouTube, playlist, lời bài hát đồng bộ (karaoke) và trợ lý AI (Gemini).

## Tính năng

- Thư viện nhạc: quét toàn bộ máy (MediaStore) hoặc chọn file thủ công; sắp xếp, tìm kiếm, sửa thông tin bài hát.
- Phát nhạc nền, điều khiển ở thông báo/màn hình khoá, hẹn giờ tắt (15/30/60 phút hoặc hết bài), hàng đợi kéo thả, shuffle/repeat.
- Tự khôi phục hàng đợi và vị trí phát khi mở lại app.
- Tab YouTube: tìm kiếm, nghe thử, tải bài hoặc cả playlist về máy (lõi yt-dlp + FFmpeg, tự dùng youtube_explode nếu yt-dlp không khả dụng).
- Playlist do người dùng tạo.
- Lời bài hát đồng bộ (LRC), trình sửa lời, tạo lời bằng AI.
- Trợ lý AI (Gemini): chuẩn hoá tên bài hàng loạt, gợi ý playlist.
- Sao lưu và phục hồi: bản nhanh `.json` (playlist, lời) hoặc bản đầy đủ `.zip` (kèm file nhạc).

## Yêu cầu

- Android 7.0 (API 24) trở lên.
- Kiến trúc CPU ARM (arm64-v8a hoặc armeabi-v7a). Thiết bị/emulator x86 không có yt-dlp, app tự chuyển sang youtube_explode.
- Để build: Flutter SDK (xem `pubspec.yaml`), Android SDK, JDK.

## Build

Chạy trong thư mục `music_player/`.

Bản debug:

```
flutter build apk --debug
```

Bản release (APK nhẹ theo từng ABI):

```
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

Thiếu `--target-platform` sẽ sinh thêm APK x86_64 không có yt-dlp. File cần cài cho điện thoại hiện đại thường là `app-arm64-v8a-release.apk` (được sao chép thêm thành `MusicPlayer.apk` trong `build/app/outputs/flutter-apk/`).

## Ký bản release

Nếu có file `android/key.properties`, bản release được ký bằng keystore trong đó. Nếu không có, build vẫn chạy nhưng ký bằng debug key (chỉ để thử, không dùng để phát hành).

1. Tạo keystore (chỉ làm một lần, cất kỹ file và mật khẩu):

```
keytool -genkey -v -keystore %USERPROFILE%\music-player-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias musicplayer
```

2. Tạo file `android/key.properties` (mẫu, thay bằng giá trị của bạn):

```
storePassword=<mật khẩu keystore>
keyPassword=<mật khẩu key>
keyAlias=musicplayer
storeFile=C:\\Users\\<tên>\\music-player-release.jks
```

`key.properties`, `*.jks`, `*.keystore` đã nằm trong `.gitignore`, không được commit. Mất keystore thì không thể cập nhật app đã phát hành.

Lưu ý: bản ký bằng debug key và bản ký bằng key thật có chữ ký khác nhau, không cài đè lên nhau được. Khi chuyển, hãy sao lưu dữ liệu (Cài đặt, Sao lưu), gỡ bản cũ rồi cài bản mới và phục hồi.

## Lấy Gemini API Key

Các tính năng AI cần API key miễn phí của Google:

1. Vào https://aistudio.google.com và đăng nhập tài khoản Google.
2. Chọn "Get API key", rồi "Create API key".
3. Trong app: Cài đặt, mục Trợ lý AI, dán key, bấm "Lưu Key" rồi "Kiểm tra".

Key được lưu trên máy và gửi tới Google qua header của yêu cầu HTTPS, không nằm trong URL. Bản sao lưu mặc định không kèm key.

## Tài liệu phát triển

- `docs/DEV_RULES.md`: quy tắc phát triển.
- `docs/IMPLEMENTATION_PLAN_V3.md`: kế hoạch hiện tại.
- `docs/CHECKLIST.md`: tiêu chí nghiệm thu.
