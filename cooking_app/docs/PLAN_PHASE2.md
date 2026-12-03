# Kế Hoạch Phase 2 — Bếp Nhà AI: Thông minh hóa & Dùng cho gia đình

Tiếp nối [PLAN.md](./PLAN.md) (Phase 1, M0–M4, đã xong code). Quy tắc chung vẫn là [DEV_RULES.md](./DEV_RULES.md) (+ §10 mới cho Phase 2), nghiệm thu ở [DEV_CHECKLIST.md](./DEV_CHECKLIST.md) mục D.

---

## 0. Phân tích phạm vi Phase 2 trong IDEA và quyết định

| Hạng mục trong IDEA | Đánh giá | Quyết định |
|---|---|---|
| Tồn kho tủ lạnh + cảnh báo hạn dùng | Giá trị cao, dữ liệu local, nối được với luồng Quét AI đã có | **Làm (M5)** |
| Thực đơn tuần (AI) | Nếu để AI sinh 14–21 công thức mới mỗi tuần → chậm, tốn hạn mức, khó kiểm soát chất lượng | **Làm (M6)**: AI chỉ **xếp lịch từ thư viện** (món có sẵn + món AI đã lưu) bằng `id`; app kiểm tra id hợp lệ. Người dùng tự thêm/sửa/xoá |
| Danh sách đi chợ tự động | Gom nguyên liệu khác đơn vị/khác tên ("hành lá" vs "hành") không cộng được chính xác | **Làm (M6)**: chỉ cộng khi **trùng tên chuẩn hoá + trùng đơn vị**; khác đơn vị → liệt kê riêng dòng. Nhóm theo khu vực bằng bộ từ khoá |
| Đồng bộ giữa các thành viên (Firebase/Supabase) | Cần tài khoản cloud của chủ app, file cấu hình, đăng nhập, xử lý xung đột — không tự làm được và rủi ro cao | **Dời sang Phase 2b**. Thay thế: **chia sẻ danh sách đi chợ dạng văn bản** (Zalo/Messenger) + **sao lưu/khôi phục file JSON** để chuyển máy |
| Import công thức (link YouTube/TikTok/bài viết, ảnh sách) | Gemini đọc được video YouTube công khai qua `file_data.file_uri`; TikTok **không** đọc được; bài viết cần tải HTML | **Làm (M7)**: ảnh sách/giấy, dán văn bản, link bài viết (tải HTML → lọc chữ), link YouTube. TikTok/link khác → báo "chưa hỗ trợ, hãy dán phần mô tả công thức" |
| Nhật ký bếp + AI nhận xét | Giá trị: nhớ "lần sau bớt 1 thìa nước mắm" | **Làm (M7)**: ảnh + sao + ghi chú + AI nhận xét (tuỳ chọn); Chi tiết món hiện **ghi chú lần nấu gần nhất** |

Nguyên tắc giữ nguyên từ Phase 1: mọi tính năng không-AI chạy **offline, không cần key**; AI chỉ là lớp tăng cường.

---

## 1. Điều hướng mới

Bottom nav 5 tab: **Trang chủ · Khám phá · Thực đơn · Tủ lạnh · Hồ sơ**.
- Tab "Quét AI" cũ bỏ khỏi bottom nav; route `/scan` giữ nguyên, mở từ: Home (thẻ "Hôm nay có gì trong tủ lạnh?"), tab Tủ lạnh (nút "Quét bằng AI").
- Tab **Thực đơn** có 2 tab con: *Thực đơn tuần* · *Đi chợ*.
- Tab **Hồ sơ** thêm mục: *Nhật ký bếp*, *Sao lưu & khôi phục*, *Cài đặt AI*.
- Route mới: `/pantry`, `/plan`, `/plan/shopping`, `/journal`, `/journal/:id`, `/import`, `/backup`. Giữ toàn bộ route Phase 1.

---

## 2. Dữ liệu — SQLite `version 2` (migration cộng dồn từ v1)

```sql
-- mới
pantry_items(id TEXT PK, name TEXT NOT NULL, name_key TEXT NOT NULL,       -- name_key = normalizeSearch(name)
             quantity REAL, unit TEXT NOT NULL DEFAULT '', category TEXT NOT NULL, -- xem §2.1
             added_at_ms INTEGER NOT NULL, expires_at_ms INTEGER, notification_id INTEGER)
meal_plan_entries(id TEXT PK, date TEXT NOT NULL,                        -- 'YYYY-MM-DD' giờ địa phương
                  meal TEXT NOT NULL, recipe_id TEXT NOT NULL, servings INTEGER NOT NULL,
                  created_at_ms INTEGER NOT NULL)
shopping_items(id TEXT PK, name TEXT NOT NULL, name_key TEXT NOT NULL, quantity REAL, unit TEXT NOT NULL DEFAULT '',
               category TEXT NOT NULL, checked INTEGER NOT NULL DEFAULT 0,
               source TEXT NOT NULL,                                     -- 'plan' | 'manual'
               created_at_ms INTEGER NOT NULL)
-- sửa (ALTER TABLE ADD COLUMN)
cooking_logs + photo_path TEXT, rating INTEGER, note TEXT, ai_feedback TEXT
```
- Index: `meal_plan_entries(date)`, `pantry_items(expires_at_ms)`.
- **Test migration bắt buộc**: tạo DB v1 có dữ liệu (recipes + cooking_logs) → mở bằng v2 → dữ liệu cũ còn nguyên, bảng mới dùng được.
- Món bị xoá (builtin không còn trong seed) mà còn trong thực đơn/nhật ký → hiển thị "Món không còn trong thư viện", không crash.

### 2.1 Nhóm khu vực (`GroceryCategory`)
`rau_cu` (Rau củ, trái cây) · `thit_ca` (Thịt, cá, hải sản, trứng) · `kho` (Gia vị, đồ khô, gạo, mì) · `sua_dong_lanh` (Sữa, đậu hũ, đồ đông lạnh) · `khac`.
`categorizeIngredient(name)` thuần, từ khoá **có dấu** (tên gõ không dấu mới so bản bỏ dấu — tránh nhầm bò/bơ, giá/gia vị) (ví dụ: `thit, ca , tom, muc, trung, suon, ga, bo` → thit_ca; `rau, cai, ca chua, hanh, toi, gung, ot, bi, muop, dau que, khoai, chanh` → rau_cu; `nuoc mam, duong, muoi, tieu, dau an, hat nem, gao, mi, mien, bot, me` → kho; `dau hu, sua, pho mai` → sua_dong_lanh). So khớp theo **từ** (ranh giới khoảng trắng) và **xét cụm dài trước** ("ca chua", "ca tim", "ca rot", "dau hu", "dau que" trước "ca", "dau"). Phải có test cho ca dễ nhầm: "cà chua" ≠ "cá", "đậu hũ" ≠ "đậu que", "dầu ăn" ≠ "đậu", "cá lóc" → thit_ca.

---

## 3. M5 — Tủ lạnh (Pantry) & hạn dùng

### 3.1 Chức năng
- Danh sách theo nhóm; mỗi món: tên, lượng (tuỳ chọn), hạn dùng (tuỳ chọn) với nhãn màu: **Hết hạn** (đỏ), **≤ 2 ngày** (cam), còn lại bình thường.
- Thêm nhanh: ô nhập tên + chip hạn nhanh (*Hôm nay, 2 ngày, 1 tuần, Không rõ*) + nhóm tự đoán bằng `categorizeIngredient` (sửa được). Sửa / xoá / "Đã dùng hết".
- **Hạn mặc định gợi ý** theo nhóm khi người dùng không chọn: thịt cá 2 ngày, rau củ 4 ngày, sữa/đậu hũ 5 ngày, khô: không hạn. Chỉ là gợi ý điền sẵn, sửa được.
- Từ luồng Quét AI: màn chips nguyên liệu có nút **"Lưu vào tủ lạnh"** (thêm các chip chưa có, trùng `name_key` thì bỏ qua).
- **Thông báo hạn dùng**: mỗi món có hạn → đặt 1 thông báo lúc **08:00 ngày trước hạn** (nếu thời điểm đó còn ở tương lai; nếu đã qua nhưng chưa hết hạn → không đặt). Dùng lại `TimerNotificationService` (thêm channel `pantry_expiry`, âm lượng thông báo thường, **không** dùng alarm). Xoá/sửa món → huỷ/đặt lại. ID thông báo dải riêng `2001+` không đụng dải timer `1001+`. Có công tắc "Nhắc hạn dùng" (mặc định bật) trong Cài đặt; tắt → huỷ toàn bộ thông báo hạn dùng.
- Home: thẻ **"Sắp hết hạn"** (≤ 2 ngày) + **"Nấu được ngay từ tủ lạnh"**.

### 3.2 Gợi ý món từ tủ lạnh (offline)
`rankRecipesByPantry(recipes, pantry, now)` thuần:
- Bỏ qua nguyên liệu `isOptional` và nhóm `kho` (gia vị coi như luôn có).
- `coverage = số nguyên liệu chính có trong tủ / tổng nguyên liệu chính`; khớp bằng `pantryNameMatches`: một bên là **dãy từ nguyên vẹn** của bên kia, **giữ dấu** khi cả hai tên có dấu (tủ "gà" khớp "Đùi gà", "cá" KHÔNG khớp "Cà chua"); chỉ so không dấu khi một bên gõ không dấu. (Bản cũ "≥ 3 ký tự, so không dấu" sai: "gà/cá/bò" không bao giờ khớp — đã sửa khi review M5.)
- Điểm = `coverage` + 0,3 × (có dùng món sắp hết hạn ≤ 2 ngày). Chỉ lấy `coverage ≥ 0,5`, sắp xếp giảm dần, tối đa 10.
- Hiển thị: "Có 3/4 nguyên liệu · thiếu: hành lá".
- Nút **"Hỏi AI gợi ý thêm"** → gọi `analyzeIngredients(images: [], ingredients: <tủ lạnh>)` có sẵn → vào luồng chọn món/sinh công thức như Phase 1.

---

## 4. M6 — Thực đơn tuần & Đi chợ

### 4.1 Thực đơn tuần
- Màn tuần (Thứ 2 → Chủ nhật, có nút tuần trước/sau), mỗi ngày 3 ô: Sáng · Trưa · Tối; mỗi ô chứa 0..n món (`servings` mặc định = `FamilyProfile.defaultServings`).
- Thêm món: từ ô trống → chọn trong thư viện (tìm kiếm như Khám phá); từ Chi tiết món → nút **"Thêm vào thực đơn"** (chọn ngày + bữa).
- Chạm món → Chi tiết món với số người đã đặt. Xoá/đổi số người.
- **AI xếp thực đơn** (cần key): người dùng chọn khoảng ngày (mặc định 7 ngày từ hôm nay), bữa cần xếp (mặc định Trưa + Tối), ghi chú ("ít dầu mỡ", "ưu tiên cá"). Prompt gửi **danh mục rút gọn** `[{id, title, category, totalMinutes, mealTypes}]` của toàn bộ thư viện + hồ sơ gia đình + tủ lạnh (ưu tiên đồ sắp hết hạn). Schema trả `[{date, meal, recipeId, reason}]`.
  - App lọc: bỏ `recipeId` không tồn tại, `date` ngoài khoảng, `meal` lạ; bỏ trùng món trong cùng ngày; yêu cầu mỗi bữa trưa/tối có ≥ 1 món mặn/canh nếu được.
  - Hiển thị **bản xem trước** → người dùng bấm "Áp dụng" (chọn: *Thay các ô trống* hoặc *Ghi đè khoảng đã chọn*). Không tự ghi đè khi chưa xác nhận.
  - Thư viện < 5 món hoặc AI trả < 50% ô hợp lệ → báo lỗi thân thiện.
  - `findAllergenConflicts` áp dụng cho từng món được xếp → đánh dấu cảnh báo.

### 4.2 Danh sách đi chợ
- **Tạo từ thực đơn**: chọn khoảng ngày → `buildShoppingList(entries, recipes, pantry)` thuần:
  1. Với mỗi món: `scaleQuantity` theo `servings` của entry.
  2. Gộp theo khoá `(tên chữ thường GIỮ DẤU + gộp khoảng trắng, unit chuẩn hoá)` — **không** gộp theo tên bỏ dấu (sẽ cộng nhầm "cá" với "cà"): cộng `quantity`; `quantity null` + có bản có số → giữ bản có số và ghi chú "+ vừa đủ"; tất cả null → 1 dòng không số.
  3. Đơn vị khác nhau cùng tên → giữ các dòng riêng (không quy đổi g↔kg ở MVP này, **trừ** g↔kg và ml↔l: quy về g/ml rồi định dạng lại ≥ 1000 → kg/l).
  4. Bỏ nguyên liệu `isOptional`. Nhóm theo `categorizeIngredient`.
  5. Đánh dấu **"Tủ lạnh có sẵn"** nếu khớp pantry bằng `pantryNameMatches` (M5, khớp theo từ, giữ dấu; không tự trừ lượng) — dòng đó mặc định vẫn hiện nhưng mờ và xếp cuối nhóm.
- Tạo lại danh sách: chỉ thay các dòng `source = plan` **chưa tick**; dòng `manual` và dòng đã tick giữ nguyên. Dòng mới giống hệt (tên, đơn vị, lượng) một dòng `plan` đã tick thì bỏ (tránh mua trùng); khác lượng vẫn thêm.
- Ghi chú "+ vừa đủ" được lưu **ghép trong cột `unit`** (ví dụ `"g + vừa đủ"`), không có cột riêng — sao lưu/khôi phục giữ nguyên chuỗi này.
- Thêm dòng tay, tick/bỏ tick, xoá dòng đã tick, xoá hết.
- **"Đã mua xong"**: các dòng đã tick → hỏi "Thêm vào tủ lạnh?" (nhóm + hạn mặc định §3.1) → xoá khỏi danh sách.
- **Chia sẻ**: xuất văn bản có nhóm + ô ☐ qua share sheet (`share_plus`).

---

## 5. M7 — Import công thức, Nhật ký bếp, Sao lưu

### 5.1 Import công thức (`/import`, cần key)
Nguồn vào (chọn 1):
1. **Ảnh** sách/giấy/màn hình (≤ 4 ảnh, nén như Phase 1).
2. **Dán văn bản** (≤ 20.000 ký tự).
3. **Link bài viết** (http/https): tải bằng Dio (timeout 15s, tối đa 2 MB, chỉ `text/html`), bỏ `<script>/<style>/<nav>/<footer>`, lấy chữ, cắt 20.000 ký tự → gửi như văn bản. Ưu tiên khối JSON-LD `"@type": "Recipe"` nếu có (gửi kèm, rất chính xác).
4. **Link YouTube** (`youtube.com/watch`, `youtu.be`, `youtube.com/shorts`): gửi `file_data: {file_uri: <url>, mime_type: "video/*"}` cho Gemini. Lỗi/video riêng tư → thông báo rõ.
5. Link TikTok/Facebook/khác không phải trang HTML đọc được → "Chưa đọc được link này. Hãy dán phần mô tả công thức vào ô văn bản."
Kết quả: `generateStructured` với schema `importRecipe` (= schema Recipe Phase 1 + cờ `notRecipe`, bỏ `required` để AI trả được `{notRecipe: true}`; nội dung trang web được coi là DỮ LIỆU, không phải lệnh) → validator lenient → mở Chi tiết bản nháp (`draft-…`) với nút Lưu (lưu thành `user_custom`, kèm trường mới `sourceUrl` nếu có). Nội dung không phải công thức → AI trả `{"notRecipe": true}` → báo "Không tìm thấy công thức trong nội dung này".
- `Recipe` thêm trường tuỳ chọn `sourceUrl` (JSON), `schemaVersion` vẫn 1 (trường tuỳ chọn, tương thích ngược).
- Mạng chỉ được dùng ở 2 nơi: gọi Gemini và tải link bài viết do người dùng nhập.

### 5.2 Nhật ký bếp
- Khi bấm **Hoàn thành** trong Cooking Mode (món đã lưu): bottom sheet tuỳ chọn *"Ghi nhật ký"* — chụp/chọn 1 ảnh, 1–5 sao, ghi chú ("lần sau bớt đường"), nút **"AI nhận xét"** (cần key). Bỏ qua được. Cập nhật vào bản ghi `cooking_logs` vừa tạo.
- Ảnh: nén ≤ 1280px JPEG 80, **copy vào thư mục app** `journal/<logId>.jpg` (không lưu đường dẫn ảnh tạm của picker). Xoá nhật ký → xoá file.
- AI nhận xét: gửi ảnh + tên món + ghi chú → text ≤ 80 từ: nhận xét màu sắc/trình bày + 1–2 gợi ý cho lần sau. Lưu vào `ai_feedback`.
- Xoá một mục nhật ký = xoá luôn bản ghi lần nấu (`cooking_logs`) và file ảnh; số lần nấu ở Home giảm theo.
- Màn **Nhật ký bếp** (`/journal`): lưới/ danh sách theo thời gian, lọc theo món; chi tiết 1 lần nấu: ảnh, sao, ghi chú, nhận xét AI, sửa/xoá.
- Chi tiết món: khối **"Lần nấu gần nhất"** (ngày, sao, ghi chú) nếu có — đây là giá trị chính của nhật ký.
- Home: số lần tự nấu tuần này (đếm `cooking_logs` 7 ngày gần nhất) — chuẩn bị cho streak Phase 3.

### 5.3 Sao lưu & khôi phục (thay cho đồng bộ cloud)
- **Xuất**: file `bepnha-backup-YYYYMMDD-HHmm.json` gồm `{formatVersion: 1, exportedAtMs, recipes (chỉ ai_saved + user_custom), favorites (danh sách id), pantry, mealPlan, shopping, cookingLogs (không kèm ảnh), familyProfile, aiModel}`. **Không** chứa API key. Chia sẻ qua share sheet.
- **Nhập**: chọn file (`file_picker`), kiểm tra `formatVersion`, validate từng recipe; hai chế độ: *Gộp* (bỏ qua id đã có) hoặc *Thay thế toàn bộ dữ liệu người dùng* (hỏi xác nhận 2 lần). Toàn bộ trong 1 transaction; lỗi → rollback, dữ liệu cũ nguyên vẹn. Sau khi nhập: đặt lại thông báo hạn dùng.
- File > 20 MB hoặc JSON sai → từ chối với thông báo tiếng Việt.

---

## 6. Packages thêm (Phase 2)
| Gói | Lý do |
|---|---|
| `share_plus` | Chia sẻ danh sách đi chợ và file sao lưu |
| `file_picker` | Chọn file sao lưu để khôi phục |
Không thêm gói parse HTML: lọc chữ bằng RegExp đơn giản trong `core/utils/html_text.dart` (có test).

---

## 7. Milestones & thứ tự

| Mốc | Nội dung | Phụ thuộc |
|---|---|---|
| **M5** | DB v2 + migration test · điều hướng 5 tab · `categorizeIngredient` · Tủ lạnh + hạn dùng + thông báo · gợi ý món từ tủ lạnh · "Lưu vào tủ lạnh" từ Quét AI · thẻ Home | — |
| **M6** | Thực đơn tuần (thủ công + AI xếp lịch + xem trước) · Đi chợ (`buildShoppingList`, gộp, nhóm, tick, chia sẻ, chuyển vào tủ lạnh) · "Thêm vào thực đơn" ở Chi tiết | M5 |
| **M7** | Import công thức 4 nguồn · Nhật ký bếp + AI nhận xét + "Lần nấu gần nhất" · Sao lưu/khôi phục · README cập nhật · build release | M5 |

---

## 8. Rủi ro

| Rủi ro | Giảm thiểu |
|---|---|
| Migration v1→v2 làm mất dữ liệu người dùng Phase 1 | Chỉ `CREATE TABLE`/`ALTER ADD COLUMN`; test migration với DB v1 thật |
| Gộp nguyên liệu sai (khác tên cùng thứ) | Chỉ gộp khi trùng tên chuẩn hoá + đơn vị; người dùng sửa tay được |
| Phân nhóm từ khoá nhầm ("cà" vs "cá") | So khớp theo **từ** trên chuỗi bỏ dấu có ranh giới từ + test ca dễ nhầm; nhóm sửa được |
| AI xếp món không tồn tại / trùng | Lọc id hợp lệ, xem trước trước khi áp dụng |
| Trang web chặn tải / quá nặng | Timeout 15s, giới hạn 2 MB, thông báo gợi ý dán văn bản |
| Quá nhiều thông báo hạn dùng | 1 thông báo/món, chỉ lúc 08:00 ngày trước hạn; công tắc tắt trong Cài đặt |
| File sao lưu lộ dữ liệu | Không chứa API key; người dùng tự chọn nơi chia sẻ |
