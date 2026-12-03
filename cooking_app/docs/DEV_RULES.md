# QUY TẮC PHÁT TRIỂN — Bếp Nhà AI (cooking_app)

Áp dụng cho mọi người/agent viết code trong `cooking_app/`. Vi phạm rule **[BẮT BUỘC]** = task không được nghiệm thu.

## 1. Phạm vi & nguồn sự thật
1. **[BẮT BUỘC]** Chỉ tạo/sửa file trong `D:\workspace\ai_project\cooking_app\`. Thư mục khác (ví dụ `music_player/` có `GeminiClient` mẫu) chỉ được **đọc để tham khảo**.
2. **[BẮT BUỘC]** Đặc tả chuẩn là `docs/PLAN.md` v2. Muốn lệch → không tự đổi đặc tả; làm theo cách gần nhất và ghi vào mục "Đề xuất thay đổi" trong báo cáo.
3. **[BẮT BUỘC]** Không `git commit/push/checkout/stash/reset/clean`. Reviewer sẽ commit.
4. Làm đúng milestone được giao, không làm trước milestone sau (được tạo interface/stub nếu cần).

## 2. Kiến trúc
1. **[BẮT BUỘC]** Phân lớp `features/*` → `data/*` → `core/*`. Widget không gọi trực tiếp `sqflite`, `Dio`, `SharedPreferences`, `FlutterSecureStorage` hay plugin thiết bị; đi qua repository/service được cung cấp bằng Riverpod provider.
2. **[BẮT BUỘC]** Logic thuần (validator, quy đổi định lượng, bỏ dấu, parse lệnh giọng nói, tính thời gian timer, đối chiếu dị ứng, parse phản hồi AI) để trong file Dart **không import Flutter UI** và có unit test.
3. Mọi phụ thuộc ngoài đặt sau lớp có thể thay thế khi test: `Clock`, `GeminiClient` (nhận `Dio` qua constructor), `TtsService`, `VoiceCommandService`, `TimerNotificationService`, `SecureKeyStore`.
4. Thời gian: lưu epoch ms; luôn lấy giờ qua `Clock`. Timer tính theo `endAtMs`, **không đếm tick**.
5. App phải chạy đầy đủ chức năng không-AI khi **không có mạng và không có API key**.

## 3. Dữ liệu
1. **[BẮT BUỘC]** Mọi recipe từ seed, AI, hoặc DB đi qua `RecipeValidator`/`Recipe.fromJson` có kiểm kiểu. Dữ liệu sai → `RecipeFormatException` tiếng Việt, không để `TypeError`/`Null check` thô lọt ra UI.
2. **[BẮT BUỘC]** Không `!` trên dữ liệu đọc từ JSON/DB/AI.
3. Migration SQLite chỉ cộng dồn; tăng `version` và viết test khi đổi schema.
4. Cập nhật seed không được xoá/sửa recipe `ai_saved`/`user_custom` và không reset `is_favorite`.
5. Ghi DB nhiều bước (seed, lưu recipe + log) dùng transaction.

## 4. AI & bảo mật
1. **[BẮT BUỘC]** API key chỉ lưu `flutter_secure_storage`; gửi bằng header `x-goog-api-key`; **không** đặt trong URL, không `print`/`debugPrint`/log key, không đưa vào backup/xuất file. Không hardcode key, không `--dart-define` key.
2. **[BẮT BUỘC]** Không commit `.env`, keystore, `key.properties`, `local.properties`.
3. Prompt/schema để tập trung trong `core/ai/`; prompt luôn chèn hồ sơ gia đình và danh sách nguyên liệu cấm.
4. Lỗi AI hiển thị bằng thông điệp tiếng Việt thân thiện (mất mạng / key sai / hết hạn mức / máy chủ bận / định dạng sai); JSON hỏng → retry đúng 1 lần.
5. Ảnh gửi AI phải nén (≤ 1024px, JPEG ~75); tối đa 4 ảnh.

## 5. UI trong bếp
1. Cooking Mode: chữ hướng dẫn ≥ 24sp, nút chính cao ≥ 64dp, tương phản tốt (dễ đọc khi đứng xa ~1m).
2. Mọi thao tác giọng nói đều có nút bấm tương đương.
3. Mỗi màn có trạng thái đang tải / trống / lỗi rõ ràng; không màn trắng, không spinner vô hạn.
4. Thoát Cooking Mode phải tắt wakelock, dừng TTS, dừng mic. Timer vẫn chạy (thông báo đã đặt).

## 6. Code style
1. `flutter_lints` mặc định; null-safety đầy đủ; tránh `dynamic` khi có thể.
2. Tên hàm/biến tiếng Anh; **chuỗi hiển thị và thông báo lỗi bằng tiếng Việt có dấu**; comment ngắn, chỉ để giải thích "tại sao".
3. File ≤ ~400 dòng; tách widget/hàm khi dài hơn.
4. Không thêm package ngoài PLAN §2.2 nếu không ghi lý do trong báo cáo.
5. **[BẮT BUỘC]** Chỉ `dart format` các file mình tạo/sửa, không format cả thư mục khác.
6. Dùng `BuildContext` sau `await` phải kiểm `mounted`/`context.mounted`.

## 7. Kiểm thử
1. **[BẮT BUỘC]** Logic mới phải có unit test, gồm ca lỗi. Tối thiểu: validator, scaleQuantity/formatQuantity, removeDiacritics/tìm kiếm, seed loader (giữ yêu thích, không đụng ai_saved), repository (sqflite_common_ffi in-memory), parseVoiceCommand, tính remaining/khôi phục timer, findAllergenConflicts, GeminiClient (Dio giả: thành công, 401, 429, JSON hỏng → retry), parse ScanResult.
2. **[BẮT BUỘC]** Trước khi báo xong, chạy trong `cooking_app/` và **dán kết quả thật**:
   - `flutter analyze` → 0 error, 0 warning (info phải có lý do)
   - `flutter test` → tất cả xanh
   - `flutter build apk --debug` → thành công (bắt buộc ở M0 và khi đổi pubspec/android)
3. Không sửa/xoá/skip test để cho xanh.
4. Không có máy thật: những gì cần thiết bị (camera, mic, TTS, chuông khi tắt màn hình) liệt kê ở "Cần kiểm thủ công".

## 8. Nội dung món ăn (seed)
1. Món Việt cơm nhà thật, định lượng hợp lý cho `baseServings` (thường 4 người), bước rõ ràng, có thời gian cho bước cần chờ (ướp, kho, ninh, ngâm).
2. Tiếng Việt chuẩn chính tả, có dấu; tên nguyên liệu thông dụng (thịt ba chỉ, nước mắm…).
3. Mỗi món có ít nhất 1 `tip` hữu ích; các nguyên liệu dễ thay thế có `substituteHint`.
4. Đủ phân bố: canh ≥ 4, mặn ≥ 6, xào ≥ 4, sáng ≥ 2; ≥ 5 món tổng thời gian ≤ 20 phút.

## 9. Báo cáo khi xong milestone
```
## Kết quả <Milestone>
- Đã làm: <hạng mục → file chính>
- Lệnh kiểm tra & kết quả: <flutter analyze / flutter test (số pass/fail) / build apk — output tóm tắt thật>
- Chưa làm / làm dở:
- Quyết định kỹ thuật tự đưa ra:
- Package thêm ngoài danh sách (lý do):
- Đề xuất thay đổi đặc tả:
- Cần kiểm thủ công trên máy thật:
```

## 10. Bổ sung cho Phase 2 (áp dụng từ M5)
1. **[BẮT BUỘC]** Đặc tả Phase 2 là `docs/PLAN_PHASE2.md`; phần không nhắc tới thì theo `docs/PLAN.md`.
2. **[BẮT BUỘC]** DB `version 2`: migration chỉ `CREATE TABLE` / `CREATE INDEX` / `ALTER TABLE ADD COLUMN`. Có test mở DB v1 có dữ liệu bằng code v2 → dữ liệu cũ còn nguyên. Không xoá/đổi tên bảng/cột cũ.
3. **[BẮT BUỘC]** Không phá luồng Phase 1: toàn bộ test Phase 1 phải còn xanh; sửa test cũ chỉ khi hành vi thay đổi có chủ đích (ví dụ bottom nav) và ghi rõ trong báo cáo.
4. **[BẮT BUỘC]** Mạng chỉ dùng ở: gọi Gemini, và tải link bài viết do người dùng nhập (M7). Tủ lạnh, thực đơn, đi chợ, nhật ký, sao lưu chạy offline.
5. **[BẮT BUỘC]** File sao lưu không bao giờ chứa API key. Nhập sao lưu trong 1 transaction, lỗi → rollback.
6. Logic thuần mới (`categorizeIngredient`, `rankRecipesByPantry`, `buildShoppingList`, lọc kết quả AI xếp thực đơn, `htmlToText`, nhận diện loại link, `expiryNotificationTime`, mã hoá/giải mã backup) có unit test kèm ca lỗi/ca biên.
7. Dải ID thông báo: timer `1001–1999`, hạn dùng `2001+`. Không dùng chung.
8. Ngày trong thực đơn lưu chuỗi `YYYY-MM-DD` theo giờ địa phương, tính từ `Clock`; tuần bắt đầu Thứ 2.
9. Ảnh nhật ký lưu trong thư mục ứng dụng (`getApplicationDocumentsDirectory()/journal/`), không lưu đường dẫn tạm; xoá bản ghi → xoá file.
10. Mọi thao tác ghi đè/xoá hàng loạt (áp dụng thực đơn AI ghi đè, xoá hết danh sách, khôi phục thay thế) phải có hộp thoại xác nhận.

## 11. Bổ sung cho Phase 3 (áp dụng từ M8)
1. **[BẮT BUỘC]** Đặc tả Phase 3 là `docs/PLAN_PHASE3.md`; phần không nhắc tới theo PLAN_PHASE2 rồi PLAN.
2. **[BẮT BUỘC]** DB `version 3`: migration chỉ cộng dồn, có test mở DB v2 có dữ liệu bằng code v3. Không đổi bảng cũ.
3. **[BẮT BUỘC]** Toàn bộ test Phase 1–2 phải còn xanh; sửa test cũ chỉ khi hành vi đổi có chủ đích (ví dụ Khám phá có tab con) và ghi trong báo cáo.
4. **[BẮT BUỘC]** Nội dung học/mẹo là tiếng Việt chuẩn, thực tế, **an toàn thực phẩm**: thịt gia cầm/heo phải chín kỹ; trứng lòng đào, đồ sống, mật ong… ghi chú không dành cho trẻ dưới 1 tuổi/bà bầu khi liên quan; không đưa lời khuyên y tế. Không bịa số liệu khoa học; con số (tỉ lệ, nhiệt độ, thời gian) phải hợp lý với bếp gia đình.
5. **[BẮT BUỘC]** Mọi file nội dung (seed, skills, tips) có validator + test chạy trên file asset thật; id tham chiếu chéo phải tồn tại.
6. Thống kê đúng định nghĩa PLAN_PHASE3 §4.1, là hàm thuần nhận `Clock`/`now`, test ca biên: nửa đêm, đổi tháng, đổi năm, chưa nấu hôm nay, log trùng ngày, món đã xoá.
7. Không thêm gói biểu đồ; vẽ bằng widget Flutter. Không thêm package mới ở Phase 3 nếu không ghi lý do.
8. Dải ID thông báo: timer `1001–1999`, hạn dùng `2001+` (dưới 3000), nhắc hằng ngày `3001`.
9. Sao lưu `formatVersion 2` phải đọc được file `formatVersion 1` (test).
