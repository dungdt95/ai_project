# Ý Tưởng Ứng Dụng Dạy Nấu Ăn — Bếp Nhà AI (ChefMate)

## 1. Tổng quan dự án

- **Nền tảng:** Mobile (Flutter — Android & iOS)
- **Mục tiêu:** Ứng dụng dạy nấu ăn thực tế cho bản thân và gia đình hàng ngày, kết hợp AI (giọng nói, nhận diện ảnh, gợi ý thông minh).
- **Vấn đề giải quyết:**
  1. *"Hôm nay ăn gì?"* — Tốn thời gian nghĩ thực đơn mỗi ngày, hoặc mua đồ về rồi quên trong tủ lạnh.
  2. *Khó làm theo công thức truyền thống* — Công thức trên mạng thường dài dòng, khó định lượng cho đúng số người, thiếu mẹo xử lý khi nấu thực tế.
  3. *Bất tiện trong bếp* — Tay đang ướt/dính dầu mỡ nhưng phải chạm điện thoại để cuộn trang, bấm hẹn giờ hoặc tra cứu cách thay thế gia vị.

---

## 2. Điểm khác biệt cốt lõi (AI-First)

1. **Chế độ Nấu rảnh tay (Hands-free Cooking Mode):**
   - Giao diện chữ to, giữ màn hình luôn sáng, có hẹn giờ gắn thẳng vào từng bước.
   - Đọc to từng bước bằng giọng nói (TTS) và điều khiển bằng khẩu lệnh: *"Bước tiếp theo"*, *"Đọc lại"*, *"Đặt hẹn giờ 10 phút"*.
2. **Trợ lý "Cứu bếp" trực tiếp (AI Kitchen SOS):**
   - Đang nấu gặp sự cố (canh bị mặn, thịt chưa mềm, thiếu dầu hào, nước sốt bị vón) → hỏi ngay bằng giọng nói hoặc chụp ảnh nồi/chảo để AI hướng dẫn cách xử lý tức thì.
3. **Chụp tủ lạnh → Đề xuất & Sinh công thức tại chỗ (Hybrid Recipe Engine):**
   - **Kho công thức có sẵn (Local Offline):** Dùng tức thì, định lượng đã kiểm chứng, không cần mạng, phù hợp cho các món cơm nhà quen thuộc và lộ trình học.
   - **AI sinh công thức tại chỗ (On-the-fly):** Chụp 1 hoặc nhiều ảnh nguyên liệu trong tủ lạnh/bếp → AI nhận diện danh sách nguyên liệu (cho phép người dùng sửa nhanh nếu nhìn nhầm) → đề xuất ngay 3–5 món phù hợp. Khi chọn 1 món, AI **sinh trực tiếp toàn bộ công thức chuẩn JSON** (định lượng theo số người, từng bước kèm thời gian hẹn giờ, mẹo nấu) để mở thẳng vào Chế độ Nấu rảnh tay. Nấu xong thấy ngon có thể bấm **Lưu vào thư viện cá nhân** để dùng offline lần sau.
4. **Học nấu ăn theo lộ trình kỹ năng (Skill Tree):**
   - Không chỉ đưa công thức mà dạy **kỹ năng nền tảng**: cách chọn nguyên liệu tươi, cách sơ chế không tanh, kỹ thuật luộc/xào/kho/nêm nếm theo khẩu vị vùng miền (Bắc / Trung / Nam).
5. **Nhập công thức từ mọi nguồn:**
   - Dán link YouTube/TikTok hoặc chụp ảnh sách nấu ăn → AI tự chuyển thành danh sách nguyên liệu + các bước nấu chuẩn trong app.

---

## 3. Tính năng theo giai đoạn (Roadmap)

### Phase 1 — MVP (Làm nhanh trong 1–2 tuần, dùng được ngay)
- [ ] **Thư viện món ăn cơ bản:** Tập trung các món cơm nhà Việt Nam quen thuộc (canh, mặn, xào, bữa sáng), lọc theo thời gian nấu (15p / 30p / 60p), độ khó và nguyên liệu.
- [ ] **Tự động quy đổi định lượng:** Chọn số người ăn (1, 2, 4, 6 người) → tự tính lại lượng nguyên liệu và gia vị.
- [ ] **Chế độ Nấu từng bước (Step-by-Step + Timer):**
  - Mỗi bước hiển thị rõ nguyên liệu cần dùng ở bước đó + mẹo nhỏ (tips).
  - Bước nào có thời gian (ví dụ: *"Ướp thịt 15 phút"*, *"Kho lửa nhỏ 20 phút"*) có nút bấm hẹn giờ ngay lập tức.
  - Giữ màn hình luôn sáng trong lúc nấu.
- [ ] **Trợ lý giọng nói cơ bản:** Đọc to từng bước (TTS) và chuyển bước bằng giọng nói.
- [ ] **AI Chef Chat & Quét ảnh sinh công thức (Gemini API):**
  - Chụp ảnh nguyên liệu → xác nhận/chỉnh sửa danh sách nguyên liệu → AI đề xuất 3–5 món → sinh công thức hoàn chỉnh (có sẵn bước & hẹn giờ) để nấu ngay và lưu offline nếu thích.
  - Hỏi đáp nhanh với AI ngay trong màn hình nấu ăn (*"Không có nước màu thì thắng đường thế nào?"*, *"Bé 3 tuổi ăn được món này không?"*).

### Phase 2 — Thông minh hóa & Dùng cho gia đình
- [ ] **Quản lý tồn kho tủ lạnh & cảnh báo hạn dùng:** Lưu danh sách đồ mới đi chợ để ưu tiên gợi ý món dùng nguyên liệu sắp hết hạn.
- [ ] **Lập thực đơn tuần (Weekly Meal Planner):** Gợi ý thực đơn cân bằng dinh dưỡng cả tuần theo khẩu vị gia đình (ít dầu mỡ, có trẻ nhỏ, ăn kiêng...).
- [ ] **Danh sách đi chợ tự động (Smart Shopping List):** Chọn các món trong tuần → tự gom nhóm nguyên liệu cần mua theo khu vực (rau củ, thịt cá, gia vị khô) và đồng bộ giữa các thành viên gia đình.
- [ ] **Import công thức bằng AI:** Dán link video/bài viết hoặc chụp ảnh công thức giấy → tự động chuẩn hóa thành bài dạy nấu ăn.
- [ ] **Nhật ký bếp nhà & AI chấm điểm:** Chụp ảnh món vừa nấu xong → lưu kỷ niệm, AI nhận xét màu sắc/trình bày và ghi chú lại lần sau cần điều chỉnh gì (ví dụ: *"Lần sau giảm 1 thìa nước mắm"*).

### Phase 3 — Học nấu ăn bài bản & Gamification
- [ ] **Lộ trình học từ 0 → Thành thạo:**
  - *Cấp 1 (Cơ bản):* Cầm dao, sơ chế rau thịt, luộc, chiên trứng, nấu cơm ngon.
  - *Cấp 2 (Cơm nhà):* Các món kho, xào giòn, canh chua/canh xương, pha nước chấm chuẩn vị.
  - *Cấp 3 (Nâng cao):* Nấu tiệc nhỏ, món Âu/Á, làm bánh đơn giản.
- [ ] **Thư viện mẹo bếp & thay thế nguyên liệu:** Tra cứu nhanh (*hết giấm dùng gì?*, *khử mùi tanh cá*, *cách chọn thịt heo ngon*).
- [ ] **Thống kê & Động lực:** Đếm chuỗi ngày tự nấu ăn (streak), số món mới đã chinh phục, ước lượng chi phí tiết kiệm được so với ăn ngoài.

---

## 4. Cấu trúc màn hình (UI/UX)

1. **Trang chủ (Home):**
   - Gợi ý *"Hôm nay nấu gì?"* theo khung giờ (Sáng / Trưa / Tối).
   - Nút truy cập nhanh: **Chụp nguyên liệu**, **Món nhanh 15 phút**, **Hỏi AI Chef**.
   - Tiếp tục bài học / món đang nấu dở.
2. **Khám phá & Lộ trình học (Learn & Explore):**
   - Tìm kiếm món theo tên, nguyên liệu đang có, thời gian nấu.
   - Lộ trình kỹ năng từ cơ bản đến nâng cao.
3. **Chi tiết món ăn (Recipe Detail):**
   - Ảnh món, thời gian chuẩn bị/nấu, độ khó, calo ước lượng.
   - Bộ chọn số người ăn + checklist nguyên liệu & dụng cụ cần chuẩn bị trước khi bật bếp.
   - Nút **"Bắt đầu nấu"** nổi bật.
4. **Màn hình Nấu rảnh tay (Cooking Mode):**
   - Toàn màn hình, chữ lớn dễ nhìn từ xa.
   - Hẹn giờ đếm ngược chạy song song (hỗ trợ nhiều timer cùng lúc, ví dụ vừa nấu canh vừa kho thịt).
   - Nút Mic lớn để ra lệnh chuyển bước hoặc hỏi AI Chef.
5. **Thực đơn & Đi chợ (Meal Plan & Grocery):**
   - Lịch ăn theo tuần + checklist đi chợ gom nhóm tự động.
6. **Hồ sơ & Nhật ký bếp (Profile):**
   - Khẩu vị gia đình (vùng miền, dị ứng, nguyên liệu không ăn, có trẻ nhỏ/người lớn tuổi).
   - Bộ sưu tập món yêu thích & ảnh thành phẩm đã nấu.

---

## 5. Kiến trúc kỹ thuật đề xuất (Flutter)

- **Framework:** Flutter (hỗ trợ Android & iOS từ 1 codebase).
- **Quản lý trạng thái:** `flutter_riverpod` (gọn nhẹ, dễ mở rộng).
- **Lưu trữ Offline:** `sqflite` (đã chốt ở PLAN v2) — giúp xem công thức và nấu ăn mượt mà ngay cả khi bếp không có Wi-Fi mạnh.
- **Tích hợp AI:** **Google Gemini API** (Multimodal):
  - Nhận diện ảnh tủ lạnh / nguyên liệu / thành phẩm.
  - Trả về công thức dạng JSON có cấu trúc (Structured Output) để app render thẳng thành các bước có hẹn giờ.
  - Chat giải đáp tình huống trong bếp.
- **Tính năng hỗ trợ trong bếp (Flutter Packages):**
  - `flutter_tts`: Đọc to từng bước hướng dẫn tiếng Việt.
  - `speech_to_text`: Điều khiển chuyển bước & hỏi AI bằng giọng nói.
  - `wakelock_plus`: Giữ màn hình không tắt khi đang ở chế độ nấu.
  - `flutter_local_notifications`: Báo chuông khi hết thời gian hẹn giờ nấu ăn.
  - `image_picker` / `camera`: Chụp nguyên liệu và thành phẩm.
- **Đồng bộ gia đình (Phase 2):** Firebase (Firestore + Auth) hoặc Supabase.

---

## 6. Mô hình dữ liệu cốt lõi (Data Model sơ bộ)

```text
Recipe
├── id, title, description, imageUrl
├── category (cơm nhà, bữa sáng, ăn kiêng, món cho bé...)
├── region (Bắc / Trung / Nam / Quốc tế)
├── difficulty (Dễ / Trung bình / Khó)
├── prepTimeMinutes, cookTimeMinutes, baseServings
├── ingredients: List<RecipeIngredient>
│   └── name, quantity, unit, isOptional, substituteHint
├── steps: List<CookingStep>
│   └── order, instruction, tip, durationSeconds, mediaUrl
└── nutrition (calories, protein, carbs, fat)

UserFamilyProfile
├── defaultServings
├── preferredRegion
├── allergies / dislikedIngredients
└── dietaryGoals (ít dầu, giảm cân, có trẻ nhỏ...)

CookingLog (Nhật ký bếp)
├── id, recipeId, cookedAt, photoPath
├── rating, personalNote ("lần sau bớt đường")
└── aiFeedback
```

---

## 7. Bước tiếp theo để bắt đầu

> Đã cụ thể hóa trong [PLAN.md](./PLAN.md) v2 (milestone M0–M4). Quyết định kỹ thuật và mô hình dữ liệu chuẩn xem PLAN §0 và §3 — mục 5–6 ở trên chỉ là phác thảo ban đầu (đã đổi: chốt `sqflite`, API key do người dùng nhập trong app thay vì nhúng vào APK, giọng nói kiểu bấm-để-nói, calo/ảnh món dời sau MVP).

1. Chốt **Phase 1 (MVP)** gồm các màn hình cần làm trước.
2. Tạo project Flutter trong thư mục `cooking_app`.
3. Chuẩn bị bộ dữ liệu mẫu ban đầu (~15–20 món cơm nhà Việt Nam chuẩn vị) ở định dạng JSON để test ngay.
4. Xây dựng màn hình **Chế độ Nấu rảnh tay (Step-by-step + Timer + Voice)** và tích hợp **Gemini API** cho trợ lý AI Chef.
