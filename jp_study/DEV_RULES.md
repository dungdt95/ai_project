# QUY TẮC PHÁT TRIỂN — JP Study

Áp dụng cho mọi người/agent viết code trong `jp_study/`. Vi phạm rule **[BẮT BUỘC]** = task không được nghiệm thu.

## 1. Phạm vi & nguồn sự thật
1. **[BẮT BUỘC]** Chỉ tạo/sửa file trong `c:\workspace\ai_project\jp_study\`. Thư mục khác trong repo (`kids_english_app/`, …) chỉ được **đọc để tham khảo**.
2. **[BẮT BUỘC]** Đặc tả chuẩn: `KE_HOACH_TRIEN_KHAI_CHI_TIET.md` v1.1 và `docs/JPACK_SPEC.md`. Muốn lệch khỏi đặc tả → dừng lại, ghi vào mục "Đề xuất thay đổi" trong báo cáo, không tự ý đổi.
3. **[BẮT BUỘC]** Không `git commit`, `git push`, đổi branch, `git stash`, `git reset`, `git clean`. Người review sẽ commit.
4. Làm đúng phạm vi milestone được giao; không làm trước milestone sau.

## 2. Kiến trúc
1. **[BẮT BUỘC]** Logic thuần (model, validate, ruby, chấm điểm) nằm trong `packages/jpack_core` — **không import Flutter**. App và builder dùng chung qua `path:` dependency; không sao chép code validate sang chỗ khác.
2. **[BẮT BUỘC]** `content.db` = dữ liệu gói (dựng lại được). `progress.db` = dữ liệu người dùng. Không có thao tác nào với gói (cài/cập nhật/xoá) được phép ghi/xoá `progress.db`.
3. **[BẮT BUỘC]** Tiến độ chỉ tham chiếu `uid` (chuỗi), không dùng id tự tăng của content.db.
4. Phân lớp app: `features/*` (UI + controller Riverpod) → `data/*` (repository, DAO, sources). Widget không gọi trực tiếp Drift/HTTP/File.
5. Mọi phụ thuộc bên ngoài đặt sau interface để test: `Clock`, `PackSource`, `SrsScheduler`, `AudioPlayerService`, `DriveAuth`.
6. Không có mạng ở bất kỳ luồng học/ôn/thi nào. Chỉ `DrivePackSource` và backup Drive được dùng mạng.

## 3. Dữ liệu & an toàn file
1. **[BẮT BUỘC]** Không đọc toàn bộ `.jpack` vào RAM (`readAsBytes`, `decodeBytes`) — dùng `InputFileStream`/stream.
2. **[BẮT BUỘC]** Chống zip-slip: từ chối entry có `..`, đường dẫn tuyệt đối, ký tự ổ đĩa, symlink. Kiểm giới hạn dung lượng & số entry trước khi giải nén.
3. **[BẮT BUỘC]** Cài/cập nhật gói trong 1 transaction; lỗi ở bất kỳ bước nào → rollback DB + xoá staging + xoá file tạm. Có dọn rác lúc khởi động.
4. Migration `progress.db` chỉ cộng dồn; tăng `schemaVersion` và viết test migration.
5. Thời gian lưu UTC epoch ms; luôn lấy giờ qua `Clock`. Timer phòng thi tính từ mốc thời gian đã lưu, không đếm tick.
6. Không commit bí mật: keystore, `key.properties`, client secret, token. Thêm vào `.gitignore`.

## 4. Code style
1. Dart: `flutter_lints`/`lints` mặc định, null-safety đầy đủ, không `dynamic` khi tránh được, không `!` bừa bãi trên dữ liệu từ JSON.
2. Parse JSON qua model có `fromJson` kiểm kiểu; lỗi dữ liệu → `PackValidationError(file, jsonPath, message)`, không ném `TypeError` thô.
3. Hàm/tên biến tiếng Anh; **chuỗi hiển thị cho người dùng và thông báo lỗi bằng tiếng Việt**; comment ngắn, tiếng Việt hoặc tiếng Anh, chỉ khi cần giải thích "tại sao".
4. File ≤ ~400 dòng; tách widget/hàm khi dài hơn.
5. Không thêm package ngoài danh sách §1.2 của kế hoạch nếu không ghi lý do trong báo cáo.
6. Node script: ESM (`.mjs`), không thêm dependency ngoài `msedge-tts` nếu không cần.
7. **[BẮT BUỘC]** Chỉ chạy `dart format --page-width 120` trên **file mình tạo/sửa**, không bao giờ format cả thư mục (tránh diff nhiễu ở code đã review). Không sửa file `*.g.dart` bằng tay — chỉ sinh lại bằng `build_runner` khi đổi schema.

## 5. Kiểm thử
1. **[BẮT BUỘC]** Mỗi task có test tự động cho logic (không cần test cho UI thuần trình bày). Logic quan trọng phải có test ca lỗi: validator, importer, scoring, SRS, timer thi, backup/restore.
2. **[BẮT BUỘC]** Trước khi báo xong: chạy và **dán kết quả thật** của:
   - `dart analyze` + `dart test` trong `packages/jpack_core` và `tools/jpack_builder`
   - `flutter analyze` + `flutter test` trong `app/` (từ M1)
   - `flutter build apk --debug` trong `app/` (từ M1, khi có thay đổi Android/plugin)
3. Không được sửa/xoá test để cho xanh; không `skip` test khi chưa ghi lý do.
4. Không có thiết bị Android: những gì cần máy thật phải liệt kê ở mục "Cần kiểm thủ công".

## 6. Nội dung tiếng Nhật (gói mẫu)
1. Từ vựng/ngữ pháp/đề phải đúng cấp độ N5, chính tả kana/kanji chuẩn, nghĩa tiếng Việt tự nhiên.
2. Mỗi câu hỏi có đúng 1 đáp án đúng, có `explanation_vi`.
3. Ruby chỉ đặt trên chữ Hán, phần đọc đúng với ngữ cảnh.

## 7. Báo cáo khi hoàn thành task/milestone
Trả về theo mẫu:
```
## Kết quả <Milestone>
- Đã làm: <task ID → file chính>
- Lệnh kiểm tra & kết quả: <dán output tóm tắt: số test pass/fail, analyze issues>
- Chưa làm / làm dở: ...
- Quyết định kỹ thuật tự đưa ra: ...
- Đề xuất thay đổi đặc tả: ...
- Cần kiểm thủ công trên máy thật: ...
```
Nói thật trạng thái: test fail thì ghi fail kèm lỗi; không ghi "đã xong" khi chưa chạy kiểm tra.
