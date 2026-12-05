# Quy tắc phát triển – `music_player`

Áp dụng cho mọi người/agent làm việc trên `music_player`. Đợt hiện tại: nhánh `feature/music-player-v3`, đọc kèm `IMPLEMENTATION_PLAN_V3.md` (việc cần làm) và `CHECKLIST.md` mục v3 (tiêu chí nghiệm thu). `IMPLEMENTATION_PLAN.md` (v2) chỉ còn để tham khảo lịch sử.

## 1. Môi trường & phạm vi
- Thư mục làm việc: `D:\workspace\ai_project\music_player` (nhánh `feature/music-player-v3`). Không đổi nhánh, không `git stash`/`reset`/`clean`/`checkout` file.
- Các file `voice_minutes_app/**` đang sửa dở là của project khác: **không chạm, không khôi phục**.
- Chỉ sửa file trong `music_player/`. Không chạm project khác trong repo.
- Chỉ làm đúng task được giao. Thấy lỗi ngoài phạm vi → ghi vào báo cáo, không tự sửa.
- **Không commit, không push** – người review sẽ commit sau khi duyệt.
- Không đổi `applicationId`, package Kotlin, tên MethodChannel đã định trong plan.

## 2. Kiến trúc
- Giữ cấu trúc feature-first: `lib/core/` (audio, database, theme) và `lib/features/<feature>/{data,domain,presentation}`.
- State: Riverpod `StateNotifier`/`Provider` như hiện có. Không thêm thư viện state management khác.
- UI không gọi Hive trực tiếp; đi qua repo/notifier.
- Dữ liệu đổi nhanh (vị trí phát) dùng provider riêng; widget chỉ `watch` đúng phần cần (`select`).
- Không đọc đĩa đồng bộ (`existsSync`, `readAsBytesSync`…) trong `build()`.
- Mọi `StreamSubscription`, `Timer`, `TextEditingController`, `AnimationController` tự tạo phải được huỷ.
- **Không `await` `AudioPlayer.play()` / `handler.play()`**: Future đó chỉ hoàn tất khi pause/stop → treo người gọi. Dùng `unawaited(...)`.
- Sau `await` trong widget: kiểm tra `mounted` / `context.mounted` trước khi dùng `context` hoặc `setState`.

## 3. Hive (dữ liệu người dùng – không được làm mất)
- Không đổi `typeId`, không đổi/không tái sử dụng số `@HiveField` đã có.
- Thêm field mới vào model: dùng số `@HiveField` kế tiếp, kiểu **nullable** hoặc có `defaultValue`, rồi chạy `dart run build_runner build --delete-conflicting-outputs` và commit cả file `.g.dart`.
- Dữ liệu cài đặt/trạng thái (resume…) để trong box `settings` (box không kiểu), key dạng hằng số tập trung một chỗ.

## 4. File & dung lượng
- File do app tạo: nhạc ở `<externalFiles>/MusicPlayer/`, ảnh bìa ở `<appSupport>/artworks/`. Không dùng cache cho dữ liệu cần giữ.
- **Chỉ được xoá file nằm trong thư mục của app.** Không bao giờ xoá file nhạc người dùng (MediaStore, đường dẫn ngoài thư mục app). Kiểm tra bằng `p.isWithin(appMusicDir, filePath)`.
- Thao tác file bọc `try/catch`, lỗi phụ (ảnh bìa) không làm hỏng luồng chính (tải nhạc).

## 5. Android native (GĐ3)
- Kotlin: mọi thao tác yt-dlp/FFmpeg chạy ngoài main thread; trả kết quả/gửi event về main thread.
- Lỗi native trả `PlatformException` với `code` cố định; phía Dart map sang thông báo tiếng Việt.
- Phiên bản thư viện: kiểm tra bản mới nhất, ghi rõ phiên bản đã chọn trong báo cáo.
- Build release: `flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64` (thiếu `--target-platform` sẽ sinh thêm APK x86_64 không có yt-dlp). Thiết bị/emulator x86 không có yt-dlp → app tự dùng youtube_explode.

## 6. UI & ngôn ngữ
- Chuỗi hiển thị cho người dùng: **tiếng Việt**, ngắn gọn, không lộ exception thô.
- Giữ giao diện tối và màu nhấn `0xFF1DB954` hiện có; không đổi theme.
- Thao tác xoá/không hoàn tác được phải có hộp thoại xác nhận.

## 7. Chất lượng – bắt buộc trước khi báo xong
1. `flutter analyze` → **0 error, 0 warning** (info trong file mình sửa cũng phải dọn).
2. `flutter test` → pass. Logic thuần mới (không phụ thuộc plugin) phải có unit test trong `test/`.
3. Task chạm `pubspec.yaml`, `android/`: `flutter build apk --debug` thành công.
4. Không để lại `print`/code chết/TODO không ghi chú. Dùng `debugPrint` cho log.
5. Comment giải thích *vì sao* ở chỗ không hiển nhiên; không comment kể lại code.

## 8. Bổ sung cho v3
- **Tương thích dữ liệu cũ là bắt buộc**: người dùng đã có thư viện, playlist, lyrics, bản sao lưu. Field Hive mới phải đọc được bản ghi cũ; định dạng backup mới phải khôi phục được bản sao lưu cũ (field mới là tuỳ chọn khi đọc).
- Logic thuần (không plugin) đặt ở `domain/` hoặc `lib/core/util/`, có unit test; UI/repo chỉ gọi lại.
- Kotlin mới: theo mẫu `YoutubeDlChannel.kt` (chạy nền, trả kết quả về main thread, `PlatformException` code cố định). Không thêm quyền Android mới nếu plan không nói.
- Không thêm package mới vào `pubspec.yaml` nếu plan không yêu cầu; cần thiết thì ghi lý do trong báo cáo.
- API key không bao giờ được xuất hiện trong URL, log, thông báo lỗi.
- Thao tác hàng loạt (quét, chuyển file, tải) phải có tiến trình và không chặn UI; lỗi một phần tử không dừng cả lô.

## 9. Báo cáo khi xong task
Trả về: danh sách file đã đổi + tóm tắt mỗi file; các mục checklist đã đạt / chưa đạt (kèm lý do); kết quả 3 lệnh ở mục 7 (dán phần cuối output); việc cần kiểm thử tay trên máy thật; quyết định đã tự đưa ra khi plan không nói rõ.
