# Checklist triển khai — App Quản Lý Nhà Trọ

> Thiết kế chi tiết: `IMPLEMENTATION_PLAN.md` · Quy tắc: `CLAUDE.md`
> Ký hiệu: `[ ]` chưa làm · `[x]` xong (dev tự tick) · **R** = reviewer đã duyệt

## Phase 0 — Nền móng (DB v2)
- [x] 0.1 `intl` → `^0.20.3`; `flutter pub get` thành công
- [x] 0.2 `CardTheme` → `CardThemeData` (`lib/config/app_theme.dart`)
- [x] 0.3 `flutter analyze`: 0 error, 0 warning (xóa field `_monthFormat` thừa…)
- [x] 0.4 `DatabaseHelper`: hook test dùng `databaseFactoryFfi` + `inMemoryDatabasePath`
- [x] 0.5 Test migration v1 → v2 (bảng `locations`, cột `rooms.location_id`)
- [x] 0.6 Test model `Invoice` (`total`, `toMap/fromMap`)
- [x] 0.7 Xóa test placeholder `test/widget_test.dart`
- [x] 0.8 (đạt qua `flutter build apk --debug`; Windows vẫn thiếu VS toolchain)
- [x] 0.9 Nâng cấu hình Android (AGP 8.x, Kotlin 2.x, Gradle wrapper 8.x, cú pháp `plugins {}` declarative) → `flutter build apk --debug` thành công — AGP 9.1.0, Kotlin 2.4.0, Gradle 9.3.1, Java 17
- [x] 0.10 *(Ghi nhận khi review, làm trước Phase 3)* `TenantFormScreen._save` luôn set `isCurrent: true` khi sửa → sửa khách cũ sẽ "hồi sinh" họ; phải giữ `widget.tenant.isCurrent`
- [x] **R** Phase 0 — reviewer duyệt 2026-12-01 (APK debug build OK)

## Phase 1 — Vá lỗi & Quick wins (DB v2 → v3)
### 1A. Database
- [x] 1.1 `dbVersion = 3`, `_upgradeV2toV3` (`bank_bin`, `extra_fee`, `extra_fee_note`, `notes`) + `_createSchema`
- [x] 1.2 Migration tự điền `bank_bin` theo `bank_name`
- [x] 1.3 Model `Location.bankBin`, `Invoice.extraFee/extraFeeNote/notes` (đủ 4 chỗ: field, copyWith, toMap, fromMap)
- [x] 1.4 Test migration v2 → v3 + test schema cài mới == schema sau migration

### 1B. Vá 8 lỗi
- [x] B1 Ghi số hàng loạt dùng đơn giá của `currentLocation`
- [x] B2 Báo cáo Tổng hợp: map phòng mọi địa điểm + tên địa điểm
- [x] B3 Thêm khách → phòng `occupied`; trả phòng → `vacant` (logic trong AppState/repo)
- [x] B4 `AppState.dataVersion` + `notifyDataChanged()`; Home/Invoices/Reports tự reload
- [x] B5 `invoiceFooter` hiển thị trong vùng xuất ảnh
- [x] B6 `Invoice.copyWith(clearPaidDate:)` + test
- [x] B7 Restore từ chối backup có `user_version` > `dbVersion`, không đụng DB hiện tại
- [x] B8 `InvoiceRepository.getById`, `TenantRepository.getById`; `_togglePaid` gọi `notifyDataChanged`

### 1C. Tính năng
- [x] F1 `qr_flutter` (ghi version: 4.1.0)
- [x] F2 `lib/utils/vietqr_utils.dart`: bank list, bỏ dấu, sanitize ≤25 ký tự, payload EMVCo, CRC16
- [x] F3 Test VietQR (CRC `123456789` = `29B1`, cấu trúc trường, sanitize)
- [x] F4 `LocationFormScreen`: dropdown ngân hàng, placeholder `[PHONG]` `[THANG]`, cảnh báo cắt nội dung
- [x] F5 `InvoiceDetailScreen`: QR động + toggle QR tĩnh + nội dung CK đã sanitize
- [x] F6 Phụ phí/Giảm trừ + ghi chú: `InvoiceCreateScreen` (validate total ≥ 0), `InvoiceDetailScreen`, Báo cáo; `MeterReadingScreen` giữ `extraFee/notes` cũ
- [x] F7 `InvoicesScreen`: chip lọc + tick thu nhanh + Hoàn tác
- [x] F8 `RoomsScreen`: tìm kiếm không dấu + chip lọc
- [x] F9 `invoice_text_formatter.dart` + test
- [x] F10 Nút "Copy nội dung" + "Nhắc đóng tiền" (SMS / Share)

### 1D. Nghiệm thu
- [x] `flutter analyze` 0 error/warning · `flutter test` xanh · build debug OK
- [ ] *(Người dùng)* Quét VietQR bằng app ngân hàng thật
- [ ] *(Người dùng)* Chạy thử trên máy thật với DB v2 hiện có
- [x] **R** Phase 1 (code) — reviewer duyệt 2026-12-01; đã sửa lỗi QR tĩnh nhà 1 hiện cho địa điểm chưa có STK (`isDefaultStaticQrAccount` + 3 test, tổng 48 test). Còn chờ 2 mục kiểm tay của người dùng ở trên.

## Phase 2 — AI & ảnh đồng hồ (DB v3 → v4)
- [x] 2.1 Migration v4 + `media_store.dart` (đường dẫn tương đối) + test
- [x] 2.2 Backup/Restore thư mục `media/`
- [x] 2.3 Gói: http 1.6.0 · flutter_secure_storage 10.3.4 · image_picker 1.2.4 · image 4.3.0
- [x] 2.4 Quyền Android `INTERNET`, `CAMERA`
- [x] 2.5 `ai_config_service`, `gemini_client` (lỗi tiếng Việt, timeout)
- [x] 2.6 `AiSettingsScreen` + thông báo quyền riêng tư
- [x] 2.7 `meter_ocr_service` + kiểm tra hợp lý bằng code + UI ghi số / tạo HĐ
- [x] 2.8 Hàng đợi "chụp trước, quét sau"
- [x] 2.9 `id_card_ocr_service` + nút Quét CCCD (DB v6 `birth_date`/`permanent_address`, hộp thoại đồng ý của khách, không lưu ảnh) + test
- [x] 2.10 `bank_reconcile_service` (trích xuất AI + khớp thuần Dart) + test khớp + UI "Đối khớp CK" (xác nhận mới ghi)
- [x] 2.9b Công tắc bật/tắt riêng từng tính năng AI (đọc số mặc định BẬT; CCCD + đối khớp mặc định TẮT) + `AiFeatureFlags` + test; nút AI ẩn khi tắt
- [x] 3.3b Công tắc thứ 4 "Quét biên lai chi phí" (`AiFeature.expenseScan`, khóa `ai_feat_expense`, mặc định TẮT) + test
- [x] 2.11a Bộ 10 ảnh công tơ ĐIỆN thật + đáp án (`docs/meter_samples/elec_2026_11_ground_truth.json`) — *chủ nhà xác nhận 3 mục needs_confirm*
- [x] 2.11b `tool/eval_meter_ocr.dart` đạt ≥ 9/10 trên bộ ảnh điện (cần Gemini API key) — chạy thật 2026-12-01: 10/10, nhãn 10/10, model gemini-flash-lite-latest (`dart run tool/eval_meter_ocr.dart`)
- [x] 2.11c Gợi ý phòng từ nhãn dán (T2-1 → 201)
- [ ] 2.12 Đồng hồ NƯỚC — **PENDING** (chưa có ảnh)
- [x] 2.13 `rooms.meter_label` (migration v4 gợi ý theo số phòng, sửa được ở RoomFormScreen) + khớp nhãn đã chuẩn hóa + test
- [x] 2.14 Chuỗi model dự phòng (503/429/timeout) + timeout 30s + test bằng client giả
- [x] 2.15 Nguyên mẫu prompt đạt 10/10 (`docs/meter_samples/prototype/`)
> **Phạm vi 2A**: 2.1–2.8, 2.11b, 2.11c, 2.13, 2.14. **2B** (code xong, chờ kiểm tay): 2.9, 2.10, 2.9b (DB v6).
- [x] **R** Phase 2A (code) — reviewer duyệt 2026-12-01: eval chạy lại 10/10; đã sửa lỗi chụp lại cùng phòng ghi đè file → thumbnail hiện ảnh cũ do cache (tên file duy nhất + 2 test, tổng 91 test); loại `docs/**` khỏi analyze. Chờ kiểm tay trên điện thoại.
- [x] **R** Phase 2B — reviewer duyệt 2026-12-01: đã sửa lỗi quét lại cùng ảnh sao kê ghi thu 2 lần (dấu vân tay giao dịch trong ghi chú payment + lọc trước khi khớp + chặn ở writer, 2 test; tổng 184). Chất lượng đọc CCCD/sao kê thật chưa nghiệm thu (chưa có ảnh mẫu).

## Phase 3 — Nghiệp vụ sâu (DB v4 → v5)
- [x] 3.1 Migration v5 (`expenses`, `payments`, `prev_debt`, `debt_carried_to`, `room_members`, cột ảnh tenant, `move_out_date`) + migrate payments + test
- [x] 3.2 Xóa cascade các bảng mới
- [x] 3.3 Thu–Chi: model/repo/màn hình + báo cáo lợi nhuận + đối chiếu kWh/m³ — `Expense`/`ExpenseRepository`, `ExpensesScreen`/`ExpenseFormScreen` (mở từ nút "Chi phí" ở Báo cáo), thẻ "Thu – Chi" + "Đối chiếu điện/nước" (cảnh báo hao hụt >10%), quét biên lai AI (công tắc thứ 4, mặc định TẮT)
- [x] 3.4 Gia hạn HĐ nhanh
- [x] 3.5 Quyết toán trả phòng (`CheckoutScreen`) + ảnh phiếu — transaction `CheckoutRepository.settle`, payment method `deposit` ("Trừ tiền cọc", tính vào Thực thu), phiếu xuất ảnh PNG; nút "Đánh dấu đã trả phòng" cũ giữ nguyên
- [x] 3.6 Lịch sử khách thuê
- [x] 3.7 Thu từng phần / công nợ / kết chuyển + test không đếm nợ 2 lần
- [x] 3.8 Người ở cùng & ảnh giấy tờ — `RoomMember`/repo, section trong TenantForm + RoomDetail, ảnh CCCD/HĐ lưu `media/docs/` (cạnh dài 1600), xóa khách/phòng dọn file
- [x] **R** Phase 3A — reviewer duyệt 2026-12-01: đã sửa QR vẫn hiện cho HĐ đã thu đủ/đã kết chuyển (nguy cơ khách trả 2 lần) + HĐ tổng 0 kẹt "Chưa thu" (4 test, tổng 118). Còn 3B: 3.3, 3.5, 3.8.
- [x] **R** Phase 3B — reviewer duyệt 2026-12-01: quyết toán trong 1 transaction, tính lại từ DB, trừ cọc HĐ cũ trước, chặn HĐ trùng tháng; 244 test xanh. Chưa kiểm tay UI/chia sẻ phiếu/quét biên lai AI.

## Phase 4 — Báo cáo nâng cao & tự động hóa (DB v6 → v7)
- [x] 4.1 Migration v7 (`room_assets`, `maintenance_logs`) + cascade + test (dbVersion = 7; migration_v7_test)
- [x] 4.2 Gói: fl_chart 1.3.2 (4A) · excel 4.0.6 (đã dùng, tương thích archive 3.6.1) · flutter_local_notifications 21.0.0 (+ _windows 3.0.0) · timezone 0.11.2 · local_auth 3.0.2 (+ _android 2.3.1, _windows 2.0.2) (4B). Nhắc lịch chỉ bật trên Android (plugin Windows chỉ hẹn 1 lần, không lặp); khóa app dùng local_auth `biometricOnly:false`, Android cần FlutterFragmentActivity + theme AppCompat + USE_BIOMETRIC + desugaring (đã cấu hình)
- [x] 4.3 Xuất Excel + test đọc lại (excel_export_service.dart; nút "Xuất Excel" ở Báo cáo; chưa kiểm tay mở bằng Excel/Google Sheets)
- [x] 4.4 Biểu đồ + tỷ lệ lấp đầy (fl_chart; chưa kiểm tay trên màn nhỏ/Windows)
- [x] 4.5 Tài sản & bảo trì (RoomDetailScreen + đối chiếu ở CheckoutScreen)
- [x] 4.6 Nhắc lịch (quyền Android 13+, inexact) — `notification_service.dart` + `utils/reminder_calc.dart` (hàm thuần) + màn Cài đặt > Nhắc lịch; công tắc tổng mặc định TẮT; chốt số hằng tháng / HĐ hết hạn trước 15 & 7 ngày / quá 30 ngày chưa backup (`last_backup_at`); thêm công tắc Khóa app (`app_lock_gate.dart`, mặc định TẮT, không khóa cứng); chưa kiểm tay trên điện thoại
- [x] 4.7 Trợ lý AI soạn tin + hỏi đáp (Function Calling read-only) — công tắc `ai_feat_message` / `ai_feat_assistant` mặc định TẮT; `message_composer_service.dart` + nút Soạn tin AI (InvoiceDetail, RoomDetail); `utils/contract_template.dart` (bản thảo hợp đồng/biên bản bàn giao, mẫu cố định, không AI); `GeminiClient.generateWithTools` + `assistant_tools.dart` (5 hàm chỉ đọc) + `ai_assistant_screen.dart`; test 68 mới (tổng 341); chạy thật: xem báo cáo
- [x] **R** Phase 4A — reviewer duyệt 2026-12-01: đã sửa lỗi sửa chi phí bảo trì về 0 vẫn giữ khoản chi cũ (sai lợi nhuận) → xóa khoản chi + gỡ liên kết (1 test; tổng 273). Chưa kiểm tay file .xlsx trên Excel/Sheets và biểu đồ trên máy thật.
- [x] **R** Phase 4B — reviewer duyệt 2026-12-02: mọi tính năng mới mặc định tắt, tắt thì không gọi plugin; trợ lý AI chạy thật đúng 4/4 câu; 341 test xanh. Hạn chế đã biết: khi BẬT khóa app, nội dung có thể lóe 1 khung hình lúc mở app trước màn khóa. Chưa kiểm tay trên điện thoại (thông báo, khóa app, splash sau khi đổi theme AppCompat).
