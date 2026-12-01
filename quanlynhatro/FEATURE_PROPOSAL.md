# Khảo Sát & Đề Xuất Nâng Cấp Chức Năng — App Quản Lý Nhà Trọ

> **Ngày khảo sát:** 2026-12-01  
> **Phiên bản hiện tại:** v1.0.0 (Flutter + SQLite local, DB v2 — hỗ trợ đa địa điểm)

---

## 1. Tổng quan hiện trạng

Ứng dụng hiện đã hoàn thiện bộ khung quản lý cơ bản, chạy hoàn toàn offline (SQLite):
- **Đa địa điểm (`locations`)**: quản lý nhiều cơ sở/tòa nhà, mỗi nơi có đơn giá điện/nước, STK ngân hàng, mẫu nội dung chuyển khoản và ảnh QR riêng.
- **Quản lý phòng & khách thuê**: lưới phòng theo trạng thái, cảnh báo hợp đồng sắp/đã hết hạn, gọi điện/SMS nhanh.
- **Ghi số điện nước hàng loạt & Hóa đơn**: gợi ý chỉ số cũ từ tháng trước, tự tính tiền, chia sẻ ảnh hóa đơn (PNG kèm QR).
- **Báo cáo & Sao lưu**: báo cáo 2 tab (Tổng hợp / Theo địa điểm), so sánh doanh thu với tháng trước, backup/restore toàn bộ DB + ảnh QR ra file `.zip`.

---

## 2. Các lỗi & điểm chưa đồng bộ cần vá trước

| # | Vấn đề | Vị trí trong code | Ảnh hưởng |
|---|--------|-------------------|-----------|
| 1 | **Ghi số điện/nước hàng loạt dùng sai đơn giá khi có nhiều địa điểm** | `lib/screens/meter/meter_reading_screen.dart` (L80–81) | Đọc từ `settingsRepo` cũ thay vì `app.currentLocation?.elecPrice` / `waterPrice`, gây tính sai tiền điện/nước ở địa điểm thứ 2 trở đi. |
| 2 | **Báo cáo tab "Tổng hợp" hiển thị `?` cho tên phòng thuộc địa điểm khác** | `lib/screens/reports/reports_screen.dart` (L125–126) | `roomMap` chỉ build từ `app.rooms` (phòng của địa điểm hiện tại) thay vì toàn bộ phòng của mọi địa điểm; thiếu cột tên địa điểm. |
| 3 | **Trả phòng / thêm khách không tự đồng bộ trạng thái phòng** | `lib/screens/tenants/tenant_form_screen.dart` (L86–119) | Bấm *"Đã trả phòng"* chỉ set `tenant.isCurrent = false` nhưng không đổi `room.status` sang `'vacant'`; thêm khách mới cũng không tự đổi phòng sang `'occupied'`. |
| 4 | **Dữ liệu hóa đơn không tự reload khi đổi địa điểm ở tab khác** | `lib/screens/main_shell.dart`, `home_screen.dart`, `invoices_screen.dart`, `reports_screen.dart` | Do `MainShell` dùng `IndexedStack`, đổi địa điểm ở tab Phòng/Cài đặt không kích hoạt reload danh sách hóa đơn ở các tab còn lại. |
| 5 | **Ghi chú cuối hóa đơn (`invoiceFooter`) không hiện trên ảnh hóa đơn** | `lib/screens/invoices/invoice_detail_screen.dart` | Đã có ô nhập trong `LocationFormScreen` nhưng chưa render ra trên giao diện chi tiết & ảnh xuất hóa đơn. |
| 6 | **Không xóa được `paidDate` khi bỏ đánh dấu "Đã thu"** | `lib/models/invoice.dart` (L87) | `copyWith(paidDate: null)` giữ nguyên giá trị `paidDate` cũ thay vì reset về `null`. |
| 7 | **Khôi phục backup từ phiên bản app mới hơn sẽ làm hỏng app** | `lib/services/backup_service.dart` | Ghi đè file DB không kiểm tra `PRAGMA user_version`; DB có version > `dbVersion` sẽ không mở được. Rủi ro tăng ngay khi bắt đầu nâng DB lên v3. |
| 8 | **Chi tiết hóa đơn tải toàn bộ bảng `invoices` để tìm 1 bản ghi** | `invoice_detail_screen.dart` (`_load`) | Chậm dần theo thời gian; cần `InvoiceRepository.getById`. Bấm "Đã thu" ở màn chi tiết cũng không báo cho các tab khác. |

> **Ghi chú kỹ thuật (kiểm tra 2026-12-01):** Project hiện **không resolve được dependencies** trên Flutter 3.47 (`intl ^0.18.1` xung đột `flutter_localizations` yêu cầu `intl ^0.20.3`; `CardTheme` → `CardThemeData`). Thư mục `test/` chỉ có 1 test giả. Cần một bước "Phase 0" nâng toolchain + dựng hạ tầng test trước mọi tính năng.

---

## 3. Đề xuất nâng cấp chức năng

### Nhóm A — Nâng cấp nhanh, tác động thực tế cao (Ưu tiên 1)

1. **Vá toàn bộ 8 lỗi ở mục 2**
   - Đảm bảo đa địa điểm hoạt động đồng bộ, chính xác ở mọi màn hình.

2. **VietQR động theo từng hóa đơn**
   - Tự sinh mã QR chuẩn VietQR dựa trên ngân hàng + STK của địa điểm, điền sẵn **đúng số tiền hóa đơn** và **nội dung CK** (VD: `P101 T12 2026`).
   - Ràng buộc chuẩn: nội dung CK trong QR phải **không dấu, chỉ ASCII, tối đa 25 ký tự** (giới hạn trường con EMVCo) — app tự bỏ dấu/cắt ngắn và cảnh báo khi mẫu quá dài.
   - Khách chỉ cần quét là chuyển đúng từng đồng, tránh chuyển nhầm số tiền/thiếu nội dung.
   - Vẫn giữ tùy chọn dùng ảnh QR tĩnh làm fallback.

3. **Phụ phí / Giảm trừ & Ghi chú trên hóa đơn**
   - Thêm khoản điều chỉnh linh hoạt (tiền rác, gửi xe, sửa chữa, giảm giá, tính tiền phòng lẻ ngày khi khách vào/ra giữa tháng) kèm mô tả lý do.
   - Thêm trường ghi chú riêng cho từng hóa đơn.

4. **Thu tiền 1 chạm & Lọc/Tìm kiếm nhanh**
   - Nút tick đánh dấu *"Đã thu"* ngay trên danh sách hóa đơn (không cần mở chi tiết từng HĐ).
   - Bộ lọc chip ở tab Phòng (*Tất cả / Đang thuê / Trống / Sắp hết HĐ*) và tab Hóa đơn (*Chưa thu / Đã thu / Chưa tạo*).

5. **Copy hóa đơn dạng text & Nhắc nợ nhanh**
   - Nút copy nội dung hóa đơn định dạng tin nhắn gọn đẹp để dán nhanh vào Zalo (song song với xuất ảnh PNG).
   - Nút gửi tin nhắn nhắc đóng tiền nhanh cho các phòng chưa thanh toán: mở **SMS** soạn sẵn nội dung, hoặc **bảng chia sẻ hệ thống** (chọn Zalo). *Zalo không có deep link điền sẵn nội dung tin nhắn, nên không thể "mở thẳng Zalo kèm nội dung".*

---

### Nhóm B — Hoàn thiện nghiệp vụ quản lý nhà trọ (Ưu tiên 2)

6. **Quản lý Thu – Chi & Lợi nhuận ròng**
   - Ghi nhận chi phí vận hành theo từng địa điểm/tháng: tiền điện/nước tổng đóng nhà nước, internet tổng, sửa chữa/bảo trì, tiền thuê lại nhà (nếu mô hình thuê – cho thuê).
   - Báo cáo hiển thị **Tổng thu – Tổng chi = Lợi nhuận thực**.
   - Đối chiếu tổng số điện/nước thu từ các phòng với đồng hồ tổng để phát hiện thất thoát.

7. **Quyết toán trả phòng & Gia hạn hợp đồng**
   - Nút **Gia hạn HĐ nhanh** (+6 tháng / +12 tháng) ngay trên thẻ cảnh báo hết hạn.
   - Luồng **Quyết toán trả phòng**: chốt chỉ số điện/nước cuối, tính tiền phòng lẻ ngày + chi phí hư hỏng, tự khấu trừ vào **tiền cọc**, xuất phiếu quyết toán hoàn cọc gửi khách và chuyển phòng sang Trống.
   - Hiển thị **Lịch sử khách thuê cũ** trong màn hình chi tiết phòng (`TenantRepository.getByRoom` đã có sẵn).

8. **Thu tiền từng phần & Công nợ (nợ cũ)**
   - Hỗ trợ ghi nhận khách thanh toán một phần (nhiều lần), theo dõi số tiền còn thiếu và gợi ý cộng dồn nợ cũ sang hóa đơn tháng sau.
   - Khi nợ đã kết chuyển sang tháng sau, hóa đơn cũ phải được đánh dấu *"Đã kết chuyển"* để báo cáo **không đếm nợ 2 lần**.

9. **Quản lý nhiều người ở chung phòng & Ảnh giấy tờ**
   - Lưu danh sách thành viên ở cùng phòng (họ tên, SĐT, CCCD) để phục vụ khai báo tạm trú.
   - Đính kèm ảnh chụp CCCD, hợp đồng thuê và ảnh đồng hồ điện/nước lúc chốt số để đối chiếu khi cần.

---

### Nhóm C — Báo cáo, Xuất dữ liệu & Tự động hóa (Ưu tiên 3)

10. **Xuất báo cáo Excel (`.xlsx`)**
    - Tận dụng gói `excel` đã khai báo sẵn trong `pubspec.yaml`.
    - Xuất bảng kê chi tiết theo tháng/năm (tương tự mẫu `thue_nha_2026_04.xlsx`) để lưu trữ hoặc chia sẻ.

11. **Biểu đồ trực quan trong Báo cáo**
    - Biểu đồ cột doanh thu 6–12 tháng gần nhất.
    - Tỷ lệ lấp đầy phòng (occupancy rate) và biểu đồ cơ cấu doanh thu theo từng địa điểm.

12. **Danh mục tài sản phòng & Nhật ký sửa chữa**
    - Lưu danh sách nội thất bàn giao theo phòng (điều hòa, nóng lạnh, tủ lạnh, giường...) để đối chiếu khi trả phòng.
    - Theo dõi yêu cầu sửa chữa/bảo trì (trạng thái chờ xử lý / hoàn thành + chi phí).

13. **Nhắc lịch tự động (Local Notifications) & Bảo mật**
    - Thông báo nhắc ngày chốt điện nước hàng tháng, nhắc HĐ sắp hết hạn, nhắc sao lưu dữ liệu định kỳ.
    - Tùy chọn khóa app bằng mã PIN / sinh trắc học.

---

## 4. Tự động nhập số điện/nước qua ảnh & Tích hợp AI

### 4.1. Kiến trúc tích hợp AI (Local-first — BYOK)
- Gọi trực tiếp **Gemini API**, dùng model **Flash bản ổn định mới nhất tại thời điểm triển khai** (tên model cấu hình được, không hard-code một phiên bản).
- Trong **Cài đặt**, thêm mục **Cấu hình AI**: nhập Gemini API Key (lưu mã hóa bằng `flutter_secure_storage`), bật/tắt tính năng AI, nút *"Kiểm tra kết nối"*.
- **Nguyên tắc an toàn:**
  - AI **chỉ gợi ý/điền sẵn**, người dùng luôn xác nhận trước khi lưu; AI không bao giờ tự ghi DB hay tự đánh dấu "Đã thu".
  - **Quyền riêng tư:** ảnh CCCD, ảnh sao kê ngân hàng là dữ liệu cá nhân nhạy cảm (Nghị định 13/2023/NĐ-CP). Lần đầu dùng phải hiện hộp thoại đồng ý, nói rõ ảnh được gửi lên Google; lưu ý gói Gemini API **miễn phí** có thể dùng dữ liệu để cải thiện sản phẩm.

### 4.2. Tự động nhập số điện, nước qua ảnh (Hybrid OCR + Vision AI)
- **Hướng xử lý**:
  - **Mặc định dùng Gemini Vision API** khi có mạng: hiểu ngữ cảnh đồng hồ cơ/điện tử tại Việt Nam (tự bỏ qua chữ số màu đỏ phần thập phân `0.1`, bỏ qua số serial công tơ, đọc tốt ảnh nghiêng/chói sáng).
  - **Fallback offline**: chế độ **"Chụp trước, quét sau"** khi mất mạng (hầm/tầng trệt mất sóng). *Bỏ ML Kit OCR: chỉ chạy Android, tăng dung lượng APK, độ chính xác thấp với đồng hồ cơ — không đáng so với hàng đợi quét sau.*
- **Luồng UX**:
  - Thêm nút **Camera** / **Chọn ảnh từ thư viện** ngay cạnh ô *Số mới* của Điện và Nước trong `MeterReadingScreen` và `InvoiceCreateScreen`, kèm khung ngắm căn dãy số.
  - Nén ảnh về cạnh dài ~1024px và gửi kèm ngữ cảnh (`loại đồng hồ` + `chỉ số tháng trước`) để AI trả về JSON có cấu trúc (`reading`, `confidence`, `warning`, `note`).
  - **Hậu kiểm tự động**: tự điền số vào ô *Số mới*; tô viền vàng cảnh báo nếu `mới < cũ` hoặc tiêu thụ tăng bất thường (VD: gấp >2 lần trung bình 3 tháng trước).
  - **Lưu ảnh đồng hồ gắn theo hóa đơn** để làm bằng chứng đối chiếu và gửi khách khi cần.

### 4.3. Các chức năng khai thác AI khi đã tích hợp

#### Nhóm Vision / Nhập liệu tự động
14. **Quét CCCD/CMND khi thêm khách thuê**: chụp mặt trước CCCD → AI tự trích xuất *Họ tên, Số CCCD, Ngày sinh, Địa chỉ thường trú* điền thẳng vào `TenantFormScreen`.
15. **Đối khớp chuyển khoản tự động**: chụp ảnh màn hình biến động số dư / thông báo tiền về từ app ngân hàng → AI **chỉ trích xuất** danh sách giao dịch (số tiền, nội dung, thời gian); việc **khớp với hóa đơn làm bằng code** (số tiền + mã phòng trong nội dung CK) để tránh AI "bịa" kết quả → gợi ý tick **"Đã thu"** hàng loạt, người dùng xác nhận.
16. **Quét hóa đơn chi phí** *(kết hợp module Thu–Chi)*: chụp hóa đơn EVN, nước tổng, phiếu sửa chữa → tự điền số tiền, ngày và hạng mục chi.

#### Nhóm Trợ lý giao tiếp
17. **Soạn tin nhắn Zalo theo ngữ cảnh**: tự lấy dữ liệu phòng/khách/số tiền/số ngày trễ để soạn tin nhắn với giọng điệu tùy chọn (*nhắc lần 1 lịch sự*, *nhắc quá hạn*, *hỏi gia hạn HĐ*, *thông báo bảo trì/điều chỉnh giá*) → 1 chạm copy hoặc gửi Zalo.
18. **Tạo nhanh bản thảo Hợp đồng thuê nhà / Biên bản bàn giao**: tự điền thông tin chủ nhà (`Location`), phòng, khách, tiền cọc vào mẫu chuẩn.

#### Nhóm Trợ lý tra cứu & Phân tích thông minh
19. **Hỏi – đáp dữ liệu nhà trọ bằng tiếng Việt (AI Assistant)**:
    - Hỗ trợ gõ hoặc giọng nói (Speech-to-Text): *"Tháng này còn phòng nào chưa đóng tiền?"*, *"Phòng 302 6 tháng gần đây dùng điện ra sao?"*, *"Tổng doanh thu các nhà tháng này?"*.
    - Triển khai an toàn bằng **Function Calling (Tool Calling)** của Gemini qua các hàm đọc DB định sẵn (`getUnpaidInvoices`, `getRoomHistory`, `getMonthlySummary`, `getExpiringTenants`), không cho AI tự sinh SQL.
20. **Phát hiện bất thường & Tóm tắt cuối tháng**:
    - Cảnh báo sớm phòng có điện/nước tăng đột biến (nghi rò rỉ nước, hỏng đồng hồ hoặc ghi nhầm số).
    - Tự tóm tắt tình hình kinh doanh tháng bằng 3–5 gạch đầu dòng (tỷ lệ thu đúng hạn, phòng hay trễ hẹn, tỷ lệ lấp đầy).

---

## 5. Lộ trình gợi ý

- **Đợt 0 (Nền móng):** Nâng toolchain cho build được trên Flutter hiện tại + dựng hạ tầng test (DB in-memory, test migration).
- **Đợt 1 (Quick wins):** Vá 8 lỗi mục 2 + Nhóm A (VietQR động, phụ phí/giảm trừ, thu tiền 1 chạm, lọc nhanh, copy text hóa đơn).
- **Đợt 2 (AI & OCR cốt lõi):** Nền tảng `AiService` + Cài đặt API key + Quét số điện/nước qua ảnh (có lưu ảnh & hậu kiểm) + Quét CCCD + Đối khớp chuyển khoản.
- **Đợt 3 (Nghiệp vụ sâu):** Nhóm B (Thu–Chi lợi nhuận, quyết toán trả phòng, gia hạn HĐ, lịch sử khách thuê, công nợ).
- **Đợt 4 (Mở rộng & Trợ lý AI):** Nhóm C (Xuất Excel, biểu đồ, tài sản & bảo trì, thông báo nhắc lịch) + Trợ lý soạn tin nhắn & hỏi đáp dữ liệu AI.
