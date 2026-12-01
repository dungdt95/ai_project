# IMPLEMENTATION PLAN — Nâng Cấp App Quản Lý Nhà Trọ (v2)

> **Căn cứ:** `FEATURE_PROPOSAL.md` · **Quy tắc bắt buộc:** `CLAUDE.md` · **Checklist:** `IMPLEMENTATION_CHECKLIST.md`
> **Kiến trúc hiện tại:** Flutter (Android + Windows), SQLite local (`sqflite` / `sqflite_common_ffi`, DB v2), `Provider` (`AppState`), đa địa điểm (`locations`).
> **Nguyên tắc:** Chia Phase độc lập; mỗi Phase build được, `flutter analyze` sạch lỗi, test xanh, **migration không mất dữ liệu** và **Backup/Restore `.zip` tương thích**.

### Thay đổi so với bản v1 (review 2026-12-01)
| # | Bản v1 | Bản v2 | Lý do |
|---|--------|--------|-------|
| 1 | Bắt đầu ngay Phase 1 | Thêm **Phase 0** (toolchain + test) | Project không resolve được deps trên Flutter 3.47; không có test thật. |
| 2 | Vá 6 lỗi | Vá **8 lỗi** | Thêm lỗi restore DB version mới hơn, `InvoiceDetail` load toàn bảng. |
| 3 | VietQR không nói giới hạn nội dung | Nội dung CK **ASCII không dấu ≤ 25 ký tự**, tự tra BIN theo `bank_name` | Giới hạn trường con EMVCo; mẫu mặc định hiện có dấu. |
| 4 | "Mở SMS/Zalo với nội dung nhắc sẵn" | SMS `sms:?body=` + share sheet | Zalo không có deep link prefill. |
| 5 | `flutter_image_compress`, ML Kit | Gói `image` (pure Dart, chạy isolate); bỏ ML Kit | Không hỗ trợ Windows / chỉ Android. |
| 6 | Lưu đường dẫn ảnh tuyệt đối | Lưu **đường dẫn tương đối** trong thư mục `media/` | Đường dẫn tuyệt đối vỡ khi restore sang máy khác. |
| 7 | AI tự khớp chuyển khoản | AI chỉ trích xuất giao dịch, **khớp bằng code** | Tránh AI bịa kết quả; kiểm thử được. |
| 8 | `paid_amount` = "tổng tiền" khi migrate | Bảng **`payments`** + công thức SQL tính tổng; cột `debt_carried_to` | `total` không lưu trong DB; tránh đếm nợ 2 lần. |
| 9 | Version thư viện cố định (2024) | Thêm bằng `flutter pub add`, ghi version thực tế vào checklist | Version cũ không tương thích Flutter 3.47 / thiếu hỗ trợ Windows. |
| 10 | Không nói quyền riêng tư | Hộp thoại đồng ý khi gửi ảnh CCCD/sao kê lên AI | Dữ liệu cá nhân nhạy cảm (NĐ 13/2023). |

---

## Tổng quan lộ trình & Database Versions

| Phase | Nội dung chính | DB Version | Độ phức tạp |
|-------|---------------|------------|-------------|
| **Phase 0** | Nâng toolchain, dọn analyze, hạ tầng test (DB in-memory + test migration) | giữ `v2` | Thấp |
| **Phase 1** | Vá 8 lỗi + VietQR động + Phụ phí/Giảm trừ + Thu tiền 1 chạm + Lọc/Tìm + Copy text & nhắc nợ | `v2 → v3` | Trung bình |
| **Phase 2** | AI (Gemini BYOK) + Đọc số điện/nước qua ảnh + Quét CCCD + Đối khớp CK | `v3 → v4` (2A); `v5 → v6` (2B: `tenants.birth_date`, `tenants.permanent_address`) | Cao |
| **Phase 3** | Thu–Chi & Lợi nhuận + Quyết toán trả phòng + Gia hạn HĐ + Lịch sử khách + Công nợ/Thu từng phần + Người ở cùng & Ảnh giấy tờ | `v4 → v5` | Cao |
| **Phase 4** | Xuất Excel + Biểu đồ + Tài sản & Bảo trì + Nhắc lịch + Trợ lý AI | `v6 → v7` | Trung bình–Cao |

---

## PHASE 0 — Nền Móng (giữ DB v2)

1. **Toolchain**: `intl` → `^0.20.3` (bắt buộc theo `flutter_localizations`); sửa `CardTheme` → `CardThemeData` ở `lib/config/app_theme.dart`. Không nâng major các gói khác (`share_plus`, `file_picker`, `archive`) trong Phase này trừ khi bắt buộc để build.
2. **Dọn analyze**: 0 `error`, 0 `warning`. Các `info` deprecated (`withOpacity`, `MaterialStateProperty`, `value` của Dropdown) sửa được thì sửa, không bắt buộc.
3. **Hạ tầng test DB**:
   - `DatabaseHelper` thêm hook cho test: `@visibleForTesting static void useDatabaseFactoryForTest(DatabaseFactory f, {String path = inMemoryDatabasePath})` (hoặc tương đương) để test chạy bằng `sqflite_common_ffi` in-memory, không đụng thư mục Documents.
   - Tách `_createSchema`/`_upgradeVxtoVy` thành hàm gọi được từ test (vd `DatabaseHelper.createSchemaForTest`, `upgradeForTest(db, from, to)`), hoặc test qua `openDatabase(version: …)` với factory ffi.
   - Viết test: tạo DB v1 giả lập → mở với v2 → kiểm tra bảng `locations` + cột `rooms.location_id`.
   - Test model: `Invoice.total`, `toMap/fromMap` round-trip.
4. **Nghiệm thu**: `flutter pub get` OK, `flutter analyze` 0 error/warning, `flutter test` xanh, `flutter build windows --debug` (hoặc `apk --debug`) thành công.

---

## PHASE 1 — Vá Lỗi Cốt Lõi & Quick Wins (DB v2 → v3)

### 1.1. Database (`v2 → v3`) — `lib/database/database_helper.dart`
- `dbVersion = 3`; `onUpgrade`: `if (oldVersion < 2) …; if (oldVersion < 3) await _upgradeV2toV3(db);` (chuỗi tuần tự, không `else`).
  ```sql
  ALTER TABLE locations ADD COLUMN bank_bin TEXT;          -- mã BIN Napas, vd 970416 = ACB
  ALTER TABLE invoices  ADD COLUMN extra_fee INTEGER DEFAULT 0;   -- âm = giảm trừ
  ALTER TABLE invoices  ADD COLUMN extra_fee_note TEXT;
  ALTER TABLE invoices  ADD COLUMN notes TEXT;
  ```
- Trong migration: điền `bank_bin` cho location có `bank_name` khớp danh sách ngân hàng (so khớp không phân biệt hoa thường, bỏ dấu).
- `_createSchema` cập nhật tương ứng (cài mới có đủ cột).
- Test: DB v2 có dữ liệu → nâng v3 → dữ liệu cũ nguyên vẹn, `extra_fee = 0`, `bank_bin` ACB = `970416`.

### 1.2. Thư viện
- `qr_flutter` (thêm bằng `flutter pub add qr_flutter`).

### 1.3. Vá 8 lỗi
1. **Đơn giá ghi số hàng loạt** — `meter_reading_screen.dart` `_load()`: dùng `app.currentLocation?.elecPrice / waterPrice`, fallback `AppConstants.default*`. Không đọc `settingsRepo`.
2. **Báo cáo "Tổng hợp"** — `reports_screen.dart`: `_load()` lấy toàn bộ phòng `roomRepo.getAll()` (không lọc location) lưu vào state; `roomMap` từ danh sách đó; hiển thị thêm tên địa điểm (từ `app.locations`) cạnh tên phòng trong bảng chi tiết.
3. **Đồng bộ trạng thái phòng** — `tenant_form_screen.dart`: thêm khách mới → `room.status='occupied'`; "Đã trả phòng" → `isCurrent=false` **và** `room.status='vacant'`. Gom logic vào repository/AppState (vd `AppState.checkInTenant`, `AppState.markTenantLeft`) để Phase 3 dùng lại.
4. **Reload khi đổi địa điểm / dữ liệu đổi** — `AppState`:
   - Thêm `int _dataVersion` + getter `dataVersion` + `void notifyDataChanged()` (tăng version, `notifyListeners()`).
   - Tăng version trong `switchLocation`, `loadAll`, `reloadRooms`, và sau **mọi** thao tác tạo/sửa/xóa hóa đơn, đổi trạng thái thu tiền.
   - `HomeScreen`, `InvoicesScreen`, `ReportsScreen`: lưu `_loadedKey = '${locationId}_${dataVersion}'`; trong `didChangeDependencies` (hoặc `build` qua `addPostFrameCallback`) nếu key khác → `_load()`. Không gọi `_load()` trực tiếp trong `build` không có guard (tránh vòng lặp).
5. **`invoiceFooter` trên hóa đơn** — `invoice_detail_screen.dart`: render footer (nếu không rỗng) ở cuối card bên trong `RepaintBoundary` → có trong ảnh PNG.
6. **`paidDate` không xóa được** — `Invoice.copyWith(..., bool clearPaidDate = false)`; `_togglePaid` dùng `clearPaidDate: true` khi bỏ đánh dấu. Unit test.
7. **Restore backup DB version mới hơn** — `backup_service.dart`: trước khi đóng/ghi đè DB, giải nén DB ra file tạm, mở read-only đọc `PRAGMA user_version`; nếu `> DatabaseHelper.dbVersion` → ném `Exception('Bản sao lưu được tạo từ phiên bản app mới hơn, hãy cập nhật app')`, **không** đụng DB hiện tại. Thêm `onDowngrade` không cần thiết.
8. **`InvoiceDetail` load toàn bảng** — thêm `InvoiceRepository.getById(id)`, `TenantRepository.getById(id)`; dùng trong `_load()`. Sau `_togglePaid` gọi `app.notifyDataChanged()`.

### 1.4. Tính năng mới
9. **VietQR động (offline)** — `lib/utils/vietqr_utils.dart` (thuần Dart, không import Flutter):
   - `class BankInfo { shortName, fullName, bin }` + `const kVietBanks = [...]` (VCB 970436, BIDV 970418, VietinBank 970415, Techcombank 970407, MB 970422, ACB 970416, TPBank 970423, VPBank 970432, Agribank 970405, Sacombank 970403, VIB 970441, HDBank 970437, SHB 970443, MSB 970426, OCB 970448).
   - `BankInfo? findBankByName(String? name)` — khớp `shortName` không phân biệt hoa thường/bỏ dấu.
   - `String removeVietnameseDiacritics(String s)` (đ/Đ → d/D).
   - `String sanitizeTransferContent(String s)` — bỏ dấu, chỉ giữ `[A-Za-z0-9 ]`, gộp khoảng trắng, cắt ≤ 25 ký tự.
   - `String buildVietQrPayload({bankBin, accountNumber, required int amount, required String description})` theo EMVCo/Napas:
     - `00`=`01`; `01`=`12` (dynamic); `38` = { `00`=`A000000727`, `01` = { `00`=BIN, `01`=STK }, `02`=`QRIBFTTA` }; `53`=`704`; `54`=amount (số nguyên, bỏ qua nếu ≤ 0); `58`=`VN`; `62` = { `08`=description đã sanitize }; `63`=CRC16-CCITT-FALSE (poly 0x1021, init 0xFFFF) tính trên chuỗi kèm `"6304"`, in 4 hex HOA.
     - Mỗi trường: `id(2) + len(2, zero-pad) + value`.
   - Unit test: CRC của `"123456789"` = `29B1`; payload chứa đúng các trường; độ dài trường đúng; description có dấu bị sanitize.
   - Template nội dung CK hỗ trợ `[PHONG]` và `[THANG]` (vd `T12 2026`). `LocationFormScreen`: dropdown ngân hàng (chọn → điền `bankName` + `bankBin`), vẫn cho nhập tay; hint ghi rõ placeholder; cảnh báo nếu nội dung sau sanitize bị cắt.
   - `InvoiceDetailScreen`: nếu có `bankBin` (hoặc tra được từ `bankName`) + `bankAccount` → `QrImageView` động với `inv.total`; có toggle "Dùng ảnh QR tĩnh" khi location có `qrImagePath`. Hiển thị nội dung CK đã sanitize dưới QR.
   - **STK theo từng địa điểm** (người dùng xác nhận 2026-12-01): thông tin thanh toán chỉ lấy từ location của phòng, **không fallback** sang settings/STK mặc định. Location thiếu STK → không hiện QR động, hiện cảnh báo. Logic đặt trong hàm thuần Dart `resolvePaymentInfo(Location?)` có unit test.
   - QR tĩnh cũ (`assets/images/qr.png`) đã giải mã: VietQR tĩnh ACB `970416`, STK `658746`, không số tiền → trùng STK mặc định của nhà 37 Đại Linh.
   - *(Đề xuất, làm sau Phase 1)*: khi người dùng tải ảnh QR tĩnh lên ở `LocationFormScreen`, giải mã ảnh để tự điền BIN + STK và cảnh báo nếu khác STK đã nhập.
10. **Phụ phí / Giảm trừ & Ghi chú** — `Invoice`: `extraFee` (int, có thể âm), `extraFeeNote`, `notes`; `total` cộng `extraFee`. Validate `total >= 0` khi lưu. `InvoiceCreateScreen` (+ chế độ sửa): card "Phụ phí / Giảm trừ" (chọn Cộng/Giảm, số tiền, lý do) + ô ghi chú. `InvoiceDetailScreen` hiển thị dòng phụ phí/giảm trừ + ghi chú. `ReportsScreen`: cơ cấu doanh thu có dòng "Phụ phí/Giảm trừ". `MeterReadingScreen` khi cập nhật HĐ đã có **giữ nguyên** `extraFee/notes` cũ.
11. **Thu tiền 1 chạm & Lọc** —
    - `InvoicesScreen`: chip lọc *Tất cả / Chưa thu / Đã thu / Chưa tạo*; nút tick trên mỗi dòng đổi trạng thái thu (set/xóa `paidDate`), `SnackBar` "Hoàn tác"; gọi `notifyDataChanged()`.
    - `RoomsScreen`: ô tìm theo số phòng/tên khách (không dấu, không phân biệt hoa thường) + chip *Tất cả / Đang thuê / Trống / Sắp hết HĐ* (dùng `Tenant.isExpiring || isExpired`).
12. **Copy text & Nhắc nợ** — `lib/utils/invoice_text_formatter.dart` (thuần Dart): `formatInvoiceText(...)` (tòa nhà, phòng, tháng, từng khoản kèm chỉ số điện/nước, phụ phí, tổng, STK/ngân hàng/chủ TK, nội dung CK, footer) và `formatReminderText(...)`. `InvoiceDetailScreen`: nút "Copy nội dung" (`Clipboard.setData` + SnackBar) và nếu chưa thu: "Nhắc đóng tiền" → bottom sheet: *Gửi SMS* (`sms:<phone>?body=<encoded>`) / *Chia sẻ (Zalo…)* (`Share.share`). Unit test formatter.

### 1.5. Tiêu chí nghiệm thu Phase 1
- [ ] Hai địa điểm khác đơn giá → ghi số hàng loạt tính đúng đơn giá từng nơi.
- [ ] Đổi địa điểm ở tab Phòng → Trang chủ / Hóa đơn / Báo cáo tự cập nhật, không cần Refresh; đánh dấu "Đã thu" ở chi tiết → danh sách & báo cáo cập nhật.
- [ ] Báo cáo Tổng hợp hiển thị đúng tên phòng + địa điểm cho mọi location.
- [ ] Trả phòng → phòng Trống; thêm khách → Đang thuê.
- [ ] Bỏ đánh dấu "Đã thu" → `paid_date` NULL trong DB.
- [ ] Restore file backup có `user_version` lớn hơn → báo lỗi, dữ liệu hiện tại còn nguyên.
- [ ] *(Người dùng tự kiểm)* Quét VietQR bằng app ngân hàng thật → đúng STK, số tiền, nội dung.
- [ ] Phụ phí/giảm trừ, ghi chú, footer hiện trên ảnh PNG và bản copy text.
- [ ] Nâng cấp từ DB v2 có dữ liệu → không mất dữ liệu (có test tự động).

---

## PHASE 2 — AI & Đọc Số Điện/Nước Qua Ảnh (DB v3 → v4)

### 2.1. Database & lưu trữ ảnh
```sql
ALTER TABLE invoices ADD COLUMN elec_image_path TEXT;   -- đường dẫn TƯƠNG ĐỐI, vd media/meters/2026_12/r12_elec.jpg
ALTER TABLE invoices ADD COLUMN water_image_path TEXT;
ALTER TABLE rooms    ADD COLUMN meter_label TEXT;       -- nhãn dán trên công tơ, vd T2-1; migration điền gợi ý theo room_number
```
- `lib/services/media_store.dart`: `Future<String> saveImage(Uint8List bytes, String relDir)` → trả đường dẫn tương đối dưới `<AppDocs>/media/`; `File resolve(String rel)`.
- `BackupService`: thêm thư mục `media/` vào zip (checkbox *"Bao gồm ảnh"*); restore giải nén giữ nguyên cấu trúc → không cần sửa đường dẫn. (Giữ cơ chế cũ cho `qr_image_path`.)

### 2.2. Thư viện & quyền
- `flutter pub add http flutter_secure_storage image_picker image` (ghi version thực tế vào checklist).
- Nén ảnh bằng gói `image` trong `compute()` (cạnh dài 1024px, JPG 80%) — chạy được cả Windows.
- Android: `INTERNET`, `CAMERA`. Windows: `image_picker` chỉ chọn file (không camera) — UI ẩn nút Camera trên desktop.

### 2.3. `lib/services/ai/`
1. `ai_config_service.dart`: API key (secure storage), `modelName` (mặc định: Flash ổn định mới nhất lúc triển khai, cho phép sửa), `enabled`, `privacyConsentAt`; `testConnection()`.
2. `gemini_client.dart`: `generateText`, `generateJsonFromImage(bytes, prompt, responseSchema)` (dùng `responseMimeType: application/json` + `responseSchema`), `generateWithTools` (Phase 4). Timeout 30s, lỗi tiếng Việt (mất mạng, key sai 400/403, quota 429, timeout). Không log API key.
3. `meter_ocr_service.dart`: `readMeter({bytes, MeterType, int? prevReading, double? avgUsage}) → MeterReadResult(reading, confidence, warning, note)`. Kiểm tra hợp lý (`< prev`, `> 2.5× TB`) làm **bằng code**, không tin AI.
4. `id_card_ocr_service.dart`: `readIdCard(bytes) → IdCardResult(fullName, idNumber, dob, address)`; validate số CCCD 12 chữ số bằng code.
5. `bank_reconcile_service.dart`: AI `extractTransactions(bytes) → List<BankTxn(amount, content, time)>`; `matchTransactions(txns, unpaidInvoices)` **thuần Dart**: khớp khi `amount == total` và nội dung chứa mã phòng (đã sanitize) → `MatchSuggestion(invoiceId, txn, confidence, reason)`. Unit test phần khớp.
6. Hàng đợi offline: ảnh chụp lúc mất mạng lưu vào `media/pending/` + bảng/setting danh sách chờ; nút "Quét AI tất cả ảnh chờ".

### 2.4. UI
- `AiSettingsScreen`: bật/tắt, nhập key (ẩn/hiện), hướng dẫn lấy key ở Google AI Studio, model, "Kiểm tra kết nối", **thông báo quyền riêng tư**.
- `MeterReadingScreen`, `InvoiceCreateScreen`: nút Camera/Thư viện cạnh ô *Số mới*; thumbnail; badge xanh/vàng; AI chỉ điền sẵn, người dùng vẫn bấm Lưu.
- `InvoiceDetailScreen`: xem ảnh đồng hồ (tùy chọn kèm khi xuất ảnh).
- `TenantFormScreen`: "Quét CCCD" (hộp thoại đồng ý lần đầu) → điền Họ tên, CCCD, ghi chú ngày sinh/địa chỉ.
- `InvoicesScreen`: "Đối khớp CK (AI)" → dialog gợi ý, người dùng tick xác nhận → đánh dấu đã thu hàng loạt.

### 2.4b. Phạm vi thực tế & dữ liệu mẫu (cập nhật 2026-12-01)
- **Làm trước: đồng hồ điện.** Đã có 10 ảnh thật + đáp án ở `docs/meter_samples/elec_2026_11_ground_truth.json` (công tơ cơ GELEX EMIC CV140, 5 trống đen + 1 trống đỏ). **Đồng hồ nước: PENDING** đến khi có ảnh — code để `MeterType.water` dùng chung luồng nhưng chưa nghiệm thu.
- Prompt phải nêu rõ các yếu tố gây nhiễu thực tế: ô đỏ 1/10, tem kiểm định `25009`/`65713` sát dãy số, Số SX 8 chữ số, chữ số đang lăn (lấy số nhỏ hơn).
- AI trả thêm `roomLabel` đọc từ nhãn giấy dán (T1, T2-1…). **Nhãn không theo quy tắc cố định** (chủ nhà xác nhận T6-2 = phòng 601) → migration v4 thêm `rooms.meter_label TEXT`; giá trị gợi ý ban đầu `T{tầng}-{n}` (phòng `101` → `T1`), chủ nhà sửa được trong `RoomFormScreen`. Khớp nhãn sau chuẩn hóa (bỏ khoảng trắng, viết hoa: `T2 - 2` → `T2-2`). Không khớp → người dùng chọn phòng.
- Thêm script đánh giá `tool/eval_meter_ocr.dart` (không phải unit test, cần API key qua biến môi trường `GEMINI_API_KEY`): chạy bộ ảnh mẫu, in bảng đúng/sai và tỷ lệ. Nguyên mẫu đã chạy được: `docs/meter_samples/prototype/` (**10/10** với `gemini-flash-lite-latest`).
- **Độ sẵn sàng dịch vụ (đo 2026-12-01):** các model Flash đầy đủ bị 503/timeout/429, chỉ bản lite phản hồi. Do đó:
  - Model mặc định `gemini-flash-lite-latest`; **chuỗi dự phòng** cấu hình được (vd `gemini-flash-lite-latest` → `gemini-3.5-flash` → `gemini-3.8-flash`); chuyển model khi gặp 503/429/timeout.
  - Timeout mỗi lần gọi 30s, tối đa 2 lần thử/model, tổng ≤ 90s; hết → đưa ảnh vào hàng đợi "quét sau" với thông báo rõ ràng.
  - Prompt và schema lấy đúng như nguyên mẫu (đã kiểm chứng), đặt trong code dưới dạng hằng số có test snapshot.
- **Chia Phase 2:** **2A** = nền tảng AI + đọc số điện + hàng đợi + lưu ảnh/backup (làm ngay). **2B** = quét CCCD + đối khớp chuyển khoản (làm sau khi 2A được nghiệm thu).

### 2.4c Phạm vi 2B đã chốt (2026-12-01) — Quét CCCD + Đối khớp CK, DB v5 → v6
- **Công tắc riêng từng tính năng AI** (`AiSettingsScreen` > "Tính năng AI", lưu qua `AiConfigService`, hàm thuần `AiFeatureFlags.isVisible`): *Đọc số điện/nước qua ảnh* (mặc định BẬT, giữ hành vi 2A) · *Quét CCCD khi thêm khách* (mặc định TẮT) · *Đối khớp chuyển khoản từ ảnh chụp màn hình* (mặc định TẮT). Nút AI chỉ hiện khi AI tổng bật + có key + công tắc của tính năng bật; ngược lại màn hình y như khi chưa có AI (kể cả nút camera/quét hàng loạt/quét ảnh chờ của 2A).
- **DB v6** (không sửa migration v5): `tenants.birth_date TEXT`, `tenants.permanent_address TEXT` (tùy chọn). *(Phase 4 dời thành v6 → v7.)*
- **Quét CCCD** (`id_card_ocr_service`): chỉ mặt trước; số CCCD 12 chữ số (CMND 9 số cảnh báo nhẹ), ngày sinh `dd/MM/yyyy` hợp lệ, họ tên không rỗng — kiểm tra bằng code. Hộp thoại bắt buộc tick *"Khách thuê đã đồng ý cho chụp và xử lý ảnh CCCD"* + cảnh báo gửi Google Gemini; chỉ điền sẵn form, **không lưu ảnh**.
- **Đối khớp CK** (`bank_reconcile_service`): AI chỉ trích xuất giao dịch tiền VÀO từ ảnh chụp màn hình; khớp thuần Dart: mã phòng (token riêng) + đúng số tiền → *strong*; mã phòng + thiếu → *partial*; mã phòng + dư → *review*; không mã phòng + đúng số tiền của duy nhất 1 HĐ → *amountOnly*; còn lại không gợi ý. Mỗi giao dịch ≤ 1 HĐ, mỗi HĐ ≤ 1 giao dịch. Chỉ strong/partial tick sẵn; chỉ ghi `payments` (transfer, note "Đối khớp CK: …") sau khi người dùng bấm xác nhận. Không có hàng đợi offline cho 2 tính năng này.

### 2.5. Nghiệm thu Phase 2
- [ ] Bộ 10 ảnh công tơ điện mẫu: đọc đúng ≥ 9/10 (dùng `tool/eval_meter_ocr.dart`); ảnh sai phải có cảnh báo vàng hoặc lệch dễ nhận ra. *(Nước: pending ảnh.)*
- [ ] Tắt mạng vẫn chụp/lưu; có mạng quét hàng loạt thành công.
- [ ] Quét CCCD điền đúng Họ tên & số CCCD.
- [ ] Đối khớp CK: unit test thuật toán khớp xanh; thử với ảnh thật gợi ý đúng.
- [ ] Backup có ảnh → restore máy khác ảnh vẫn hiển thị.
- [ ] Release APK gọi được Gemini (quyền INTERNET/CAMERA).

---

## PHASE 3 — Nghiệp Vụ Chuyên Sâu (DB v4 → v5)

### 3.1. Database
```sql
CREATE TABLE IF NOT EXISTS expenses (
  id INTEGER PRIMARY KEY AUTOINCREMENT, location_id INTEGER NOT NULL,
  month INTEGER NOT NULL, year INTEGER NOT NULL,
  category TEXT NOT NULL,   -- electric_total | water_total | internet | repair | rent_cost | other
  title TEXT NOT NULL, amount INTEGER NOT NULL, meter_used INTEGER,
  expense_date TEXT, receipt_image_path TEXT, notes TEXT, created_at TEXT);

-- Thu nhiều lần: bảng payments là nguồn sự thật
CREATE TABLE IF NOT EXISTS payments (
  id INTEGER PRIMARY KEY AUTOINCREMENT, invoice_id INTEGER NOT NULL,
  amount INTEGER NOT NULL, paid_at TEXT NOT NULL,
  method TEXT DEFAULT 'transfer',  -- transfer | cash
  note TEXT, FOREIGN KEY (invoice_id) REFERENCES invoices(id));

ALTER TABLE invoices ADD COLUMN prev_debt INTEGER DEFAULT 0;
ALTER TABLE invoices ADD COLUMN debt_carried_to INTEGER;   -- id HĐ đã nhận kết chuyển nợ; khác NULL = HĐ này đã "đóng"

-- Migrate: mỗi HĐ is_paid=1 → 1 payment bằng tổng tiền (tính lại bằng SQL vì total không lưu)
INSERT INTO payments (invoice_id, amount, paid_at, method)
SELECT id,
  rent_fee + internet_fee + elevator_fee + washing_fee + COALESCE(extra_fee,0)
  + MAX(elec_new - elec_old, 0) * elec_unit_price
  + MAX(water_new - water_old, 0) * water_unit_price,
  COALESCE(paid_date, created_at), 'transfer'
FROM invoices WHERE is_paid = 1;

CREATE TABLE IF NOT EXISTS room_members (
  id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id INTEGER NOT NULL,
  full_name TEXT NOT NULL, phone TEXT, id_card TEXT,
  id_front_path TEXT, id_back_path TEXT, notes TEXT,
  FOREIGN KEY (tenant_id) REFERENCES tenants(id));

ALTER TABLE tenants ADD COLUMN id_front_path TEXT;
ALTER TABLE tenants ADD COLUMN id_back_path TEXT;
ALTER TABLE tenants ADD COLUMN contract_image_path TEXT;
ALTER TABLE tenants ADD COLUMN move_out_date TEXT;
```
- Quy tắc: `amountDue = total + prevDebt`; `paidAmount = SUM(payments)`; `is_paid` vẫn được cập nhật = `paidAmount >= amountDue` (tương thích code/báo cáo cũ). HĐ có `debt_carried_to != NULL` không tính vào "còn nợ".
- Báo cáo: **Doanh thu** = tổng `total` (không cộng `prevDebt`); **Thực thu** = tổng payments trong tháng; **Còn nợ** = Σ max(0, amountDue − paid) của HĐ chưa kết chuyển.
- Xóa cascade: `RoomRepository.delete` xóa thêm `payments` (qua invoice), `room_members` (qua tenant); `LocationRepository.delete` xóa `expenses` của location (chỉ khi đã không còn phòng).

### 3.2. Công việc
1. **Thu–Chi**: `Expense` model/repo, `ExpensesScreen`, `ExpenseFormScreen` (nút "Quét hóa đơn (AI)" nếu bật AI). Báo cáo: Tổng thu / Tổng chi / Lợi nhuận ròng; thẻ đối chiếu kWh/m³ (Σ tiêu thụ các phòng vs `meter_used`).
2. **Gia hạn HĐ nhanh**: từ cảnh báo `HomeScreen` và thẻ khách `RoomDetailScreen` → +6 / +12 tháng / chọn ngày.
3. **Quyết toán trả phòng (`CheckoutScreen`)**: ngày trả, chỉ số cuối, tiền phòng lẻ ngày gợi ý `baseRent * soNgay / soNgayCuaThang` (làm tròn nghìn), khấu trừ hư hỏng, nợ cũ → so với cọc → *Hoàn khách* / *Khách đóng thêm*. Tạo **hóa đơn cuối** (để có trong báo cáo), xuất ảnh phiếu, `markTenantLeft` (Phase 1) + `move_out_date`. Tiền cọc là khoản giữ hộ, **không** tính vào doanh thu.
4. **Lịch sử khách thuê**: section trong `RoomDetailScreen` (`tenantRepo.getByRoom`, khách `isCurrent=false`).
5. **Thu từng phần & Công nợ**: dialog ghi nhận thanh toán (mặc định số còn thiếu); trạng thái *Chưa thu / Thu 1 phần / Đã thu / Đã kết chuyển*; tạo HĐ tháng mới → gợi ý cộng nợ HĐ trước → nếu đồng ý: `prev_debt` HĐ mới = phần thiếu, HĐ cũ `debt_carried_to = id mới`. Bỏ chọn tick 1 chạm (Phase 1) → xóa payments của HĐ.
6. **Người ở cùng & Ảnh giấy tờ**: quản lý `room_members`, ảnh CCCD/hợp đồng (qua `media_store`, đường dẫn tương đối).

### 3.3. Nghiệm thu Phase 3
- [ ] Chi phí điện/nước tổng + sửa chữa → báo cáo đúng lợi nhuận ròng và chênh lệch kWh/m³.
- [ ] Quyết toán → đúng số hoàn cọc, có ảnh phiếu, phòng Trống, khách vào Lịch sử.
- [ ] Tháng N thiếu 500.000đ → "Thu 1 phần"; tháng N+1 gợi ý nợ cũ 500.000đ; sau kết chuyển, tổng "Còn nợ" vẫn là 500.000đ (không nhân đôi). Có unit test.
- [ ] Migrate v4→v5: HĐ đã thu cũ có đúng 1 payment bằng tổng tiền. Có unit test.

---

## PHASE 4 — Báo Cáo Nâng Cao, Tự Động Hóa & Trợ Lý AI (DB v6 → v7)

### 4.1. Database
```sql
CREATE TABLE IF NOT EXISTS room_assets (
  id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER NOT NULL, name TEXT NOT NULL,
  quantity INTEGER DEFAULT 1, condition TEXT DEFAULT 'good', notes TEXT,
  FOREIGN KEY (room_id) REFERENCES rooms(id));
CREATE TABLE IF NOT EXISTS maintenance_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER NOT NULL, title TEXT NOT NULL,
  description TEXT, status TEXT DEFAULT 'open', cost INTEGER DEFAULT 0,
  reported_at TEXT, resolved_at TEXT, expense_id INTEGER,
  FOREIGN KEY (room_id) REFERENCES rooms(id));
```
- `RoomRepository.delete` xóa thêm `room_assets`, `maintenance_logs`.

### 4.2. Thư viện (thêm bằng `flutter pub add`, ghi version thực tế)
- `fl_chart`; `flutter_local_notifications` + `timezone` (chọn version hỗ trợ Windows nếu cần, nếu không thì chỉ bật trên Android); `local_auth` (tùy chọn). `excel` đã có — kiểm tra tương thích trước khi dùng.
- Android 13+: xin quyền `POST_NOTIFICATIONS` lúc bật nhắc; dùng lịch **inexact** (tránh quyền `SCHEDULE_EXACT_ALARM`).

### 4.3. Công việc
1. **Xuất Excel** — `excel_export_service.dart`: sheet *Tổng hợp*, *Theo địa điểm*, *Chi phí & Lợi nhuận*; tiếng Việt có dấu; share qua `share_plus`. Unit test đọc lại file vừa xuất.
2. **Biểu đồ** — Thu/Chi/Lợi nhuận 6 tháng; tỷ lệ lấp đầy theo địa điểm & toàn hệ thống.
3. **Tài sản & Bảo trì** — trong `RoomDetailScreen`; hoàn thành bảo trì có tùy chọn tạo `expense` (lưu `expense_id`).
4. **Nhắc lịch** — ngày chốt số hàng tháng, HĐ hết hạn trước 15/7 ngày, quá 30 ngày chưa backup (lưu `last_backup_at` trong `settings`).
5. **Trợ lý AI** — soạn tin nhắn theo ngữ cảnh + giọng điệu; bản thảo hợp đồng/biên bản bàn giao; chat hỏi đáp dùng Function Calling với các hàm **read-only** (`getUnpaidInvoices`, `getRoomHistory`, `getMonthlyFinanceSummary`, `getExpiringContracts`, `detectUsageAnomalies`) — không cho AI sinh SQL; chỉ gửi dữ liệu tối thiểu cần thiết.

### 4.4. Nghiệm thu Phase 4
- [ ] File `.xlsx` mở đúng trên Excel / Google Sheets, đúng số liệu, có dấu.
- [ ] Biểu đồ hiển thị tốt trên màn nhỏ và Windows.
- [ ] Trợ lý AI trả lời dựa trên dữ liệu thật (mỗi câu trả lời số liệu đến từ tool call).
- [ ] Backup/Restore DB v7 + ảnh QR + ảnh `media/` trên thiết bị khác giữ nguyên.

---

### 4B. Ghi chú triển khai (lệch/chi tiết so với plan)
- **Nhắc lịch**: chỉ Android (`flutter_local_notifications` 21.0.0; bản Windows chỉ hẹn 1 lần, không lặp). Múi giờ cố định `Asia/Ho_Chi_Minh` (không DST) nên không cần `flutter_timezone`; giờ nhắc tính theo giờ máy rồi đổi sang thời điểm tuyệt đối. Lịch INEXACT (`inexactAllowWhileIdle`), KHÔNG xin `SCHEDULE_EXACT_ALARM`. Chốt số đặt trước 3 kỳ kế tiếp (nhỡ vài tháng không mở app); HĐ nhắc 15 & 7 ngày lúc 9:00; sao lưu: nhắc ở ngày hạn (hoặc 9:00 kế tiếp nếu đã quá hạn) và nhắc lại sau 7 ngày. Chưa từng backup → tính từ lúc bật nhắc (`rem_since`). Đặt lại lịch khi mở app và khi dữ liệu đổi (gộp 3 giây); chỉ khi công tắc tổng BẬT.
- **Khóa app**: `local_auth` 3.x, `biometricOnly:false`; khóa lúc mở app và khi quay lại sau > 1 phút ở nền; lỗi hệ thống (không phải người dùng hủy) → cho vào + tự tắt khóa. Bật phải xác thực thử 1 lần.
- **Hợp đồng/biên bản bàn giao**: mẫu Dart cố định (không AI, không công tắc), chỉ là bản thảo tham khảo.
- **Hỏi đáp AI**: Function Calling REST (`tools.functionDeclarations`), tối đa 5 lượt gọi hàm, sau đó 1 lượt `toolConfig mode NONE` để buộc trả lời; 5 hàm chỉ đọc, kết quả không có SĐT/CCCD; lịch sử chỉ trong bộ nhớ.
- Ngày trễ của hóa đơn (soạn tin) tính từ cuối tháng của hóa đơn vì app chưa có hạn thanh toán riêng.

## Ghi chú triển khai
- **Tương thích ngược**: migration chỉ `ALTER TABLE ADD COLUMN` (có `DEFAULT`) / `CREATE TABLE IF NOT EXISTS` / `INSERT … SELECT`; không xóa bảng/cột đang dùng. Mỗi bước migration có unit test.
- **Chi phí**: Phase 0, 1, 3, 4 (trừ AI) chạy offline 100%. AI dùng key cá nhân (BYOK).
- **Thứ tự**: Phase 0 → Phase 1 → (Phase 2 hoặc Phase 3 tùy ưu tiên; Phase 3 không phụ thuộc AI). Nếu làm Phase 3 trước Phase 2, đổi số version DB cho khớp thứ tự thực tế.
