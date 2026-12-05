# QUY TẮC PHÁT TRIỂN — Giám Định AI (appraisal_app)

Áp dụng cho mọi người/agent viết code trong `appraisal_app/`. Vi phạm rule **[BẮT BUỘC]** = task không được nghiệm thu.

## 1. Phạm vi & nguồn sự thật
1. **[BẮT BUỘC]** Chỉ tạo/sửa file trong `D:\workspace\ai_project\appraisal_app\`. Project khác (`cooking_app/`, `music_player/`) chỉ được đọc để tham khảo / sao chép code mẫu.
2. **[BẮT BUỘC]** Đặc tả chuẩn là `docs/PLAN.md`. Muốn lệch → không tự đổi đặc tả; làm theo cách gần nhất và ghi vào "Đề xuất thay đổi" trong báo cáo.
3. **[BẮT BUỘC]** Không `git commit/push/checkout/stash/reset/clean`. Reviewer sẽ commit. File đang sửa dở của project khác: không chạm.
4. Làm đúng milestone được giao, không làm trước milestone sau (được tạo interface/stub).

## 2. Kiến trúc
1. **[BẮT BUỘC]** Phân lớp `features/*` → `data/*` → `core/*`. Widget không gọi trực tiếp `sqflite`, `Dio`, `SharedPreferences`, `FlutterSecureStorage`, `File` hay plugin; đi qua repository/service cung cấp bằng Riverpod provider.
2. **[BẮT BUỘC]** Logic thuần (validator JSON AI, `ResultPolicy`, `schema_builder`, kiểm tra chất lượng ảnh, bỏ dấu, parse giá, validate danh mục) nằm trong file **không import Flutter UI** và có unit test kèm ca lỗi.
3. Phụ thuộc ngoài đặt sau lớp thay được khi test: `Clock`, `GeminiClient` (nhận `Dio` qua constructor), `SecureKeyStore`, `PhotoStore`, `ImagePickerService`.
4. Xử lý ảnh nặng (chất lượng, nén) không chạy trên UI isolate.
5. App chạy đủ chức năng không-AI khi không mạng, không key.

## 3. Dữ liệu
1. **[BẮT BUỘC]** Mọi JSON từ AI, asset, DB, file backup đi qua `fromJson` có kiểm kiểu / validator; dữ liệu sai → exception tiếng Việt, không để `TypeError`/`Null check` thô lọt ra UI.
2. **[BẮT BUỘC]** Không dùng `!` trên dữ liệu đọc từ JSON/DB/AI.
3. Migration SQLite chỉ cộng dồn; tăng `version` và viết test khi đổi schema.
4. Ghi DB nhiều bước dùng transaction; xoá file ảnh **sau** khi DB commit; chỉ xoá file nằm trong `<appSupport>/items/` (kiểm tra `p.isWithin`).
5. Lỗi khi gọi AI **không được làm mất ảnh và câu trả lời ngữ cảnh** người dùng đã nhập.

## 4. AI, an toàn & quyền riêng tư
1. **[BẮT BUỘC]** API key chỉ lưu `flutter_secure_storage`; gửi bằng header `x-goog-api-key`; không đặt trong URL, không log, không đưa vào backup/báo cáo. Không hardcode, không `--dart-define`.
2. **[BẮT BUỘC]** Ảnh gửi AI và ảnh lưu trữ **không chứa EXIF** (GPS).
3. **[BẮT BUỘC]** Kết quả AI luôn qua `ResultPolicy` trước khi lưu/hiển thị. Không UI nào hiển thị kết quả chưa qua policy.
4. **[BẮT BUỘC]** Mọi màn kết quả và báo cáo PDF có miễn trừ trách nhiệm (cây: thêm "không dùng để quyết định ăn/uống/làm thuốc"; động vật: thêm "không thay thế thú y"). Chuỗi UI không dùng "chứng nhận", "đảm bảo", "100%".
4a. **[BẮT BUỘC]** Không hiển thị nội dung kê thuốc/liều lượng cho động vật, hay kết luận thực vật/nấm ăn được/làm thuốc được — prompt cấm + `ResultPolicy` lọc. `urgency = urgent` và `possiblyDangerous` luôn hiện banner ở đầu kết quả.
5. Prompt/schema tập trung ở `core/ai/`, có `promptVersion`; đổi prompt → tăng version.
6. Lỗi AI hiển thị tiếng Việt thân thiện; JSON hỏng → retry đúng 1 lần.
7. Giới hạn: bước 1 ≤ 3 ảnh, bước 2 ≤ 8 ảnh (+1 ảnh lần trước khi so sánh), ảnh gửi ≤ 1600px.
8. Danh mục, ô ảnh, câu hỏi chỉ khai báo trong `categories.json`; UI sinh từ dữ liệu, không hardcode theo danh mục (trừ banner an toàn theo module).

## 5. UI
1. Mỗi màn có trạng thái đang tải / trống / lỗi rõ ràng; không spinner vô hạn (có timeout + Huỷ).
2. Kết luận thể hiện bằng màu **và** chữ + biểu tượng.
3. Thao tác xoá/khôi phục (không hoàn tác được) phải có hộp thoại xác nhận.
4. Sau `await` trong widget: kiểm tra `mounted`/`context.mounted`.

## 6. Code style
1. `flutter_lints`; null-safety; tránh `dynamic`.
2. Tên hàm/biến tiếng Anh; chuỗi hiển thị/lỗi **tiếng Việt có dấu**; comment ngắn, giải thích "tại sao".
3. Không `print`; dùng `debugPrint`. Không code chết, không TODO không ghi chú.

## 7. Kiểm tra trước khi báo xong (chạy trong `appraisal_app/`)
1. `flutter analyze` → 0 error, 0 warning.
2. `flutter test` → pass.
3. Đổi `pubspec.yaml`/`android/` → `flutter build apk --debug` thành công.
   Giữ `kotlin.incremental=false` trong `android/gradle.properties` (pub cache ở ổ C, project ở ổ D → cache Kotlin incremental lỗi).

## 8. Báo cáo khi xong task
Danh sách file đã đổi + tóm tắt; mục checklist đạt/chưa đạt (lý do); output cuối của 3 lệnh §7; việc cần kiểm thử tay trên máy thật; quyết định tự đưa ra khi plan không rõ; đề xuất thay đổi đặc tả (nếu có).
