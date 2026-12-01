# Quy tắc phát triển — App Quản Lý Nhà Trọ

Áp dụng cho mọi người/agent sửa code trong `quanlynhatro/`. Tài liệu liên quan: `IMPLEMENTATION_PLAN.md` (thiết kế), `IMPLEMENTATION_CHECKLIST.md` (tiến độ).

## 1. Phạm vi & quy trình
- Chỉ sửa file trong `quanlynhatro/`. Không đụng thư mục khác của repo.
- Làm **đúng phạm vi task được giao**; không tự thêm tính năng của Phase sau, không refactor lan man.
- Plan sai/thiếu so với code thực tế → làm phương án hợp lý nhất, **ghi lại lệch plan** trong báo cáo (mục "Lệch plan"), không im lặng bỏ qua.
- Không `git commit`, `git push`, không đổi nhánh, không `git stash`/`reset`. Người review sẽ xem bằng `git diff`.
- Sau mỗi task xong: tick `[x]` trong `IMPLEMENTATION_CHECKLIST.md`.

## 2. Cổng chất lượng (bắt buộc trước khi báo xong)
Chạy trong `quanlynhatro/`:
1. `flutter analyze` → **0 error, 0 warning** (info được phép nhưng không thêm info mới nếu tránh được).
2. `flutter test` → tất cả xanh.
3. Báo cáo dán **dòng kết quả cuối** của cả 2 lệnh. Không được báo "đã pass" nếu chưa chạy.

## 3. Database & migration
- `DatabaseHelper.dbVersion` tăng đúng 1 mỗi Phase. `onUpgrade` dùng chuỗi `if (oldVersion < N)` tuần tự, **không** `else if`.
- Migration chỉ: `ALTER TABLE … ADD COLUMN` có `DEFAULT`, `CREATE TABLE IF NOT EXISTS`, `INSERT … SELECT`, `UPDATE` dữ liệu. **Cấm** `DROP`/đổi tên bảng hay cột đang dùng.
- `_createSchema` (cài mới) phải cho ra schema **giống hệt** DB đi qua toàn bộ migration. Có test so sánh.
- Mỗi migration có unit test: DB phiên bản cũ có dữ liệu mẫu → nâng cấp → dữ liệu cũ nguyên vẹn + cột/bảng mới đúng mặc định.
- Thêm cột mới ⇒ cập nhật đủ 4 chỗ: model (field + constructor default), `copyWith`, `toMap`, `fromMap` (đọc an toàn kiểu `(map['x'] as num?)?.toInt() ?? 0`).
- Thêm bảng con của `rooms`/`tenants`/`invoices`/`locations` ⇒ cập nhật hàm `delete` tương ứng để xóa cascade.
- Đường dẫn file ảnh mới lưu **tương đối** (dưới `<AppDocs>/media/`), không lưu đường dẫn tuyệt đối.

## 4. Tiền & số liệu
- Tiền là `int` (đồng), không dùng `double`. Hiển thị qua `FormatUtils`.
- `Invoice.total` là giá trị tính (getter), không lưu DB. Mọi chỗ cộng tổng (báo cáo, text, QR) dùng `total`, không tự cộng lại các khoản.
- Logic nghiệp vụ thuần (tính tiền, VietQR, format text, khớp giao dịch) viết trong file **thuần Dart** (không import `flutter/material`) để unit test được.

## 5. State & UI
- `AppState` là nguồn dữ liệu chung. Sau khi ghi DB làm thay đổi hóa đơn/phòng/khách → gọi `app.notifyDataChanged()` (hoặc `reloadRooms()`), để các tab trong `IndexedStack` tự reload.
- Không gọi hàm load bất đồng bộ trực tiếp trong `build()` không có guard (tránh vòng lặp rebuild).
- Sau mỗi `await` trong `State`, kiểm tra `if (!mounted) return;` trước khi dùng `context`/`setState`.
- Toàn bộ chữ hiển thị bằng **tiếng Việt có dấu**. Thông báo lỗi dễ hiểu cho người không rành công nghệ.
- Thao tác phá hủy (xóa, trả phòng, restore) phải có hộp thoại xác nhận.

## 6. Thư viện
- Thêm gói bằng `flutter pub add <tên>` để lấy version tương thích, ghi version thực tế vào checklist. Không hard-code version cũ trong plan.
- Kiểm tra gói hỗ trợ **cả Android và Windows**; nếu chỉ một nền tảng, phải guard bằng `Platform.isX` và ghi chú.
- Không nâng major version gói đang dùng nếu task không yêu cầu.

## 7. AI (Phase 2+)
- AI chỉ **gợi ý/điền sẵn**; người dùng luôn xác nhận trước khi lưu. AI không tự ghi DB.
- Mọi kiểm tra hợp lý (số mới < số cũ, tăng bất thường, khớp số tiền) làm bằng code.
- Không log/in API key. Key lưu trong `flutter_secure_storage`.
- Gửi ảnh CCCD/sao kê → bắt buộc có hộp thoại đồng ý quyền riêng tư lần đầu.

## 8. Báo cáo khi hoàn thành task
1. Danh sách file đã sửa/tạo.
2. Kết quả `flutter analyze` và `flutter test` (dòng cuối).
3. Lệch plan (nếu có) + lý do.
4. Việc chưa làm được / cần người dùng kiểm tay (vd quét QR bằng app ngân hàng thật).
