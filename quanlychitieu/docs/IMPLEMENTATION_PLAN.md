# IMPLEMENTATION PLAN v2 — Nâng cấp App Quản Lý Chi Tiêu

> **Căn cứ:** `FEATURE_PROPOSAL.md`, `../AI_INTEGRATION.md`, khảo sát code ngày 2026-12-02.
> **Kiến trúc:** Flutter 3.47 + Riverpod 2 + sqflite (DB v2), Android (minSdk 24, compileSdk 34).
> **Nhánh:** `feature/quanlychitieu-upgrade` — worktree `D:\workspace\ai_project_qlct_wt`.
> Đọc kèm: `DEV_RULES.md` (quy tắc bắt buộc), `CHECKLIST.md` (nghiệm thu).

---

## 0. Thay đổi so với plan v1 (lý do)

| # | Plan v1 | Plan v2 | Lý do |
|---|---------|---------|-------|
| 1 | Bắt đầu từ Phase 1 | Thêm **Phase 0**: sửa lỗi build + hạ tầng test | `app_themes.dart:55` lỗi biên dịch (`CardTheme` → `CardThemeData`); không có test DB nào |
| 2 | Map ví theo `payment_method` `cash/bank/credit` | `cash` + `NULL` → Tiền mặt, `qr` → TK ngân hàng, `credit` → Thẻ tín dụng | Code thực tế dùng `cash/qr/credit` (`core/utils/payment_method.dart`), giao dịch cũ có thể `NULL` |
| 3 | "Chi tiêu" mỗi màn tính một kiểu | Thống nhất định nghĩa ở §1 (Chi tiêu **gồm** tín dụng) | Home trừ tín dụng, Reports cộng tín dụng → 2 con số khác nhau |
| 4 | Tổng tài sản = tiền mặt + tiền gửi + cho vay − tín dụng | Giữ công thức, **thêm luồng tiền nội bộ** (Phase 3) để mở sổ/cho vay trừ tiền ví | Hiện mở sổ 100tr không trừ tiền mặt → tài sản bị đếm 2 lần |
| 5 | 2 `StateProvider` refresh riêng + key `String` ghép | Một `dataVersionProvider` dùng chung + `TransactionFilter` có `==`/`hashCode` | Các tab trong `IndexedStack` giữ cache cũ; ghép chuỗi bằng `\|` dễ vỡ khi từ khóa chứa `\|` |
| 6 | Restore chỉ refresh provider | Restore: kiểm tra file → nhập → **fixup theo schema** → reschedule thông báo → reload theme | Backup v2 nhập vào DB v3 thiếu `wallet_id`; theme đọc từ bảng `settings` |
| 7 | `termMonths = ngày/30` → sửa công thức | Chọn **kỳ hạn** (1–36 tháng) → tự tính ngày đáo hạn; tùy chỉnh thì dùng `monthsBetween()` | Đúng nghiệp vụ gửi tiết kiệm, có unit test |
| 8 | "Khóa bằng Vân tay / PIN" | Khóa bằng **sinh trắc học hoặc khóa màn hình của máy** (`local_auth`, `biometricOnly: false`). Không có PIN riêng của app | `local_auth` không quản lý PIN riêng; tự lưu PIN là rủi ro bảo mật |
| 9 | Ngân sách theo tháng/năm + "sao chép tháng trước" | Ngân sách **cố định hằng tháng** theo danh mục (áp dụng đến khi sửa) | Đơn giản hơn, đúng thói quen dùng; bỏ được nút sao chép |
| 10 | Ngưỡng 75% (proposal) / 80% (plan) | **80% vàng, ≥ 100% đỏ** ở mọi nơi | Mâu thuẫn |
| 11 | Định kỳ: `last_run_date`, không có cột auto | `next_date`, `auto_create`, `start_date`; ngày 1–31 (kẹp cuối tháng) | Schema v1 không lưu được chế độ tự động; khó tính kỳ bị lỡ |
| 12 | Giao dịch chuyển khoản không có danh mục | Seed danh mục hệ thống `type='transfer'` (ẩn khỏi màn danh mục) | `transactions.category_id` là `NOT NULL` |
| 13 | Thiếu | Lỗi bổ sung: xóa danh mục đang dùng → crash FK; thông báo bắn 00:00; ID thông báo vay `id+10000` dễ đụng | Phát hiện khi khảo sát |
| 14 | Voice "100% offline" | Parser offline; nhận giọng nói phụ thuộc bộ nhận dạng `vi-VN` của máy (có thể cần mạng) | `speech_to_text` dùng recognizer hệ thống |
| 15 | `flutter_image_compress` | Bỏ; dùng `image_picker(maxWidth, imageQuality)` | Bớt 1 dependency native |
| 16 | `url_launcher` không ghi chú | Thêm `<queries>` cho `tel`/`sms` trong Manifest | Android 11+ bắt buộc |

---

## 1. Định nghĩa số liệu dùng chung (bắt buộc mọi màn hình)

Mọi tính toán tài chính tổng hợp đi qua **một chỗ**: `lib/data/repositories/finance_summary_repository.dart` (Phase 1) — UI không tự cộng trừ.

| Thuật ngữ | Công thức |
|-----------|-----------|
| Thu nhập (kỳ) | Σ `income` trong kỳ |
| Chi tiêu (kỳ) | Σ `expense` trong kỳ, **gồm cả** chi bằng thẻ tín dụng. Hiển thị phụ "trong đó tín dụng: X" |
| Chênh lệch (kỳ) | Thu nhập − Chi tiêu |
| `transfer` | **Không** bao giờ tính vào Thu nhập / Chi tiêu / Ngân sách / biểu đồ |
| Tiền mặt/TK (tích lũy) | Phase 1: Σ`income` − Σ`expense` không phải tín dụng (toàn thời gian, đến hôm nay). Phase 2+: Σ số dư các ví không phải `credit` |
| Dư nợ tín dụng | Phase 1: Σ `expense` tín dụng toàn thời gian. Phase 2+: −(Σ số dư ví `credit`) |
| Tiền gửi | Σ gốc sổ `active` |
| Đang cho vay | Σ max(gốc − đã trả, 0) các khoản `lend` chưa `paid` |
| Đang đi vay (Phase 3) | tương tự với `borrow` |
| **Tổng tài sản ròng** | Tiền mặt/TK + Tiền gửi + Đang cho vay − Dư nợ tín dụng − Đang đi vay |

Giới hạn đã biết của Phase 1: dư nợ tín dụng chỉ tăng (chưa có "trả thẻ") — Phase 2 giải quyết bằng giao dịch chuyển tiền.

---

## PHASE 0 — Ổn định build & hạ tầng test (DB v2)

1. Sửa lỗi biên dịch `lib/core/theme/app_themes.dart` (`CardTheme` → `CardThemeData`), dọn toàn bộ **warning** hiện có (`unused_result` của `ref.refresh`, `unnecessary_cast`, `unused_import`).
2. Xóa `android/app/src/main/kotlin/com/quanlychitieu/quanlychitieu/MainActivity.kt` (trùng, không dùng; Manifest dùng `com.quanlychitieu.app.MainActivity` = `FlutterFragmentActivity`, cần cho `local_auth`).
3. Tách schema/migration khỏi `AppDatabase` thành hàm thuần nhận `Database`: `lib/data/database/schema.dart` (`onCreate`, `onUpgrade`, seed) để test được.
4. `AppDatabase`: thêm `@visibleForTesting static void useDatabaseForTest(Database db)` (hoặc inject `DatabaseFactory` + path) để test dùng DB in-memory.
5. `dev_dependencies`: `sqflite_common_ffi`. Tạo `test/helpers/test_db.dart` mở DB in-memory đã chạy `onCreate`, bật `PRAGMA foreign_keys = ON`.
6. Xóa test placeholder; thêm test: tạo DB v2 thành công, seed đủ danh mục/ngân hàng/settings.

## PHASE 1 — Vá lỗi & Quick wins (DB v2, không đổi schema)

### 1A. Vá lỗi
1. **SQL fan-out** `LoanRepository.getTotalOutstanding()`: subquery gom `loan_payments` theo `loan_id`, `SUM(MAX(l.amount - COALESCE(p.paid,0), 0))`, lọc `status != 'paid'`. Test: vay 10tr, trả 2tr + 3tr → 5tr; thêm khoản thứ 2 không trả → cộng đúng.
2. **Thống nhất số liệu**: tạo `FinanceSummaryRepository` theo §1: `periodSummary(start, end)` → `{income, expense, creditExpense}`; `netWorth()` → `{cash, deposits, lent, creditDebt, borrowed(=0), total}` (giao dịch tính đến hết hôm nay). Home & Reports dùng chung. Home: thẻ tháng (Thu / Chi / Chênh lệch + dòng "trong đó tín dụng"); thẻ tài sản dùng `netWorth`. Reports: thẻ tài sản giống hệt Home (tách widget dùng chung `NetWorthCard`). Bar chart & pie tính chi gồm tín dụng (đúng §1).
3. **Refresh toàn app**: `lib/core/providers/data_version_provider.dart`: `dataVersionProvider = StateProvider<int>`, helper `bumpDataVersion(ref)` (nhận được cả `WidgetRef` và `Ref`). **Mọi** FutureProvider đọc DB phải `ref.watch(dataVersionProvider)`; mọi thao tác ghi DB xong gọi `bumpDataVersion`. Bỏ `homeRefreshProvider`, `reportsRefreshProvider` và logic refresh theo tab trong `app.dart`.
4. **`transactionsProvider`**: key là `TransactionFilter` (immutable, `==`/`hashCode`, `copyWith` hỗ trợ đặt về `null`): `type, startDate, endDate, keyword, categoryId, paymentMethod, minAmount, maxAmount`. Unit test equality.
5. **Restore an toàn** (`BackupService`):
   - Export thêm `"schema_version": <dbVersion>` và `"exported_at"`.
   - Import: parse + kiểm tra có `categories` và `transactions` dạng list **trước** khi xóa dữ liệu; `schema_version` > version hiện tại → từ chối với thông báo tiếng Việt. File không có `schema_version` = v2. Toàn bộ xóa + chèn trong 1 DB transaction.
   - Bảng không có trong file → để trống. Cột lạ trong file (không có trong bảng) → bỏ qua (lấy danh sách cột bằng `PRAGMA table_info`).
   - Sau import: `SchemaFixups.afterRestore(db, fromVersion)` (Phase 1: rỗng; Phase 2 thêm map ví) → `ReminderScheduler.rescheduleAll()` → `bumpDataVersion` + `ref.invalidate(themePreferenceProvider)`.
   - Trả về kết quả có kiểu (`RestoreResult` thành công / lỗi + thông điệp) thay vì `String`. Logic kiểm tra + chèn tách khỏi `FilePicker` để unit test được.
6. **Xóa lần trả nợ**: nút xóa trong `_PaymentTile` + `showConfirmDialog` → `deletePayment` → refresh.
7. **Thông báo**: `lib/services/reminder_scheduler.dart`:
   - `rescheduleAll()`: `cancelAll()` rồi lên lịch cho mọi sổ `active` và khoản vay chưa `paid`. Gọi khi: mở app (sau `checkAndMarkOverdue`, không chặn `runApp`), đổi số ngày nhắc, restore.
   - Tất toán / xóa sổ → `cancel(id)`; xóa khoản vay / khoản vay thành `paid` → `cancelLoan(id)`; sửa sổ/khoản vay → cancel rồi schedule lại.
   - Giờ thông báo **08:00** sáng ngày nhắc (không phải 00:00). Giờ nhắc đã qua → không lên lịch.
   - ID: sổ = `id`, khoản vay = `1000000 + id` (hằng số trong `NotificationService`).
8. **Kỳ hạn tiền gửi**: `AddDepositScreen` thêm chọn kỳ hạn (1, 2, 3, 6, 9, 12, 18, 24, 36 tháng, Tùy chỉnh). Chọn kỳ hạn → ngày đáo hạn = `addMonths(start, n)` (kẹp ngày cuối tháng); đổi ngày gửi thì tính lại. Tùy chỉnh → `termMonths = monthsBetween(start, due)`. Khi sửa sổ cũ: nếu `addMonths(start, termMonths) == due` thì chọn sẵn kỳ hạn đó, không thì "Tùy chỉnh". Hai hàm thuần trong `core/utils/date_utils.dart` có unit test (31/1 + 1 tháng = 28/2 hoặc 29/2).
9. **`_RecentTxTile`**: icon/màu theo danh mục (`iconFromString`), kiểu `Transaction` (bỏ `dynamic`), tap → `AddTransactionScreen(transaction: tx)`.
10. **Xóa danh mục đang có giao dịch**: đếm giao dịch; > 0 → báo "Danh mục đang có N giao dịch, không thể xóa" (không crash FK).

### 1B. Tính năng
11. **Khóa ứng dụng** (`local_auth`):
    - `lib/services/auth_service.dart`: `isAvailable()` (`isDeviceSupported`), `authenticate(reason)` với `biometricOnly: false` (cho phép mẫu hình/PIN của **máy**), bắt `PlatformException` → trả false.
    - `lib/core/widgets/app_lock_gate.dart` bọc `MainShell`: khóa khi mở app nguội và khi quay lại sau **≥ 30 giây** ở background. Trong lúc hộp thoại xác thực đang mở → **bỏ qua** sự kiện lifecycle (tránh vòng lặp khóa). Màn khóa có nút "Mở khóa" để thử lại; tự gọi xác thực 1 lần khi hiện.
    - Settings: switch "Khóa ứng dụng"; bật phải xác thực thành công 1 lần; máy không hỗ trợ → switch disabled + giải thích. Giữ key `pin_enabled` (tương thích backup).
    - Kiểm tra theme Android `LaunchTheme/NormalTheme` tương thích `FragmentActivity` + biometric prompt; nếu cần đổi parent sang `Theme.AppCompat...` / `Theme.MaterialComponents...`.
12. **Tìm kiếm & lọc** (`TransactionsScreen`): nút Search (từ khóa trên `note` hoặc tên danh mục, `LIKE ? ESCAPE '\'` có escape `%`/`_`/`\`, debounce 300ms) + nút Filter (BottomSheet: danh mục, phương thức `cash/qr/credit`, khoảng tiền). Khi có từ khóa có chip "Mọi thời gian" để bỏ giới hạn tháng. Hiện chip bộ lọc đang bật + nút xóa lọc. `TransactionRepository.getAll()` nhận `TransactionFilter`.
13. **`MonthYearPicker` dùng chung**: chuyển sang `lib/core/widgets/month_year_picker.dart` (+ hàm `showMonthYearPicker(context, initial)`), dùng cho Transactions, Reports (cả chế độ tháng ở pie chart) và Calendar.
14. **Nhập nhanh số tiền** (`AddTransactionScreen`): chip `20k, 50k, 100k, 200k, 500k, 1tr` (bấm = **đặt** giá trị); hàng phím `+ − × ÷` chèn vào ô số tiền; khi lưu (và khi mất focus) tính biểu thức bằng hàm thuần `evaluateAmountExpression(String) → double?` (hỗ trợ `k`, `tr`, dấu `.` ngăn cách nghìn, ưu tiên nhân chia; chia 0/biểu thức sai/kết quả ≤ 0 → báo lỗi). Unit test.
15. **Biểu đồ cột**: `BarTouchData` tooltip "Thu: … / Chi: …" theo tháng; trục Y nhãn rút gọn qua hàm `formatCompact(double)` (`500k`, `5tr`, `1,2 tỷ`) có unit test.

## PHASE 2 — Ví, Chuyển tiền, Ngân sách, Định kỳ, Lịch tài chính (DB v2 → v3)

### 2.1. Migration `v2 → v3` (`schema.dart`, chạy trong `onUpgrade` — sqflite đã bọc transaction)
```sql
CREATE TABLE wallets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  type TEXT NOT NULL,              -- 'cash' | 'bank' | 'ewallet' | 'credit'
  initial_balance REAL NOT NULL DEFAULT 0,  -- credit: số âm = dư nợ ban đầu
  credit_limit REAL,               -- chỉ cho 'credit'
  statement_day INTEGER,           -- 1..31, chỉ cho 'credit'
  icon TEXT, color TEXT,
  is_default INTEGER NOT NULL DEFAULT 0,    -- ví mặc định khi thêm giao dịch (đúng 1 ví)
  is_archived INTEGER NOT NULL DEFAULT 0,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL
);
ALTER TABLE transactions ADD COLUMN wallet_id INTEGER REFERENCES wallets(id);
ALTER TABLE transactions ADD COLUMN target_wallet_id INTEGER REFERENCES wallets(id);
CREATE INDEX idx_tx_date ON transactions(date);
CREATE INDEX idx_tx_wallet ON transactions(wallet_id);

CREATE TABLE budgets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category_id INTEGER REFERENCES categories(id) ON DELETE CASCADE, -- NULL = tổng chi tháng
  amount REAL NOT NULL,
  updated_at TEXT NOT NULL
);
CREATE UNIQUE INDEX idx_budget_category ON budgets(IFNULL(category_id, -1));

CREATE TABLE recurring_transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL,              -- 'income' | 'expense'
  amount REAL NOT NULL,
  category_id INTEGER NOT NULL REFERENCES categories(id),
  wallet_id INTEGER REFERENCES wallets(id),
  frequency TEXT NOT NULL,         -- 'monthly' | 'weekly'
  day_of_period INTEGER NOT NULL,  -- monthly 1..31 (kẹp cuối tháng) | weekly 1..7 (Thứ 2 = 1)
  start_date TEXT NOT NULL,
  next_date TEXT NOT NULL,         -- lần đến hạn kế tiếp chưa xử lý
  auto_create INTEGER NOT NULL DEFAULT 0,
  is_active INTEGER NOT NULL DEFAULT 1,
  note TEXT,
  created_at TEXT NOT NULL
);
```
Dữ liệu:
- Seed 3 ví: *Tiền mặt* (`cash`, `is_default=1`), *Tài khoản ngân hàng* (`bank`), *Thẻ tín dụng* (`credit`).
- Map giao dịch cũ: `payment_method = 'cash'` hoặc `NULL` (hoặc giá trị lạ) → Tiền mặt; `'qr'` → TK ngân hàng; `'credit'` → Thẻ tín dụng.
- Seed danh mục hệ thống `{'name':'Chuyển tiền','type':'transfer','icon':'swap_horiz','is_default':1}`. Màn danh mục và picker chỉ hiện `income`/`expense`.
- `onCreate` cho cài mới tạo schema mới nhất bằng **cùng** các hàm migration (không lặp SQL).
- `SchemaFixups.afterRestore`: backup không có `wallets` (từ v2) → seed 3 ví + map như trên; thiếu danh mục `transfer` → seed.

### 2.2. Ví & chuyển tiền
- `Wallet` model, `WalletRepository` (`getAll`, `balances()` = 1 query), `WalletsScreen` (thêm/sửa/lưu trữ; không xóa ví đã có giao dịch; đặt mặc định), mở từ Settings và từ thẻ tài sản ở Home.
- Số dư ví = `initial_balance` + Σ income(ví) − Σ expense(ví) − Σ transfer có `wallet_id`=ví + Σ transfer có `target_wallet_id`=ví.
- `AddTransactionScreen`: chọn **ví** thay segment phương thức; vẫn ghi `payment_method` suy ra từ loại ví (`cash`→`cash`, `bank/ewallet`→`qr`, `credit`→`credit`) để tương thích. Thêm loại thứ 3 **Chuyển tiền**: Từ ví → Đến ví (khác nhau, số tiền > 0), danh mục `transfer`. Chuyển từ TK → thẻ tín dụng = trả nợ thẻ.
- `TransactionsScreen` thêm tab **Chuyển tiền**; bộ lọc phương thức → bộ lọc ví.
- `FinanceSummaryRepository.netWorth` chuyển sang tính theo ví (§1). Thẻ tài sản liệt kê từng ví (ví credit hiện dư nợ / hạn mức còn lại).

### 2.3. Ngân sách
- `Budget` model/repo, `BudgetsScreen`: đặt hạn mức tổng tháng + từng danh mục chi.
- Mức dùng = Chi tiêu tháng hiện tại (§1, gồm tín dụng, không gồm transfer). Màu: < 80% xanh, 80–99% vàng, ≥ 100% đỏ — một hàm `budgetLevel(spent, limit)` có test.
- Home: thẻ "Ngân sách tháng này" (tổng + tối đa 3 danh mục có % cao nhất); ẩn nếu chưa đặt ngân sách.
- Lưu chi tiêu xong: nếu **vượt qua** ngưỡng 80% hoặc 100% (trước < ngưỡng, sau ≥ ngưỡng) của danh mục hoặc tổng → SnackBar cảnh báo. Chỉ xét khi giao dịch thuộc tháng hiện tại.

### 2.4. Giao dịch định kỳ
- Model/repo, `RecurringScreen` (từ Settings và menu của TransactionsScreen).
- Hàm thuần `nextOccurrence(DateTime after, frequency, dayOfPeriod)` và `firstOccurrence(start, …)` có test (31 → 28/29/30 theo tháng, tuần).
- `RecurringService.collectDue(today)`: các kỳ `next_date <= today` (tối đa 12 kỳ/mẫu). Mẫu `auto_create=1` → tạo giao dịch (ngày = ngày đến hạn) và đẩy `next_date`. Mẫu thủ công → banner Home "Có N khoản định kỳ đến hạn" → danh sách xác nhận từng kỳ (Tạo / Bỏ qua — cả hai đều đẩy `next_date`). Chạy khi mở app và khi app resume. Tạo giao dịch + đẩy `next_date` trong cùng DB transaction (không tạo trùng).

### 2.5. Lịch tài chính
- `TransactionRepository.getDailyTotals(year, month)` (không gồm transfer), sổ đáo hạn và khoản vay đến hạn trong tháng.
- Ô ngày: nhãn rút gọn thu (xanh) – chi (đỏ) dưới ngày âm; biểu tượng nhỏ khi có đáo hạn. Ngày được chọn: 3 nhóm *Giao dịch*, *Đáo hạn / Hẹn trả*, *Ghi chú*. Ô lịch không bị tràn chữ trên màn 360dp.

## PHASE 3 — Tiền gửi & Nợ 2 chiều (DB v3 → v4)

### 3.1. Migration `v3 → v4`
```sql
ALTER TABLE loans ADD COLUMN direction TEXT NOT NULL DEFAULT 'lend';  -- 'lend' | 'borrow'
ALTER TABLE bank_deposits ADD COLUMN closed_date TEXT;
ALTER TABLE bank_deposits ADD COLUMN actual_interest REAL;
ALTER TABLE transactions ADD COLUMN ref_type TEXT;   -- 'deposit_open'|'deposit_close'|'deposit_interest'|'loan_out'|'loan_in'|'loan_payment'
ALTER TABLE transactions ADD COLUMN ref_id INTEGER;
CREATE INDEX idx_tx_ref ON transactions(ref_type, ref_id);
```
Backup/restore: thêm cột mới; `afterRestore` từ v3 không cần gì thêm (cột có default).

### 3.2. Luồng tiền nội bộ (giải quyết đếm trùng tài sản)
- Mở rộng `transfer`: một phía có thể `NULL` = tiền đi vào/ra **tài sản ngoài ví** (sổ tiết kiệm, khoản vay). Ràng buộc trong repo: không được cả hai `NULL`. Không tính vào thu/chi. Giao dịch có `ref_type` **không** sửa/xóa trực tiếp ở màn Giao dịch (chỉ xem, có nút "Mở sổ / khoản vay").
- **Mở sổ mới**: checkbox "Trích tiền từ ví" (mặc định bật, chọn ví) → transfer `ví→NULL`, `ref_type='deposit_open'`.
- **Tất toán**: nhập lãi thực nhận (gợi ý `estimatedInterest`), chọn ví nhận → transfer gốc `NULL→ví` (`deposit_close`) + income danh mục "Đầu tư" (`deposit_interest`) nếu lãi > 0; lưu `closed_date`, `actual_interest`; hủy thông báo. Nút "Tất toán & tái tục": tất toán xong mở `AddDepositScreen` điền sẵn ngân hàng, kỳ hạn, lãi suất, ngày gửi = hôm nay, gốc = gốc hoặc gốc+lãi (người dùng chọn).
- **Cho vay** mới: "Trích từ ví" → `loan_out` (`ví→NULL`). **Đi vay** mới: "Nhận vào ví" → `loan_in` (`NULL→ví`). **Ghi nhận trả nợ**: chọn ví → `loan_payment` (lend: `NULL→ví`; borrow: `ví→NULL`), `ref_id` = id payment. Xóa payment/khoản vay/sổ → xóa giao dịch liên kết (cùng DB transaction). Sửa số tiền khoản vay/sổ → cập nhật giao dịch liên kết.
- Dữ liệu cũ không có giao dịch liên kết → không tự tạo. Người dùng hiệu chỉnh bằng số dư đầu kỳ của ví (ghi chú trong màn Ví).

### 3.3. Tiền gửi
- `BankDeposit.estimatedInterest` = `amount × rate/100 × days/365` (days = due − start), `estimatedMaturityTotal`. Hiện realtime ở `AddDepositScreen` và trên `_DepositCard`. Unit test (100tr, 6%, 6 tháng ≈ 3tr).

### 3.4. Nợ 2 chiều
- `LoansScreen` 2 tab **Cho vay / Đi vay**; `getBorrowerSummary(direction)`; `getTotalOutstanding(direction)`. Bottom nav đổi nhãn "Vay nợ". Chữ hiển thị đổi theo chiều ("Người vay" / "Người cho vay", "Đã thu" / "Đã trả").
- Thông báo khoản đi vay: "Sắp đến hạn trả cho X".
- `url_launcher` (bản ổn định mới nhất tương thích): nút Gọi / SMS khi có SĐT (`BorrowerLoansScreen`, `LoanDetailScreen`); Manifest thêm `<queries>` cho `tel`, `sms`. SMS điền sẵn nội dung nhắc nợ lịch sự (số còn lại). Chỉ hiện SMS nhắc với chiều `lend`.
- `LoanDetailScreen`: lãi ước tính nếu `interestRate > 0` (lãi đơn %/năm trên gốc còn lại, chỉ hiển thị).
- Tổng tài sản ròng trừ "Đang đi vay" (§1).

## PHASE 4 — Nhập nhanh, AI (BYOK, opt-in) & Xuất dữ liệu (DB v4, không đổi schema)

### 4A. Nhập nhanh offline + xuất dữ liệu
- `lib/services/parser/`: `amount_extractor.dart` (`50k`, `1tr5`, `1,5tr`, `250.000đ`, `2 triệu`, `năm mươi nghìn`/`năm chục nghìn` — số chữ đến hàng triệu), `date_extractor.dart` (`hôm nay`, `hôm qua`, `hôm kia`, `sáng/trưa/tối nay`, `ngày 15`, `15/11`, `thứ 2 tuần trước`), `category_matcher.dart` (từ điển từ khóa → tên danh mục mặc định + khớp tên danh mục người dùng; bỏ dấu khi so khớp), `rule_transaction_parser.dart` → `ParsedTransaction {amount, type, categoryId?, date, note, confidence}`. Thuần Dart, nhận `now` làm tham số, bộ test ≥ 30 câu.
- `QuickInputSheet`: ô nhập + nút mic (`speech_to_text`, locale `vi_VN`; không có recognizer → ẩn mic) → preview → "Lưu" hoặc "Sửa chi tiết" (mở `AddTransactionScreen` điền sẵn). Mở từ nút cạnh FAB ở Home và Transactions. Thêm `RECORD_AUDIO` + `<queries>` cho `android.speech.RecognitionService`.
- `ExportService`: `.xlsx` (gói `excel`; nếu xung đột phụ thuộc thì dùng CSV UTF-8 có BOM) với sheet *Giao dịch*, *Tổng hợp danh mục*, *Ví*, *Tiền gửi*, *Vay nợ*; chọn khoảng thời gian; chia sẻ qua `share_plus`. Nút ở Reports và Settings.

### 4B. Gemini (BYOK, mặc định tắt)
- Thư viện: `http`, `flutter_secure_storage`, `image_picker`. Quyền `INTERNET` (main manifest), `CAMERA` (nếu image_picker cần).
- `lib/services/ai/ai_config_service.dart` + `AiSettingsScreen`: bật/tắt AI, nhập API key (lưu `flutter_secure_storage`, **không** vào SQLite/backup), tên model cấu hình được (mặc định model Gemini Flash hiện hành; kiểm tra tên model khi làm), nút "Kiểm tra kết nối". Hiển thị rõ dữ liệu nào được gửi đi.
- `gemini_client.dart`: `generateContent` qua REST, `responseSchema` JSON; timeout 30s; lỗi map sang tiếng Việt (sai key, hết quota, mất mạng). Interface `AiClient` để test bằng fake.
- Tính năng:
  1. **Fallback parser**: `confidence` thấp + AI bật → gửi câu văn (kèm danh sách tên danh mục) → `ParsedTransaction`.
  2. **Quét hóa đơn**: ảnh (`maxWidth 1600`, `imageQuality 80`) → tổng tiền, ngày, gợi ý danh mục, danh sách món vào ghi chú → luôn qua màn preview, không tự lưu.
  3. **Phân tích AI** ở Reports: chỉ gửi số liệu tổng hợp (tên danh mục + tổng theo tháng, 3 tháng gần nhất, ngân sách) → 3–5 nhận xét; cache theo tháng trong bảng `settings` (key `ai_insight_<yyyy-mm>`).
  4. **Trợ lý hỏi đáp** (`AiAssistantScreen`): Function Calling chỉ đọc: `getSummary`, `getCategoryTotals`, `getBudgetsStatus`, `getUpcomingDeposits`, `getLoansSummary`; tối đa 5 vòng gọi hàm/câu hỏi.

---

## Thứ tự giao việc (mỗi task = 1 lượt agent → review → commit)

| Task | Nội dung | Phụ thuộc |
|------|----------|-----------|
| T1 | Phase 0 + Phase 1A | — |
| T2 | Phase 1B | T1 |
| T3 | Phase 2.1 + 2.2 (migration v3, ví, chuyển tiền, backup) | T2 |
| T4 | Phase 2.3 + 2.4 + 2.5 | T3 |
| T5 | Phase 3 | T4 |
| T6 | Phase 4A | T5 |
| T7 | Phase 4B | T6 |
