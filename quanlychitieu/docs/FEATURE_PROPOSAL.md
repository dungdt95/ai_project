# Khảo Sát & Đề Xuất Cải Tiến Chức Năng — App Quản Lý Chi Tiêu

> **Ngày khảo sát:** 2026-12-02  
> **Phiên bản hiện tại:** v1.0.0 (Flutter + Riverpod + SQLite local, DB v2)

---

## 1. Tổng quan hiện trạng

Ứng dụng hiện chạy hoàn toàn offline trên Android với 6 tab chính (`Tổng quan`, `Giao dịch`, `Lịch`, `Tiền gửi`, `Cho vay`, `Báo cáo`):
- **Thu/Chi**: ghi nhận giao dịch theo danh mục, có lưới icon chọn nhanh danh mục, tách riêng chi tiêu thẻ tín dụng, hỗ trợ đa theme & Dark Mode.
- **Tiền gửi ngân hàng & Cho vay**: nhóm theo ngân hàng / người vay, theo dõi nhiều đợt trả nợ, có thông báo nhắc đáo hạn (`flutter_local_notifications`).
- **Lịch âm/dương**: tích hợp lịch vạn niên (`table_calendar` + `lunar_calendar.dart`) và ghi chú theo ngày.
- **Báo cáo & Sao lưu**: biểu đồ tròn (tháng/tuần), biểu đồ cột 12 tháng, xếp hạng người vay, backup/restore JSON.

---

## 2. Các lỗi & điểm chưa nhất quán cần vá trước

| # | Vấn đề | Vị trí trong code | Ảnh hưởng |
|---|--------|-------------------|-----------|
| 1 | **Lỗi SQL fan-out tính sai `getTotalOutstanding()`** | `lib/data/repositories/loan_repository.dart` (L136–145) | `LEFT JOIN loan_payments` trực tiếp làm nhân đôi `l.amount` khi 1 khoản vay có nhiều lần trả → tổng đang cho vay bị sai nghiêm trọng. |
| 2 | **Công thức "Tổng tài sản" mâu thuẫn giữa `HomeScreen` và `ReportsScreen`** | `home_screen.dart` (L92–99) & `reports_screen.dart` (L68–69) | `HomeScreen` chỉ lấy số dư *tháng hiện tại* (sang tháng mới mất tiền mặt tích lũy cũ); `ReportsScreen` lấy *all-time* nhưng không tách chi tiêu thẻ tín dụng (`credit`). |
| 3 | **`transactionsProvider` dùng `Map` làm key của `FutureProvider.family`** | `lib/features/transactions/presentation/transactions_screen.dart` (L19–25) | `Map` không so sánh equality theo giá trị trong Dart → mỗi lần rebuild tạo provider mới, gây nháy loading và khó `invalidate`. |
| 4 | **Restore backup xong UI không tự làm mới** | `lib/features/settings/presentation/settings_screen.dart` (L110–112) | Các Riverpod provider (`depositsProvider`, `borrowerSummaryProvider`, `calendarNotesProvider`...) vẫn giữ cache cũ cho đến khi tắt mở lại app. |
| 5 | **Không thể xóa lần trả nợ đã nhập nhầm** | `lib/features/loans/presentation/loan_detail_screen.dart` (L194–209) | `LoanRepository.deletePayment()` đã có sẵn nhưng `_PaymentTile` không có nút xóa. |
| 6 | **Không hủy/cập nhật notification khi xóa, tất toán sổ hoặc đổi số ngày nhắc** | `deposits_screen.dart` (L285–294), `settings_screen.dart` (L68–73) | Vẫn bắn thông báo cho sổ đã tất toán/xóa; đổi số ngày nhắc không áp dụng cho các sổ cũ. |
| 7 | **Chi tiết UI & tính năng dở dang** | `home_screen.dart` (L334), `pubspec.yaml` (L22) | "Giao dịch gần đây" hardcode `Icons.category` và không tap sửa được; `local_auth` đã cài sẵn & có key `pin_enabled` nhưng chưa có màn hình khóa app. |
| 8 | **App không biên dịch được trên Flutter hiện tại** *(bổ sung 2026-12-02)* | `lib/core/theme/app_themes.dart` (L55) | `CardTheme` phải đổi thành `CardThemeData`; kèm 9 warning và 1 file `MainActivity.kt` trùng. |
| 9 | **"Chi tiêu" tính khác nhau giữa các màn** *(bổ sung)* | `home_screen.dart` (L88–90), `reports_screen.dart` (L160–163) | Home trừ phần tín dụng khỏi Chi tiêu, Reports cộng vào → cùng tháng 2 con số khác nhau. |
| 10 | **Tổng tài sản đếm trùng tiền gửi / cho vay** *(bổ sung)* | Luồng thêm sổ / khoản vay | Mở sổ 100tr không trừ tiền mặt/TK → tài sản tăng ảo 100tr. Giải quyết ở Phase 2–3 bằng giao dịch chuyển tiền nội bộ. |
| 11 | **Xóa danh mục đang có giao dịch bị lỗi** *(bổ sung)* | `categories_screen.dart` (L123) | `PRAGMA foreign_keys = ON` → lỗi FK không được bắt. |
| 12 | **Thông báo nhắc bắn lúc 00:00; ID khoản vay `id + 10000` dễ trùng ID sổ** *(bổ sung)* | `notification_service.dart` | Nhắc lúc nửa đêm; khi có > 10.000 sổ thì đè thông báo. |

> **Lưu ý thuật ngữ:** phương thức thanh toán thực tế trong code là `cash` (Tiền mặt), `qr` (QR / chuyển khoản), `credit` (Tín dụng). Chi tiết kỹ thuật và các quyết định điều chỉnh xem `IMPLEMENTATION_PLAN.md` v2, mục 0.

---

## 3. Đề xuất cải tiến chức năng

### Nhóm A — Nâng cấp cốt lõi & Trải nghiệm hàng ngày (Ưu tiên 1)

1. **Vá toàn bộ 12 lỗi ở mục 2** để số liệu tài chính chính xác và đồng bộ tuyệt đối giữa mọi màn hình.
2. **Hoàn thiện Khóa ứng dụng (Vân tay / khóa màn hình của máy)**: tận dụng gói `local_auth` đã có sẵn trong `pubspec.yaml`, bật/tắt trong `SettingsScreen`, tự khóa khi mở app hoặc quay lại từ background.
3. **Tìm kiếm & Lọc giao dịch nâng cao**:
   - Tìm theo từ khóa ghi chú, lọc theo danh mục, khoảng số tiền, phương thức thanh toán (*Tiền mặt / QR / Tín dụng*).
4. **Tối ưu tốc độ nhập giao dịch & Chọn tháng**:
   - Gợi ý mệnh giá nhanh (`50k`, `100k`, `200k`, `500k`) và phím tính toán mini (`+ - × ÷`) trong `AddTransactionScreen`.
   - Tái sử dụng `MonthYearPicker` (đã có ở tab Lịch) cho `TransactionsScreen` và `ReportsScreen` thay vì `showDatePicker`.
5. **Nâng cấp Biểu đồ báo cáo (`ReportsScreen`)**:
   - Thêm **tooltip khi chạm vào cột** trên `BarChart` để xem chính xác số tiền Thu/Chi từng tháng + nhãn trục Y rút gọn (`5tr`, `10tr`).

---

### Nhóm B — Hoàn thiện nghiệp vụ tài chính cá nhân (Ưu tiên 2)

6. **Ngân sách chi tiêu (Budgeting) & Cảnh báo vượt mức**:
   - Đặt hạn mức tháng cho **tổng chi** hoặc **từng danh mục** (VD: Ăn uống 4tr, Mua sắm 2tr).
   - Thanh tiến độ (Xanh <80%, Vàng 80–99%, Đỏ ≥100%) trên `HomeScreen` và cảnh báo ngay khi thêm giao dịch vượt hạn mức.
7. **Quản lý Đa ví / Tài khoản & Thanh toán thẻ tín dụng**:
   - Quản lý số dư thực tế từng **Ví / Tài khoản** (*Tiền mặt*, *TK ngân hàng*, *Ví điện tử*, *Thẻ tín dụng* có hạn mức & ngày sao kê).
   - Hỗ trợ giao dịch **Chuyển tiền giữa các ví** và **Thanh toán sao kê thẻ tín dụng** (giải quyết triệt để bài toán dư nợ thẻ tín dụng).
8. **Giao dịch định kỳ (Recurring Transactions)**:
   - Thiết lập khoản lặp lại theo tháng/tuần (Lương, tiền nhà, điện nước, internet, gói dịch vụ...) để tự động ghi nhận hoặc nhắc xác nhận 1 chạm.
9. **Biến tab Lịch thành "Lịch Tài Chính"**:
   - Hiển thị trực tiếp trên từng ô ngày của `CalendarScreen`: **tổng Thu / Chi trong ngày**, **sổ tiết kiệm đáo hạn**, **khoản vay đến hạn trả**, kết hợp với ghi chú & lịch âm hiện có.

---

### Nhóm C — Nâng cấp Tiền gửi & Cho vay (Ưu tiên 3)

10. **Tiền gửi ngân hàng thông minh hơn**:
    - Tự động tính **tiền lãi dự kiến** (`Gốc × Lãi suất × Số ngày / 365`) và hiển thị tổng gốc + lãi nhận về khi đáo hạn.
    - Luồng **Tất toán / Tái tục 1 chạm**: khi tất toán, cho chọn *tự ghi nhận tiền lãi vào Thu nhập* hoặc *Tái tục sang sổ mới* (chỉ gốc hoặc gốc + lãi).
11. **Mở rộng Cho vay → Quản lý Nợ 2 chiều (Cho vay & Đi vay)**:
    - Thêm tab **Đi vay** (mình nợ người khác) để phản ánh đúng Tổng tài sản ròng (`Tài sản - Nợ phải trả`).
    - Nút **gọi điện / nhắn tin nhắc nợ** trực tiếp từ SĐT người vay, và hỗ trợ tính lãi nếu khoản vay có `interestRate > 0`.

---

### Nhóm D — Tích hợp AI & Xuất báo cáo (Ưu tiên 4)

12. **Nhập giao dịch siêu tốc bằng Giọng nói / Text tự nhiên + AI (Hybrid — kế thừa `AI_INTEGRATION.md`)**:
    - **Offline-first**: gõ hoặc nói *"ăn phở 50k trưa nay"* → rule-based parser (chạy offline) tách số tiền, danh mục, ngày trong <100ms; nhận giọng nói dùng bộ nhận dạng vi-VN của máy (có thể cần mạng).
    - **Cloud AI opt-in (Gemini Flash — BYOK)**:
      - Quét ảnh hóa đơn/bill siêu thị hoặc ảnh biến động số dư ngân hàng → tự trích xuất giao dịch.
      - Card **Phân tích AI** trong `ReportsScreen`: phát hiện chi tiêu bất thường, so sánh xu hướng và gợi ý tối ưu ngân sách.
      - Trợ lý hỏi đáp dữ liệu chi tiêu bằng tiếng Việt qua Function Calling.
13. **Xuất báo cáo Excel (`.xlsx`) / CSV**:
    - Xuất bảng kê giao dịch theo tháng/năm, sổ tiết kiệm và công nợ để lưu trữ hoặc phân tích trên máy tính.

---

## 4. Lộ trình gợi ý

- **Phase 1 (Fix & Quick Wins):** Vá 12 lỗi mục 2 + Nhóm A (Khóa app `local_auth`, tìm kiếm/lọc, nhập nhanh, `MonthYearPicker`, nâng cấp biểu đồ).
- **Phase 2 (Tài chính lõi):** Nhóm B (Ngân sách chi tiêu, Đa ví & thanh toán thẻ tín dụng, Giao dịch định kỳ, Lịch Tài Chính).
- **Phase 3 (Tài sản & Công nợ):** Nhóm C (Tính lãi & tái tục sổ tiết kiệm, Nợ 2 chiều Cho vay / Đi vay, gọi/nhắn nhắc nợ).
- **Phase 4 (AI & Xuất dữ liệu):** Nhóm D (Voice + Rule-based parser offline, Gemini API BYOK: quét hóa đơn & AI Insights, xuất Excel/CSV).
