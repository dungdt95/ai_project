# Checklist nghiệm thu – `quanlychitieu`

Đánh `[x]` khi đạt. Người review (Claude Opus) xác nhận lại từng mục trước khi commit.

## Chung (mọi task)
- [x] `flutter analyze`: 0 error, 0 warning, không thêm info mới
- [x] `flutter test`: pass; logic/repo mới có test
- [x] `flutter build apk --debug`: thành công (task chạm pubspec/android)
- [x] Không sửa file ngoài `quanlychitieu/`, không commit
- [x] Không SQL nội suy chuỗi; ghi nhiều bảng trong 1 transaction
- [x] Provider đọc DB watch `dataVersionProvider`; thao tác ghi gọi `bumpDataVersion`

## T1 – Phase 0 + Phase 1A
- [x] Lỗi `CardTheme` đã sửa; 9 warning cũ hết
- [x] Xóa `kotlin/com/quanlychitieu/quanlychitieu/MainActivity.kt`
- [x] `schema.dart` tách khỏi `AppDatabase`; `AppDatabase` inject được DB test
- [x] `sqflite_common_ffi` + `test/helpers/test_db.dart`; test tạo DB v2 + seed
- [x] `getTotalOutstanding`: vay 10tr, trả 2tr + 3tr → 5tr (test)
- [x] `FinanceSummaryRepository` theo §1 (test: thu 10tr, chi tiền mặt 2tr, chi tín dụng 1tr, sổ 5tr, cho vay còn 3tr → tháng: thu 10tr, chi 3tr, tín dụng 1tr; tài sản = 8tr + 5tr + 3tr − 1tr = 15tr)
- [x] Home và Reports cùng dùng `NetWorthCard`/`netWorth`; "Chi tiêu" giống nhau ở 2 màn
- [x] `dataVersionProvider` thay `homeRefreshProvider`/`reportsRefreshProvider`; thêm giao dịch ở Home → tab Giao dịch/Báo cáo/Lịch cập nhật
- [x] `TransactionFilter` có `==`/`hashCode` (test) và là key của `transactionsProvider`
- [x] Backup có `schema_version`; file sai định dạng/thiếu bảng → báo lỗi, **không** xóa dữ liệu (test)
- [x] Backup từ version cao hơn → từ chối (test); cột lạ bị bỏ qua (test)
- [x] Restore xong: mọi tab cập nhật, theme áp dụng, thông báo được lên lịch lại
- [x] Xóa lần trả nợ có xác nhận; trạng thái khoản vay tính lại
- [x] `ReminderScheduler.rescheduleAll()` gọi khi mở app / đổi số ngày nhắc / restore
- [x] Tất toán, xóa sổ → hủy thông báo; xóa/trả đủ khoản vay → hủy thông báo
- [x] Thông báo lúc 08:00; ID khoản vay `1000000 + id`
- [x] Chọn kỳ hạn tự tính ngày đáo hạn; `addMonths`/`monthsBetween` có test (31/1 + 1 tháng)
- [x] Giao dịch gần đây: đúng icon/màu danh mục, tap mở sửa
- [x] Xóa danh mục đang có giao dịch → thông báo, không crash

## T2 – Phase 1B
- [x] `AuthService` + `AppLockGate`; khóa khi mở nguội và khi quay lại sau ≥ 30s
- [x] Không vòng lặp khóa khi hộp thoại sinh trắc học/khóa máy hiện lên
- [x] Switch trong Settings: bật cần xác thực thành công; máy không hỗ trợ → disabled
- [x] Tìm kiếm theo ghi chú/tên danh mục (escape `%`, `_`), debounce, chip "Mọi thời gian"
- [x] Bộ lọc danh mục / phương thức / khoảng tiền; chip hiển thị + xóa lọc; repo test
- [x] `MonthYearPicker` ở `core/widgets`, dùng ở Giao dịch, Báo cáo (cả pie), Lịch
- [x] Chip số tiền nhanh + phím `+ − × ÷`; `evaluateAmountExpression` có test (k, tr, ưu tiên phép tính, chia 0)
- [x] Bar chart có tooltip Thu/Chi + trục Y rút gọn; `formatCompact` có test

## T3 – Phase 2.1 + 2.2
- [x] DB v3: bảng `wallets`, `budgets`, `recurring_transactions`, cột `wallet_id`/`target_wallet_id`, index
- [x] Test nâng cấp v2 → v3: giao dịch giữ nguyên; `cash`/`NULL` → Tiền mặt, `qr` → TK ngân hàng, `credit` → Thẻ tín dụng
- [x] Cài mới tạo thẳng v3 (test), dùng chung hàm migration
- [x] Danh mục `transfer` được seed, ẩn khỏi màn danh mục và picker
- [x] `WalletsScreen`: thêm/sửa/lưu trữ/đặt mặc định; không xóa ví có giao dịch
- [x] Số dư ví đúng công thức (test có transfer)
- [x] Thêm giao dịch chọn ví; `payment_method` suy ra từ loại ví
- [x] Chuyển tiền: Từ ví ≠ Đến ví; không tính vào thu/chi/biểu đồ (test)
- [x] Quẹt thẻ 2tr → dư nợ 2tr; chuyển 2tr TK → thẻ → dư nợ 0, thu/chi tháng không đổi (test)
- [x] Tab "Chuyển tiền" ở màn Giao dịch; lọc theo ví
- [x] `netWorth` tính theo ví; thẻ tài sản liệt kê ví
- [x] Backup/restore có 3 bảng mới; restore backup v2 → tự seed ví + map (test)

## T4 – Phase 2.3 + 2.4 + 2.5
- [x] Ngân sách tổng + theo danh mục, cố định hằng tháng; `budgetLevel` có test (ngưỡng 80/100)
- [x] Ngân sách Ăn uống 3tr, chi 2,6tr → vàng (87%)
- [x] Thẻ Ngân sách ở Home (ẩn khi chưa đặt); SnackBar khi vượt qua 80% / 100%
- [x] Chi tín dụng tính vào ngân sách; transfer không tính
- [x] `nextOccurrence` có test (ngày 31, tháng 2, năm nhuận, hàng tuần)
- [x] Định kỳ tự động tạo giao dịch khi đến hạn, không tạo trùng khi mở app nhiều lần (test)
- [x] Định kỳ thủ công: banner Home → Tạo / Bỏ qua từng kỳ
- [x] Bỏ lỡ nhiều kỳ → xử lý tối đa 12 kỳ/mẫu
- [x] Lịch: tổng thu/chi theo ngày, đáo hạn sổ, hạn trả nợ, ghi chú; không tràn trên 360dp

## T5 – Phase 3
- [ ] DB v4: `direction`, `closed_date`, `actual_interest`, `ref_type`, `ref_id` (test v3 → v4)
- [ ] Lãi dự kiến: 100tr, 6%/năm, 6 tháng ≈ 3tr (test); hiện ở form và card
- [ ] Mở sổ có "Trích từ ví" → ví giảm, tài sản ròng không đổi (test)
- [ ] Tất toán: nhập lãi thực, chọn ví → gốc về ví + thu nhập lãi; hủy thông báo; lưu `closed_date`
- [ ] Tất toán & tái tục mở form điền sẵn
- [ ] Cho vay / Đi vay 2 tab; đi vay 5tr → tài sản ròng giảm 5tr nếu không nhận vào ví, không đổi nếu nhận vào ví (test)
- [ ] Ghi nhận trả nợ tạo giao dịch liên kết; xóa payment/khoản vay/sổ xóa giao dịch liên kết (test)
- [ ] Giao dịch liên kết không sửa/xóa trực tiếp ở màn Giao dịch
- [ ] Gọi / SMS nhắc nợ; Manifest có `<queries>`
- [ ] Lãi ước tính khoản vay khi `interestRate > 0`

## T6 – Phase 4A
- [ ] Parser offline: ≥ 30 câu test (vd. "ăn phở 55k hôm qua" → 55.000đ, Ăn uống, hôm qua)
- [ ] QuickInputSheet: preview → lưu / sửa chi tiết; mic ẩn khi không có recognizer
- [ ] Quyền `RECORD_AUDIO` + `<queries>` RecognitionService
- [ ] Xuất `.xlsx` (hoặc CSV BOM) đủ sheet, tiếng Việt không lỗi font; chọn khoảng thời gian

## T7 – Phase 4B
- [ ] AI mặc định tắt; API key trong secure storage, không vào backup/SQLite
- [ ] Kiểm tra kết nối; lỗi sai key / hết quota / mất mạng có thông báo tiếng Việt
- [ ] `AiClient` interface + fake; test fallback parser, parse JSON hóa đơn, function calling ≤ 5 vòng
- [ ] Quét hóa đơn luôn qua preview, không tự lưu
- [ ] Phân tích AI chỉ gửi dữ liệu tổng hợp; cache theo tháng
- [ ] Trợ lý hỏi đáp chỉ gọi hàm đọc
