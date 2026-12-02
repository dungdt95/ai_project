# IMPLEMENTATION PLAN — Cải Tiến App Quản Lý Chi Tiêu

> **Căn cứ:** `FEATURE_PROPOSAL.md` & `AI_INTEGRATION.md`  
> **Kiến trúc hiện tại:** Flutter + Riverpod + SQLite local (DB v2), Android 14 (minSdk 24).  
> **Nguyên tắc triển khai:** Chia 4 Phase độc lập; mỗi Phase giữ tương thích ngược hoàn toàn với DB cũ & `BackupService` JSON.

---

## Tổng quan lộ trình & Database Versions

| Phase | Nội dung chính | DB Version | Độ phức tạp |
|-------|---------------|------------|-------------|
| **Phase 1** | Vá 7 lỗi cốt lõi + Khóa app (`local_auth`) + Tìm kiếm/Lọc + Nhập nhanh + `MonthYearPicker` + Nâng cấp biểu đồ | `v2` (không đổi schema) | Thấp–Trung bình |
| **Phase 2** | Ngân sách chi tiêu (Budgets) + Đa ví/Tài khoản & Thanh toán thẻ tín dụng + Giao dịch định kỳ + Lịch Tài Chính | `v2 → v3` | Cao |
| **Phase 3** | Tính lãi & Tái tục sổ tiết kiệm + Quản lý Nợ 2 chiều (Cho vay / Đi vay) + Nhắc nợ nhanh | `v3 → v4` | Trung bình |
| **Phase 4** | Nhập nhanh Voice + Rule-based parser (offline) + Gemini API BYOK (Quét bill, AI Insights, Hỏi đáp DB) + Xuất Excel/CSV | `v4` (chỉ thêm secure storage / cache tùy chọn) | Cao |

---

## PHASE 1 — Vá 7 Lỗi Cốt Lõi & Quick Wins (DB v2)

### 1.1. Vá 7 lỗi hiện tại
1. **Fix SQL fan-out trong `lib/data/repositories/loan_repository.dart` (L136–145)**:
   - Viết lại `getTotalOutstanding()` dùng subquery gom tổng `loan_payments` theo `loan_id` trước khi `LEFT JOIN` (giống cách `getBorrowerSummary()` đang làm):
     ```sql
     SELECT COALESCE(SUM(l.amount - COALESCE(p_sum.paid, 0)), 0) as outstanding
     FROM loans l
     LEFT JOIN (
       SELECT loan_id, SUM(amount) as paid FROM loan_payments GROUP BY loan_id
     ) p_sum ON l.id = p_sum.loan_id
     WHERE l.status != 'paid'
     ```
2. **Thống nhất công thức "Tổng tài sản" giữa `HomeScreen` và `ReportsScreen`**:
   - Tạo helper dùng chung trong `TransactionRepository`: `getAllTimeBalances(String upToDate)` trả về `{cashBalance, creditOutstanding}` (trong đó `cashBalance = allIncome - allNonCreditExpense`, `creditOutstanding = allCreditExpense`).
   - Cả `HomeScreen` và `ReportsScreen` cùng dùng 1 công thức duy nhất:
     `totalAsset = cashBalance + depositTotal + loanOutstanding - creditOutstanding`.
   - Trên `HomeScreen`, `_SummaryCard` vẫn hiển thị Thu/Chi/Số dư **trong tháng**, còn `_AssetCard` hiển thị Tiền mặt/TK **tích lũy thực tế**.
3. **Đổi key của `transactionsProvider` từ `Map` sang `String`**:
   - File: `lib/features/transactions/presentation/transactions_screen.dart`.
   - Đổi `FutureProvider.family<List<Transaction>, String>` với key `"$type|$startDate|$endDate|$search|$categoryId|$paymentMethod"`.
   - Thêm `transactionsRefreshProvider = StateProvider<int>((ref) => 0)` để `ref.watch` và invalidate gọn gàng.
4. **Refresh toàn bộ app sau Restore backup**:
   - Tạo helper `invalidateAllDataProviders(WidgetRef ref)` (hoặc `appRefreshProvider` dùng chung) để gọi sau `BackupService.importBackup()` trong `SettingsScreen` → cập nhật ngay lập tức tất cả 6 tab.
5. **Thêm nút xóa lần trả nợ trong `LoanDetailScreen`**:
   - File: `lib/features/loans/presentation/loan_detail_screen.dart` (`_PaymentTile`).
   - Thêm `IconButton(Icons.delete_outline)` kèm `showConfirmDialog` → gọi `LoanRepository().deletePayment(payment.id!, loan.id!)` → `onDeleted()`.
6. **Đồng bộ Notification khi xóa/tất toán sổ & đổi số ngày nhắc**:
   - `DepositsScreen`: khi tất toán hoặc xóa sổ → gọi `await NotificationService.cancel(deposit.id!)`.
   - `SettingsScreen`: khi đổi `due_reminder_days` → load toàn bộ sổ `active` từ `DepositRepository` và reschedule lại thông báo.
   - `AddDepositScreen`: sửa công thức `termMonths` chuẩn theo năm/tháng (`(due.year - start.year) * 12 + (due.month - start.month)`).
7. **Sửa `_RecentTxTile` trên `HomeScreen`**:
   - Dùng `iconFromString(tx.category?.icon)` thay cho `Icons.category`.
   - Thêm `onTap` mở `AddTransactionScreen(transaction: tx)` và refresh sau khi sửa.

### 1.2. Tính năng mới Phase 1
8. **Khóa ứng dụng bằng Vân tay / FaceID / PIN (`local_auth`)**:
   - Tạo `lib/services/auth_service.dart` bọc `LocalAuthentication`.
   - Tạo `lib/core/widgets/app_lock_gate.dart` bọc `MainShell` trong `app.dart`: lắng nghe `AppLifecycleState` (khóa lại khi app vào background quá 30 giây nếu bật).
   - Thêm switch **"Khóa ứng dụng (Vân tay / PIN)"** trong `SettingsScreen` (lưu `pin_enabled` vào `settings`).
9. **Tìm kiếm & Lọc giao dịch (`TransactionsScreen`)**:
   - Thêm nút Search trên AppBar (mở thanh tìm kiếm theo `note` / tên danh mục) và nút Filter (BottomSheet lọc theo Danh mục, Phương thức thanh toán, Khoảng số tiền).
   - Cập nhật `TransactionRepository.getAll()` hỗ trợ thêm tham số `keyword`, `paymentMethod`, `minAmount`, `maxAmount`.
10. **Nhập nhanh & `MonthYearPicker` dùng chung**:
    - Di chuyển `MonthYearPicker` vào `lib/core/widgets/month_year_picker.dart` và dùng cho cả `TransactionsScreen`, `ReportsScreen` và `CalendarScreen`.
    - `AddTransactionScreen`: thêm hàng chip gợi ý nhanh (`50k`, `100k`, `200k`, `500k`, `1tr`) và nút máy tính mini (`+`, `-`, `×`, `÷`) ngay dưới ô Số tiền.
11. **Nâng cấp `BarChart` ở `ReportsScreen`**:
    - Thêm `BarTouchData` hiển thị tooltip số tiền Thu/Chi chính xác khi chạm vào cột.
    - Bật `leftTitles` với định dạng rút gọn (`0`, `5tr`, `10tr`, `20tr`).

### 1.3. Tiêu chí nghiệm thu Phase 1
- [ ] Tạo 1 khoản vay 10tr, ghi nhận 2 lần trả (2tr + 3tr) → `HomeScreen`, `LoansScreen`, `ReportsScreen` đều hiển thị còn nợ đúng **5.000.000 đ**.
- [ ] Tổng tài sản trên `HomeScreen` và `ReportsScreen` khớp nhau tuyệt đối.
- [ ] Restore file JSON backup → dữ liệu cả 6 tab cập nhật ngay không cần restart app.
- [ ] Bật khóa vân tay/PIN → thoát app vào lại yêu cầu xác thực thành công.

---

## PHASE 2 — Ngân Sách, Đa Ví, Định Kỳ & Lịch Tài Chính (DB v2 → v3)

### 2.1. Thay đổi Database (`v2 → v3`)
**File:** `lib/data/database/app_database.dart`
- Nâng `dbVersion = 3`, thêm `_upgradeV2toV3(Database db)`:
  ```sql
  -- 1. Ngân sách chi tiêu theo tháng (category_id NULL = ngân sách tổng tháng)
  CREATE TABLE budgets (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    category_id INTEGER,
    month       INTEGER NOT NULL,
    year        INTEGER NOT NULL,
    amount      REAL NOT NULL,
    created_at  TEXT NOT NULL,
    FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE CASCADE
  );
  CREATE UNIQUE INDEX idx_budget_cat_month ON budgets(COALESCE(category_id, -1), month, year);

  -- 2. Đa ví / Tài khoản (Tiền mặt, Ngân hàng, Ví điện tử, Thẻ tín dụng)
  CREATE TABLE wallets (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    name            TEXT NOT NULL,
    type            TEXT NOT NULL, -- 'cash' | 'bank' | 'ewallet' | 'credit'
    initial_balance REAL DEFAULT 0,
    credit_limit    REAL DEFAULT 0,
    statement_day   INTEGER,       -- ngày chốt sao kê thẻ tín dụng (1..28)
    icon            TEXT,
    color           TEXT,
    is_default      INTEGER DEFAULT 0
  );

  -- Gắn wallet_id và target_wallet_id (cho chuyển khoản nội bộ / trả nợ thẻ) vào transactions
  ALTER TABLE transactions ADD COLUMN wallet_id INTEGER REFERENCES wallets(id);
  ALTER TABLE transactions ADD COLUMN target_wallet_id INTEGER REFERENCES wallets(id);

  -- 3. Giao dịch định kỳ
  CREATE TABLE recurring_transactions (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    type           TEXT NOT NULL,     -- 'expense' | 'income'
    amount         REAL NOT NULL,
    category_id    INTEGER NOT NULL,
    wallet_id      INTEGER,
    payment_method TEXT,
    frequency      TEXT NOT NULL,     -- 'monthly' | 'weekly'
    day_of_period  INTEGER NOT NULL,  -- 1..28 (tháng) hoặc 1..7 (tuần)
    note           TEXT,
    is_active      INTEGER DEFAULT 1,
    last_run_date  TEXT,
    FOREIGN KEY (category_id) REFERENCES categories(id)
  );
  ```
- **Migration dữ liệu cũ an toàn**:
  - Seed 3 ví mặc định tương ứng 3 `payment_method` cũ: *Tiền mặt* (`cash`), *Tài khoản ngân hàng* (`bank`), *Thẻ tín dụng* (`credit`).
  - Tự động map `wallet_id` cho toàn bộ `transactions` cũ dựa theo `payment_method` hiện có.
- Cập nhật `BackupService`: bổ sung `budgets`, `wallets`, `recurring_transactions` vào danh sách export/import (vẫn tương thích file backup cũ từ DB v2 bằng `?? []`).

### 2.2. Chi tiết công việc
1. **Ngân sách chi tiêu (`Budgets`)**:
   - Tạo `Budget` model, `BudgetRepository`, `BudgetsScreen` (đặt hạn mức tổng tháng + hạn mức từng danh mục, có nút *"Sao chép từ tháng trước"*).
   - `HomeScreen`: thêm card **Ngân sách tháng này** (thanh tiến độ Xanh/Vàng/Đỏ cho tổng chi và top 3 danh mục sắp vượt).
   - `AddTransactionScreen`: sau khi lưu chi tiêu, nếu vượt 80% hoặc 100% ngân sách danh mục → hiện `SnackBar` cảnh báo.
2. **Đa ví & Thanh toán thẻ tín dụng (`Wallets`)**:
   - Tạo `Wallet` model, `WalletRepository`, `WalletsScreen` (quản lý ví, số dư đầu kỳ, xem số dư hiện tại từng ví).
   - Mở rộng `AddTransactionScreen`: thêm segment thứ 3 **"Chuyển khoản / Trả thẻ"** (`type = 'transfer'`, chọn *Từ ví* → *Đến ví*). Khi chuyển từ TK ngân hàng sang ví Thẻ tín dụng → tự động giảm dư nợ thẻ!
   - Cập nhật `HomeScreen` & `ReportsScreen`: `type = 'transfer'` không tính vào Thu nhập hay Chi tiêu, chỉ thay đổi số dư giữa các ví.
3. **Giao dịch định kỳ (`RecurringTransactions`)**:
   - Tạo `RecurringTransaction` model, `RecurringRepository`, `RecurringScreen` (mở từ `SettingsScreen` hoặc `TransactionsScreen`).
   - Tạo `RecurringService.checkAndPromptDue()`: chạy khi mở app → nếu có khoản đến hạn chưa tạo trong kỳ, hiện banner trên `HomeScreen` để xác nhận tạo 1 chạm (hoặc tự động tạo nếu bật auto).
4. **Lịch Tài Chính (`CalendarScreen`)**:
   - Load thêm tổng Thu/Chi theo ngày trong tháng (`TransactionRepository.getDailyTotals(year, month)`), sổ đáo hạn và khoản vay đến hạn.
   - Hiển thị 2 chấm nhỏ / nhãn rút gọn thu-chi ngay dưới ngày âm lịch; khi chọn 1 ngày, phần danh sách bên dưới chia rõ: *Giao dịch trong ngày*, *Đáo hạn / Hẹn trả*, và *Ghi chú*.

### 2.3. Tiêu chí nghiệm thu Phase 2
- [ ] Upgrade từ DB v2 lên v3 giữ nguyên 100% giao dịch cũ và tự map đúng sang 3 ví mặc định.
- [ ] Quẹt thẻ tín dụng 2tr → dư nợ thẻ tăng 2tr; tạo giao dịch Chuyển tiền 2tr từ TK Ngân hàng sang Thẻ tín dụng → dư nợ về 0đ, tổng Thu/Chi tháng không bị cộng nhầm.
- [ ] Đặt ngân sách Ăn uống 3tr, chi 2.6tr → thanh tiến độ chuyển vàng (86%).
- [ ] Tab Lịch hiển thị chính xác tổng Thu/Chi, ngày đáo hạn sổ và ghi chú của từng ngày.

---

## PHASE 3 — Nâng Cấp Tiền Gửi & Quản Lý Nợ 2 Chiều (DB v3 → v4)

### 3.1. Thay đổi Database (`v3 → v4`)
**File:** `lib/data/database/app_database.dart`
- Nâng `dbVersion = 4`, thêm `_upgradeV3toV4(Database db)`:
  ```sql
  -- Mở rộng bảng loans hỗ trợ 2 chiều: 'lend' (cho vay) | 'borrow' (đi vay)
  ALTER TABLE loans ADD COLUMN direction TEXT NOT NULL DEFAULT 'lend';

  -- Lưu thông tin lãi thực nhận khi tất toán sổ tiết kiệm
  ALTER TABLE bank_deposits ADD COLUMN closed_date TEXT;
  ALTER TABLE bank_deposits ADD COLUMN actual_interest REAL;
  ```
- Cập nhật `BackupService` tương ứng.

### 3.2. Chi tiết công việc
1. **Tiền gửi ngân hàng thông minh**:
   - Thêm getter `estimatedInterest` (`amount * (interestRate / 100) * days / 365`) và `estimatedMaturityTotal` vào `BankDeposit` model.
   - Hiển thị lãi dự kiến ngay trên `AddDepositScreen` (realtime khi nhập gốc/lãi suất/ngày) và trên `_DepositCard`.
   - Nâng cấp dialog **Tất toán** (`DepositsScreen`):
     - Cho nhập số tiền lãi thực nhận (gợi ý sẵn `estimatedInterest`).
     - Checkbox **"Tự động ghi nhận tiền lãi vào Thu nhập (Đầu tư)"** (chọn ví nhận tiền).
     - Nút **"Tất toán & Tái tục sổ mới"**: đóng sổ cũ và mở nhanh `AddDepositScreen` điền sẵn ngân hàng, ngày bắt đầu mới, số tiền gốc (hoặc gốc + lãi).
2. **Quản lý Nợ 2 chiều (Cho vay & Đi vay)**:
   - Cập nhật `LoansScreen` có `TabBar` 2 tab: **Cho vay** (`direction = 'lend'`) và **Đi vay** (`direction = 'borrow'`).
   - Cập nhật `HomeScreen` & `ReportsScreen`: Tổng tài sản ròng = `Tiền mặt/TK + Tiền gửi + Đang cho vay - Đang đi vay - Dư nợ thẻ tín dụng`.
   - Thêm `url_launcher: ^6.3.0` vào `pubspec.yaml` để bấm **Gọi điện / Nhắn tin nhắc nợ** trực tiếp từ `BorrowerLoansScreen` & `LoanDetailScreen` (khi người vay có SĐT).
   - Hiển thị tiền lãi ước tính trên `LoanDetailScreen` nếu `interestRate > 0`.

### 3.3. Tiêu chí nghiệm thu Phase 3
- [ ] Thêm sổ 100tr, lãi 6%/năm, kỳ hạn 6 tháng → hiển thị đúng lãi dự kiến (~3tr).
- [ ] Tất toán sổ có tick ghi nhận lãi → tự sinh 1 giao dịch Thu nhập và hủy notification cũ của sổ.
- [ ] Thêm khoản **Đi vay** 5tr → hiển thị đúng ở tab Đi vay và trừ 5tr vào Tổng tài sản ròng.

---

## PHASE 4 — Tích Hợp AI (Hybrid + BYOK) & Xuất Excel (DB v4)

### 4.1. Thư viện & Quyền hệ thống
- **`pubspec.yaml`**:
  - `speech_to_text: ^7.0.0` — nhập giao dịch bằng giọng nói tiếng Việt.
  - `http: ^1.2.2` — gọi trực tiếp Gemini REST API (`gemini-2.5-flash`).
  - `flutter_secure_storage: ^9.2.2` — lưu Gemini API Key an toàn trên Android Keystore.
  - `image_picker: ^1.1.2` + `flutter_image_compress: ^2.3.0` — chụp/chọn & nén ảnh hóa đơn.
  - `excel: ^4.0.2` — xuất báo cáo `.xlsx`.
- **`android/app/src/main/AndroidManifest.xml`**:
  - Thêm `RECORD_AUDIO`, `CAMERA`, `INTERNET`.

### 4.2. Chi tiết công việc
1. **Nhập giao dịch siêu tốc Offline (Voice + Rule-based Parser)**:
   - Tạo `lib/services/parser/`:
     - `amount_extractor.dart`: parse `"50k"`, `"1tr5"`, `"250.000đ"`, `"năm chục nghìn"`.
     - `date_extractor.dart`: parse `"hôm nay"`, `"hôm qua"`, `"trưa nay"`, `"ngày 15"`.
     - `category_matcher.dart`: match từ khóa tiếng Việt với danh mục hiện có trong SQLite.
     - `rule_transaction_parser.dart`: kết hợp 3 bộ tách trên, chạy <100ms, 100% offline.
   - Tạo `QuickInputBottomSheet` (mở bằng nút Mic/Chat cạnh FAB trên `TransactionsScreen` & `HomeScreen`): cho gõ hoặc nói tự nhiên → preview kết quả → mở `AddTransactionScreen` đã điền sẵn hoặc lưu 1 chạm.
2. **Tích hợp Gemini API (BYOK — Opt-in trong Cài đặt)**:
   - Tạo `lib/services/ai/`:
     - `ai_config_service.dart` + `AiSettingsScreen` (lưu API key bằng `flutter_secure_storage`, chọn model `gemini-2.5-flash`, test kết nối).
     - `gemini_client.dart`: gọi `generateContent` hỗ trợ Structured JSON, Vision và Function Calling.
   - **3 tính năng AI trọng tâm**:
     1. **Fallback Parser & Quét hóa đơn (OCR Vision)**:
        - Khi rule-based parser không chắc chắn (câu phức tạp) → tự động fallback sang Gemini nếu đã bật AI.
        - Nút **Camera (Quét bill)** ở `TransactionsScreen` & `AddTransactionScreen`: chụp hóa đơn siêu thị/nhà hàng hoặc ảnh biến động số dư → tự trích xuất số tiền, ngày, danh mục, danh sách món vào ghi chú.
     2. **Card "Phân tích AI" trong `ReportsScreen`**:
        - Gửi số liệu tổng hợp tháng (đã ẩn danh, chỉ gửi tên danh mục & tổng tiền theo tháng) → nhận 3–5 gạch đầu dòng nhận xét xu hướng, danh mục tăng bất thường và gợi ý hạn mức ngân sách.
     3. **Trợ lý hỏi đáp chi tiêu (`AiAssistantScreen`)**:
        - Chat tiếng Việt dùng **Gemini Function Calling** nối vào các hàm đọc DB an toàn (`getSummary`, `getCategoryTotals`, `getBudgetsStatus`, `getUpcomingDeposits`, `getLoansSummary`).
3. **Xuất dữ liệu Excel (`.xlsx`) / CSV**:
   - Tạo `lib/services/export_service.dart`: xuất file `.xlsx` gồm các sheet *Giao dịch*, *Tổng hợp danh mục*, *Tiền gửi*, *Cho vay / Đi vay* → chia sẻ qua `share_plus`.
   - Thêm nút **"Xuất Excel"** ở `ReportsScreen` và `SettingsScreen`.

### 4.3. Tiêu chí nghiệm thu Phase 4
- [ ] Tắt mạng hoàn toàn, gõ/nói `"ăn phở 55k hôm qua"` → tự điền đúng `55.000đ`, danh mục `Ăn uống`, ngày hôm qua.
- [ ] Bật Gemini API key, chụp ảnh 1 hóa đơn mua hàng → tự điền đúng tổng tiền, ngày và danh mục gợi ý.
- [ ] Bấm **"Phân tích AI"** ở Báo cáo → trả về nhận xét khớp đúng số liệu thực tế trong SQLite.
- [ ] Xuất file `.xlsx` mở bình thường trên Excel / Google Sheets, không lỗi font tiếng Việt.

---

## Ghi chú triển khai
- **Ưu tiên khuyến nghị:** Làm gọn **Phase 1** trước (không cần đổi DB schema, rủi ro thấp nhất, sửa dứt điểm các lỗi tính sai tiền ở Cho vay & Tổng tài sản), rồi lần lượt sang **Phase 2 → 3 → 4**.
