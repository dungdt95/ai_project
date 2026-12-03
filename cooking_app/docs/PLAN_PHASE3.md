# Kế Hoạch Phase 3 — Bếp Nhà AI: Học nấu ăn bài bản & Động lực

Tiếp nối [PLAN.md](./PLAN.md) (Phase 1) và [PLAN_PHASE2.md](./PLAN_PHASE2.md) (Phase 2, đã xong code). Quy tắc: [DEV_RULES.md](./DEV_RULES.md) (+ §11 mới), nghiệm thu: [DEV_CHECKLIST.md](./DEV_CHECKLIST.md) mục E.

---

## 0. Phân tích phạm vi Phase 3 trong IDEA và quyết định

| Hạng mục trong IDEA | Đánh giá | Quyết định |
|---|---|---|
| Lộ trình học Cấp 1–3 (Skill Tree) | Giá trị nằm ở **nội dung** (bài học đúng, dễ làm), không phải ở code. Cấp 3 (tiệc, món Âu/Á, làm bánh) cần nhiều nội dung + thiết bị (lò nướng) → dễ làm hời hợt | **Làm Cấp 1 + Cấp 2 đầy đủ; Cấp 3 rút gọn** 3 kỹ năng (mâm cơm 30 phút, món Á đơn giản, bánh không cần lò). Mỗi kỹ năng **gắn món thực hành** trong thư viện; nấu xong món đó = tự đánh dấu hoàn thành |
| Thiếu món thực hành cơ bản trong kho | Seed hiện chưa có: cơm trắng, rau luộc, trứng luộc, nước mắm chấm, thịt luộc, cá chiên, gà luộc, canh xương | **Bổ sung 8 món vào seed (`seedVersion 2`)** — cũng là lần đầu chạy thật cơ chế cập nhật seed của Phase 1 |
| Khoá cứng cấp sau đến khi xong cấp trước | Gây khó chịu với người đã biết nấu | **Khoá mềm**: mọi bài đều mở được; chỉ hiển thị thứ tự đề xuất, % tiến độ, huy hiệu khi xong cấp |
| Thư viện mẹo bếp & thay thế nguyên liệu | Tra cứu offline nhanh là giá trị chính; AI chỉ dự phòng | **Làm**: ~40 mẹo + ~30 cặp thay thế (JSON offline), tìm không dấu; không thấy → "Hỏi AI" (cần key) |
| Streak, số món mới | Tính được hoàn toàn từ `cooking_logs` | **Làm** (hàm thuần) |
| Ước lượng chi phí tiết kiệm | Không có dữ liệu giá thật; tự bịa giá sẽ sai | **Làm dạng ước tính minh bạch**: người dùng nhập "giá ăn ngoài / suất" (mặc định 40.000đ) và "chi phí tự nấu / suất" (mặc định 20.000đ) → `tiết kiệm = số suất × chênh lệch`, luôn ghi chữ "ước tính" |
| Gamification | Dễ sa đà | **Huy hiệu tính toán (không lưu)** ~10 cái + nhắc nấu ăn hằng ngày (mặc định **tắt**) |
| Đồng bộ cloud (Phase 2b), calo, iOS | Vẫn cần tài khoản/thiết bị của chủ app | **Tiếp tục để sau**, không thuộc Phase 3 |

---

## 1. Điều hướng
- Bottom nav giữ 5 tab. Tab **Khám phá** đổi thành 3 tab con: **Món ăn** (màn hiện tại) · **Lộ trình học** · **Mẹo bếp**.
- Tab **Hồ sơ**: thêm lối tắt **Thống kê & huy hiệu**.
- Home: thẻ **streak** ("🔥 3 ngày liên tiếp") + thẻ **"Bài học tiếp theo"**.
- Route mới: `/learn/:skillId`, `/tips/:id`, `/stats`. Giữ toàn bộ route cũ (deep link `/recipes` vẫn mở tab Món ăn).

---

## 2. Nội dung

### 2.1 Seed `seedVersion 2` — thêm 8 món thực hành (id `builtin-…`)
`com-trang` (Cơm trắng nồi cơm điện), `rau-luoc` (Rau muống/rau cải luộc), `trung-luoc` (Trứng luộc lòng đào & chín), `nuoc-mam-cham` (Nước mắm chua ngọt; category `khac`), `thit-luoc` (Thịt ba chỉ luộc), `ca-chien` (Cá chiên giòn), `ga-luoc` (Gà luộc), `canh-xuong-bi-do` (Canh xương hầm bí đỏ).
- Giữ đúng định dạng/quy tắc nội dung Phase 1 (DEV_RULES §8). Không sửa id/món cũ. Sau cập nhật: 27 món, yêu thích và món người dùng nguyên vẹn (test).

### 2.2 `assets/data/skills_vi.json`
```json
{
  "contentVersion": 1,
  "levels": [
    {"id": "level-1", "order": 1, "title": "Cấp 1 · Cơ bản", "description": "..."},
    ...
  ],
  "skills": [
    {
      "id": "nau-com",
      "levelId": "level-1",
      "order": 1,
      "title": "Nấu cơm ngon",
      "summary": "1 câu mô tả",
      "estimatedMinutes": 10,
      "sections": [
        {"heading": "Vì sao quan trọng", "body": "..."},
        {"heading": "Các bước", "bullets": ["...", "..."]},
        {"heading": "Lỗi hay gặp", "bullets": ["Cơm nhão: ...", "..."]}
      ],
      "keyPoints": ["Tỉ lệ gạo:nước ~1:1,2 với gạo tẻ thường", "..."],
      "practiceRecipeIds": ["builtin-com-trang"],
      "relatedTipIds": ["tip-gao-moi-gao-cu"]
    }
  ]
}
```
**Danh sách kỹ năng (17):**
- **Cấp 1 · Cơ bản (7):** An toàn & cầm dao · Sơ chế rau củ · Sơ chế thịt cá (khử mùi) · Nấu cơm ngon · Luộc (rau xanh, trứng, thịt) · Chiên trứng & chiên cá · Nêm nếm cơ bản (mặn–ngọt–chua–cay).
- **Cấp 2 · Cơm nhà (7):** Thắng nước màu & kho · Xào giòn rau · Xào thịt mềm (ướp + lửa) · Canh rau nhanh · Canh xương ngọt nước · Canh chua · Pha nước chấm chuẩn vị.
- **Cấp 3 · Nâng cao, rút gọn (3):** Mâm cơm 30 phút (phối 1 mặn + 1 canh + 1 rau, thứ tự làm song song) · Món Á đơn giản (cơm chiên, bò xào kiểu Hoa) · Bánh không cần lò (chè/bánh flan hấp — món thực hành có thể để trống nếu chưa có công thức, chỉ học lý thuyết).
- Mỗi kỹ năng: 3–5 section, 3–6 keyPoints, **≥ 1 món thực hành** (trừ kỹ năng chỉ lý thuyết như "An toàn & cầm dao", "Bánh không cần lò" nếu chưa có món), nội dung tiếng Việt chuẩn, thực tế, không sai an toàn thực phẩm (thịt gà/heo phải chín kỹ, trứng lòng đào ghi chú không cho bà bầu/trẻ nhỏ).

### 2.3 `assets/data/tips_vi.json`
```json
{
  "contentVersion": 1,
  "tips": [
    {"id": "tip-khu-tanh-ca", "type": "tip", "category": "so_che",
     "question": "Khử mùi tanh cá thế nào?", "answer": "...", "keywords": ["ca", "tanh"]}
  ],
  "substitutes": [
    {"id": "sub-giam", "type": "substitute", "ingredient": "Giấm",
     "options": [{"name": "Nước cốt chanh", "ratio": "1:1", "note": "..."}], "keywords": ["giam"]}
  ]
}
```
- `category` mẹo: `so_che` · `chon_mua` · `nau_nuong` · `bao_quan` · `cuu_bep` (sửa món hỏng: mặn, nhạt, khét, nhão…).
- ≥ 40 mẹo (mỗi nhóm ≥ 6) + ≥ 30 thay thế nguyên liệu phổ biến trong bếp Việt (giấm, me, nước màu, dầu hào, hạt nêm, bột ngọt, nước dừa, sả, rau răm, mẻ, mắm tôm, đường phèn, bột bắp, sữa tươi, bơ…).
- `relatedTipIds`/`practiceRecipeIds` phải trỏ tới id tồn tại (validator kiểm tra chéo).

### 2.4 Validator nội dung
`SkillContentValidator` + `TipContentValidator` (thuần): id duy nhất, `levelId` tồn tại, `order` không trùng trong cấp, section có `body` hoặc `bullets`, id tham chiếu tồn tại (recipe id kiểm với seed), chuỗi không rỗng. Một **test chạy trên file asset thật** (như seed Phase 1).

---

## 3. Dữ liệu người dùng — SQLite `version 3`
```sql
skill_progress(skill_id TEXT PRIMARY KEY, completed_at_ms INTEGER NOT NULL,
               method TEXT NOT NULL)            -- 'cooked' | 'manual'
```
- Migration v2 → v3 chỉ `CREATE TABLE`; test mở DB v2 có dữ liệu (pantry, plan, shopping, logs có nhật ký) bằng code v3 → dữ liệu nguyên vẹn.
- **Tự hoàn thành**: khi ghi `cooking_logs` cho một món nằm trong `practiceRecipeIds` của kỹ năng chưa xong → ghi `skill_progress(method='cooked')` và hiện SnackBar "🎉 Hoàn thành kỹ năng: …". Kỹ năng không có món thực hành: nút "Tôi đã nắm được" (`manual`). Cho phép "Đánh dấu chưa xong" (xoá dòng).
- Lần đầu mở bản Phase 3: **backfill** từ `cooking_logs` cũ (món thực hành đã nấu trước đó → hoàn thành), chạy 1 lần, idempotent. Backfill cũng chạy lại sau mỗi lần khôi phục sao lưu (file v1 không có tiến độ); không ghi đè tiến độ đã có.
- Sao lưu: `formatVersion` lên **2**, thêm `skillProgress` (tuỳ chọn khi đọc). Bộ đọc chấp nhận **1 và 2**; file v1 khôi phục bình thường (không có tiến độ học). Thêm `statsSettings` (giá ăn ngoài/tự nấu) vào phần cài đặt.

---

## 4. Thống kê & động lực (hàm thuần, Clock inject)

### 4.1 Định nghĩa số liệu (bắt buộc đúng)
- **Ngày nấu** = ngày địa phương có ≥ 1 `cooking_logs`.
- **Streak hiện tại** = số ngày nấu liên tiếp kết thúc ở **hôm nay hoặc hôm qua** (chưa nấu hôm nay không làm mất streak cho đến hết ngày). Không có log → 0.
- **Streak dài nhất** = chuỗi ngày nấu liên tiếp dài nhất trong lịch sử.
- **Món đã chinh phục** = số `recipe_id` khác nhau từng nấu (kể cả món đã bị xoá khỏi thư viện). **Món mới tháng này** = recipe_id có lần nấu đầu tiên rơi vào tháng hiện tại.
- **Số suất** = tổng `servings` các lần nấu trong khoảng.
- **Tiết kiệm ước tính** = `số suất × max(0, giáĂnNgoài − chiPhíTựNấu)`, định dạng `1.250.000 ₫` (dấu chấm phân cách nghìn). Giá trị cài đặt: 0–1.000.000, mặc định 40.000 và 20.000.
- Khoảng thời gian: tuần (T2–CN hiện tại), tháng hiện tại, toàn bộ.
- Biểu đồ: **8 tuần gần nhất**, mỗi tuần 1 cột = số lần nấu (vẽ bằng widget thuần, không thêm gói biểu đồ). Cột tuần hiện tại tô đậm; trục có nhãn "T2 dd/MM".

### 4.2 Huy hiệu (tính từ dữ liệu, không lưu)
| Id | Tên | Điều kiện |
|---|---|---|
| first-cook | Bữa đầu tiên | ≥ 1 lần nấu |
| streak-3 / streak-7 / streak-30 | Lửa nhỏ / Lửa đều / Bếp không tắt | streak dài nhất ≥ 3 / 7 / 30 |
| dishes-10 / dishes-25 | Mười món / Đầu bếp nhà | ≥ 10 / 25 món khác nhau |
| level-1 / level-2 / level-3 | Vững nền / Cơm nhà chuẩn vị / Tay nghề cao | xong 100% kỹ năng của cấp |
| journal-10 | Người ghi chép | ≥ 10 nhật ký có ảnh hoặc ghi chú |
| planner | Người lên kế hoạch | ≥ 1 tuần có ≥ 10 ô thực đơn |
Hiển thị: lưới huy hiệu, chưa đạt thì mờ + tiến độ ("4/7 ngày").

### 4.3 Nhắc nấu ăn hằng ngày
- Công tắc trong Cài đặt, **mặc định tắt**, chọn giờ (mặc định 17:00). Thông báo lặp hằng ngày (`matchDateTimeComponents: time`), channel `daily_reminder` mức thường, id cố định `3001`.
- Nội dung động khi bật/đặt lại: ưu tiên "Hôm nay thực đơn có: …" nếu có thực đơn; không thì "Giữ chuỗi 🔥 N ngày — hôm nay nấu gì?". (Nội dung cố định tại thời điểm đặt; đặt lại mỗi lần mở app.)

---

## 5. Mẹo bếp & Hỏi nhanh
- Màn Mẹo bếp: ô tìm (không dấu, khớp `question/answer/ingredient/keywords`), chip lọc nhóm + "Thay thế nguyên liệu", danh sách → chi tiết (`/tips/:id`) có liên kết sang kỹ năng liên quan.
- Không tìm thấy hoặc muốn hỏi thêm → **"Hỏi AI Chef"** (cần key): câu hỏi tự do ngoài ngữ cảnh món, trả lời ≤ 120 từ, có hồ sơ gia đình; cùng quy tắc an toàn như SOS.
- Chi tiết món: nguyên liệu có mục thay thế trong thư viện → biểu tượng 🔄 mở nhanh mục đó (ngoài `substituteHint` sẵn có).

---

## 6. Milestones

| Mốc | Nội dung |
|---|---|
| **M8** | Seed v2 (+8 món) · `skills_vi.json` 17 kỹ năng · validator + test asset thật · DB v3 + migration test · tiến độ học (tự hoàn thành khi nấu, thủ công, backfill) · UI Lộ trình học (Khám phá 3 tab con, danh sách cấp/kỹ năng, chi tiết bài học, "Bài học tiếp theo" ở Home) · sao lưu formatVersion 2 |
| **M9** | `tips_vi.json` (≥ 40 mẹo + ≥ 30 thay thế) + validator · màn Mẹo bếp + Hỏi AI Chef · 🔄 ở Chi tiết món · Thống kê (định nghĩa §4.1, biểu đồ 8 tuần, cài đặt giá) · huy hiệu · streak ở Home · nhắc nấu hằng ngày · README · build release |

---

## 7. Rủi ro

| Rủi ro | Giảm thiểu |
|---|---|
| Nội dung bài học/mẹo sai hoặc nguy hiểm (an toàn thực phẩm) | Quy tắc nội dung DEV_RULES §11; reviewer đọc soát ≥ 5 kỹ năng + ≥ 10 mẹo; cảnh báo rõ cho trẻ nhỏ/bà bầu |
| Cập nhật seed v2 làm mất dữ liệu | Cơ chế Phase 1 đã có test; thêm test nâng 1→2 với yêu thích + món AI |
| Streak tính sai quanh nửa đêm / đổi tháng / giờ mùa hè | Dùng ngày địa phương từ Clock, test các ca biên |
| Tiết kiệm bị hiểu là số thật | Luôn ghi "ước tính", cho sửa giá |
| Nhắc hằng ngày gây phiền | Mặc định tắt |
| Backup mới không đọc được bởi bản cũ / ngược lại | formatVersion 2 đọc được file 1; bản cũ báo "cập nhật app" (đã có) |
