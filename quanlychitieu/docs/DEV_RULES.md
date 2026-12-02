# Quy tắc phát triển – `quanlychitieu`

Áp dụng cho mọi người/agent làm việc trên nhánh `feature/quanlychitieu-upgrade`. Đọc kèm `IMPLEMENTATION_PLAN.md` (việc cần làm, **§1 định nghĩa số liệu**) và `CHECKLIST.md` (nghiệm thu).

## 1. Môi trường & phạm vi
- Thư mục làm việc: `D:\workspace\ai_project_qlct_wt\quanlychitieu` (git worktree). **Không** sửa `D:\workspace\ai_project` (nhánh khác đang dùng).
- Chỉ sửa file trong `quanlychitieu/`. Không chạm project khác trong repo.
- Chỉ làm đúng task được giao. Thấy lỗi ngoài phạm vi → ghi vào báo cáo, không tự sửa.
- **Không commit, không push** — người review commit sau khi duyệt.
- Không đổi `applicationId` (`com.quanlychitieu.app`), tên file DB (`quanlychitieu.db`), tên bảng/cột đã có.
- Plan không nói rõ → chọn phương án đơn giản, an toàn cho dữ liệu, và ghi lại quyết định trong báo cáo.

## 2. Kiến trúc
- Cấu trúc hiện có: `lib/core/` (theme, utils, widgets, providers), `lib/data/{database,models,repositories}`, `lib/features/<feature>/presentation`, `lib/services/`.
- **UI không chạy SQL** và không gọi `AppDatabase` trực tiếp; mọi truy cập DB đi qua repository.
- Số liệu tổng hợp (thu/chi/tài sản/ngân sách) chỉ tính trong `FinanceSummaryRepository` (và repo chuyên trách), đúng **§1 của plan**. Không tự cộng trừ trong widget.
- State: Riverpod 2 (`FutureProvider`, `StateProvider`, `StateNotifier`) như hiện có. Không thêm thư viện state/codegen (freezed, riverpod_generator, drift…).
- Mọi `FutureProvider` đọc DB phải `ref.watch(dataVersionProvider)`. Mọi thao tác ghi DB xong phải gọi `bumpDataVersion(ref)`. Không tạo thêm provider "refresh counter" riêng.
- Key của `.family` phải có value-equality (`String`, `int`, record, hoặc class có `==`/`hashCode`). **Cấm** `Map`/`List` làm key.
- Sau `await` trong widget: kiểm tra `mounted` / `context.mounted` trước khi dùng `context` hoặc `setState`.
- Mọi `TextEditingController`, `Timer`, `StreamSubscription`, `FocusNode`, `AnimationController`, `WidgetsBindingObserver` tự tạo phải được dispose/remove.

## 3. SQLite – không được làm mất hay sai dữ liệu người dùng
- Đổi schema **chỉ** bằng cách tăng `version` + thêm bước migration `vN → vN+1` trong `lib/data/database/schema.dart`. Không sửa bước migration đã phát hành. `onCreate` dựng schema mới nhất bằng chính các hàm migration (không chép SQL hai nơi).
- Migration chỉ dùng `CREATE TABLE`, `CREATE INDEX`, `ALTER TABLE ADD COLUMN` (cột mới phải nullable hoặc có `DEFAULT`), `INSERT`/`UPDATE` dữ liệu. Không `DROP`/đổi tên cột của bảng có dữ liệu người dùng.
- Mỗi bước migration **phải có test** dùng `sqflite_common_ffi`: tạo DB phiên bản cũ có dữ liệu mẫu → nâng cấp → kiểm tra dữ liệu giữ nguyên + cột/bảng mới đúng.
- Luôn dùng tham số `?` (`whereArgs`/`rawQuery(sql, args)`). **Cấm** nội suy giá trị vào chuỗi SQL (các chỗ cũ như `'$status'`, `$borrowerId` trong file mình sửa phải đổi sang `?`). `LIKE` phải escape `%`, `_`, `\` và dùng `ESCAPE '\'`.
- Thao tác ghi nhiều bảng/nhiều dòng liên quan (tạo giao dịch + đẩy `next_date`, xóa khoản vay + giao dịch liên kết, restore) phải nằm trong **một** `db.transaction`.
- Ngày lưu dạng `yyyy-MM-dd` (cột `date`, `*_date`); thời điểm lưu ISO-8601 (`created_at`, `updated_at`). So sánh ngày bằng chuỗi `yyyy-MM-dd`.
- Tiền là `REAL` đơn vị đồng; hiển thị qua `formatCurrency`/`formatCompact`. Không làm tròn khi lưu.
- Có bảng mới → cập nhật `BackupService` (export + thứ tự xóa/chèn theo khóa ngoại) và `SchemaFixups.afterRestore` cho file backup cũ. Backup cũ (không có bảng/cột mới) phải restore được.
- `transfer` không bao giờ được tính vào thu nhập, chi tiêu, ngân sách, biểu đồ — mọi query tổng hợp lọc `type` rõ ràng.

## 4. Thông báo
- Mọi lên lịch/hủy thông báo đi qua `NotificationService` + `ReminderScheduler`; ID theo quy ước (sổ = `id`, khoản vay = `1000000 + id`).
- Thay đổi trạng thái sổ/khoản vay (thêm, sửa, tất toán, trả đủ, xóa, restore) phải đồng bộ thông báo.

## 5. Bảo mật & quyền riêng tư
- API key (Gemini) chỉ lưu trong `flutter_secure_storage`; không ghi vào SQLite, log, backup, hay commit. Không đặt key thật trong test.
- Dữ liệu gửi lên AI: chỉ những gì plan cho phép (tổng hợp, câu người dùng nhập, ảnh người dùng chọn). Mặc định AI **tắt**.
- Không log số tiền/ghi chú của người dùng bằng `print`; log debug dùng `debugPrint` và không chứa dữ liệu cá nhân.

## 6. UI & ngôn ngữ
- Chuỗi hiển thị: **tiếng Việt** có dấu, ngắn gọn, không lộ exception thô (`'Lỗi: $e'` → thông điệp thân thiện; chi tiết vào `debugPrint`).
- Dùng màu từ `Theme.of(context).colorScheme` / `AppColors`, hỗ trợ Dark Mode; không hardcode `Colors.white` cho chữ trên nền có thể sáng.
- Thay API deprecated trong file mình sửa (`withOpacity` → `withValues(alpha:)`, `value` → `initialValue` của form field…).
- Thao tác xóa / không hoàn tác được phải có hộp thoại xác nhận (`showConfirmDialog`).
- Bố cục chạy được trên màn 360×640 dp, không tràn (overflow) — kể cả chữ số tiền lớn (≥ 1 tỷ).
- Định dạng tiền: `formatCurrency` (đầy đủ), `formatCompact` (rút gọn biểu đồ/lịch). Không tự format.

## 7. Chất lượng – bắt buộc trước khi báo xong
1. `flutter analyze` → **0 error, 0 warning**; không thêm `info` mới; `info` trong file mình sửa phải dọn.
2. `flutter test` → pass. Logic thuần và repository mới/sửa **phải có test** trong `test/` (repo test bằng DB in-memory `sqflite_common_ffi`).
3. Task chạm `pubspec.yaml` hoặc `android/`: `flutter build apk --debug` thành công.
4. Thêm package: chọn bản ổn định mới nhất **tương thích** (`flutter pub add`), ghi phiên bản vào báo cáo; `pubspec.lock` cập nhật.
5. Không để lại `print`, code chết, TODO không ghi chú, file tạm.
6. Comment giải thích *vì sao* ở chỗ không hiển nhiên; không comment kể lại code.

## 8. Báo cáo khi xong task
Trả về:
1. Danh sách file đã đổi/thêm/xóa + tóm tắt mỗi file.
2. Các mục `CHECKLIST.md` của task: đạt / chưa đạt (kèm lý do). Đánh `[x]` vào `CHECKLIST.md` cho mục đã đạt.
3. Kết quả 3 lệnh ở mục 7 (dán phần cuối output).
4. Việc cần kiểm thử tay trên máy thật.
5. Quyết định tự đưa ra khi plan không nói rõ; lỗi ngoài phạm vi phát hiện được.
