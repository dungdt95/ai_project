# Kế Hoạch Triển Khai Chi Tiết — Bếp Nhà AI (Flutter)

Tài liệu này cụ thể hóa ý tưởng trong [IDEA.md](./IDEA.md) thành lộ trình kỹ thuật, kiến trúc code, luồng AI và danh sách công việc theo từng bước để có thể bắt tay vào code và dùng thực tế nhanh nhất.

---

## 1. Phạm vi MVP (Phase 1 — Dùng được ngay sau 1–2 tuần)

Tập trung vào **4 giá trị cốt lõi dùng hàng ngày**:
1. **Kho món cơm nhà có sẵn (Offline):** 15–20 món Việt quen thuộc, quy đổi định lượng theo số người ăn.
2. **Quét ảnh nguyên liệu → AI đề xuất & sinh công thức tại chỗ (Hybrid):** Chụp ảnh tủ lạnh/nguyên liệu → chỉnh sửa nhanh nguyên liệu → chọn 1 trong 3–5 món AI gợi ý → AI sinh công thức hoàn chỉnh (có bước + hẹn giờ) → nấu ngay & lưu về máy nếu thích.
3. **Chế độ Nấu rảnh tay (Cooking Mode):** Màn hình chữ lớn luôn sáng, hẹn giờ song song ngay trong từng bước, đọc bước bằng giọng nói (TTS) và chuyển bước bằng khẩu lệnh.
4. **AI Kitchen SOS + Hồ sơ khẩu vị gia đình:** Hỏi đáp cứu nguy ngay trong lúc nấu; AI luôn bám sát khẩu vị gia đình (số người ăn, vùng miền, dị ứng, có trẻ nhỏ).

---

## 2. Luồng Hybrid AI (Quét ảnh → Sinh công thức → Nấu ngay)

```mermaid
flowchart TD
    A["Chụp 1 hoặc nhiều ảnh nguyên liệu"] --> B["AI Vision nhận diện nguyên liệu"]
    B --> C["Người dùng xem & sửa nhanh chips nguyên liệu"]
    C --> D["AI đề xuất 3-5 món phù hợp (kèm thời gian, độ khó)"]
    D --> E["Người dùng chọn 1 món"]
    E --> F["AI sinh công thức chuẩn JSON (Structured Output)"]
    F --> G["Mở thẳng màn hình Chi tiết / Chế độ Nấu rảnh tay"]
    G --> H{"Nấu xong thấy ngon?"}
    H -->|Có| I["Lưu vào SQLite (dùng offline lần sau)"]
    H -->|Không| J["Kết thúc"]
```

### Quy ước JSON Schema cho Gemini Structured Output
Để công thức do AI sinh ra tương thích 100% với **Chế độ Nấu rảnh tay** (tự gắn nút hẹn giờ, đọc từng bước, quy đổi định lượng), prompt gọi Gemini bắt buộc trả về JSON đúng schema:

```json
{
  "title": "Thịt kho trứng cút",
  "description": "Món cơm nhà đậm đà, dễ ăn cho cả gia đình.",
  "region": "Nam",
  "difficulty": "Dễ",
  "prepTimeMinutes": 15,
  "cookTimeMinutes": 35,
  "baseServings": 4,
  "ingredients": [
    {
      "name": "Thịt ba chỉ",
      "quantity": 500,
      "unit": "g",
      "isOptional": false,
      "substituteHint": "Có thể thay bằng thịt vai mềm"
    }
  ],
  "steps": [
    {
      "order": 1,
      "title": "Sơ chế & ướp thịt",
      "instruction": "Cắt thịt miếng vuông vừa ăn, ướp với hành tỏi băm, nước mắm, đường trong 15 phút.",
      "tip": "Chần thịt qua nước sôi 2 phút trước khi ướp để thịt trong và hết hôi.",
      "durationSeconds": 900
    }
  ]
}
```

---

## 3. Kiến trúc thư mục Flutter (Feature-First)

```text
cooking_app/
├── assets/
│   ├── data/
│   │   └── seed_recipes_vi.json      # 15-20 món cơm nhà mẫu
│   └── images/                       # Ảnh minh họa mặc định theo nhóm món
├── lib/
│   ├── main.dart
│   ├── app.dart                      # Theme, GoRouter, ProviderScope
│   ├── core/
│   │   ├── config/                   # API key (--dart-define), constants
│   │   ├── theme/                    # Bảng màu ấm áp, typography lớn cho bếp
│   │   ├── database/                 # SQLite helper (sqflite)
│   │   └── services/
│   │       ├── gemini_service.dart   # Vision, Suggest, Generate Recipe, SOS Chat
│   │       ├── tts_service.dart      # flutter_tts đọc tiếng Việt
│   │       ├── voice_command_service.dart # speech_to_text khẩu lệnh
│   │       └── timer_notification_service.dart
│   ├── models/
│   │   ├── recipe.dart               # Recipe, RecipeIngredient, CookingStep
│   │   ├── scan_suggestion.dart      # Kết quả Bước 1 quét ảnh
│   │   ├── family_profile.dart       # Khẩu vị gia đình
│   │   └── active_timer.dart         # Hẹn giờ đang chạy song song
│   └── features/
│       ├── home/                     # Trang chủ: Gợi ý theo buổi + Quick actions
│       ├── recipes/                  # Danh sách, tìm kiếm/lọc, chi tiết món ăn
│       ├── scan_ai/                  # Chụp ảnh → sửa chips → chọn món → sinh công thức
│       ├── cooking_mode/             # Màn hình nấu rảnh tay + multi-timer + voice + SOS
│       └── profile/                  # Hồ sơ khẩu vị gia đình & món đã lưu
└── pubspec.yaml
```

---

## 4. Packages & Quyền hệ thống cần thiết

### Packages chính (`pubspec.yaml`)
- **State & Navigation:** `flutter_riverpod`, `go_router`
- **Local Storage:** `sqflite`, `path_provider`, `shared_preferences`
- **AI (Gemini):** `google_generative_ai` (hoặc gọi REST trực tiếp qua `dio` để kiểm soát chặt `responseSchema` và timeout)
- **Camera & Ảnh:** `image_picker`, `flutter_image_compress` (nén ảnh trước khi gửi AI để nhanh và tiết kiệm băng thông)
- **Trải nghiệm trong bếp:**
  - `wakelock_plus` — giữ màn hình không tự tắt
  - `flutter_tts` — đọc hướng dẫn tiếng Việt
  - `speech_to_text` — nghe khẩu lệnh chuyển bước / hỏi AI
  - `flutter_local_notifications` — báo chuông khi hết giờ nấu (kể cả khi ẩn app)

### Quyền thiết bị cần khai báo
- **Android (`AndroidManifest.xml`):** `CAMERA`, `RECORD_AUDIO`, `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM` (hoặc `USE_EXACT_ALARM`), `INTERNET`.
- **iOS (`Info.plist`):** `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`.

---

## 5. Lộ trình triển khai chi tiết (Step-by-Step)

### Bước 1: Khởi tạo Project & Nền tảng (Ngày 1)
- [ ] Tạo project Flutter `cooking_app` trong `d:\workspace\ai_project\cooking_app`.
- [ ] Cài đặt các packages cốt lõi và cấu hình quyền Camera / Mic / Notification.
- [ ] Thiết lập `ThemeData` (tông màu ấm: cam đất / kem / xanh lá nhẹ, độ tương phản cao để dễ nhìn trong bếp) và `GoRouter` cho 5 luồng chính.
- [ ] Thiết lập cơ chế nạp `GEMINI_API_KEY` qua `--dart-define` (không hardcode trong git).

### Bước 2: Data Model & Kho công thức Offline (Ngày 2)
- [ ] Viết model `Recipe`, `RecipeIngredient`, `CookingStep`, `FamilyProfile` (có `fromJson` / `toJson`, thêm trường `source`: `builtin` | `ai_generated` | `user_custom`).
- [ ] Tạo SQLite database (`recipes`, `cooking_logs`) với `sqflite`.
- [ ] Chuẩn bị file `assets/data/seed_recipes_vi.json` gồm **15–20 món cơm nhà Việt Nam** (canh chua, thịt kho trứng, sườn xào chua ngọt, rau muống xào tỏi, đậu sốt cà chua, cá kho tộ, trứng đúc thịt...) và tự động seed vào DB ở lần mở app đầu tiên.

### Bước 3: Trang chủ, Tìm kiếm & Chi tiết món ăn (Ngày 3–4)
- [ ] **Home:** Gợi ý món theo khung giờ (Sáng/Trưa/Tối), nút nổi bật **"Quét nguyên liệu bằng AI"**, danh sách món nhanh ≤ 20 phút, món yêu thích.
- [ ] **Explore/Search:** Tìm theo tên món hoặc nguyên liệu, lọc theo thời gian nấu / độ khó / nguồn (Có sẵn / AI đã lưu).
- [ ] **Recipe Detail:**
  - Bộ chọn số người ăn (`-` / `+`) tự động nhân lại định lượng nguyên liệu theo tỷ lệ `selectedServings / baseServings`.
  - Checklist nguyên liệu (bấm tick những món đã chuẩn bị sẵn trước khi bật bếp).
  - Hiển thị mẹo thay thế nguyên liệu (`substituteHint`) khi chạm vào từng nguyên liệu.
  - Nút **"Bắt đầu nấu"** chuyển sang Cooking Mode.

### Bước 4: Chế độ Nấu rảnh tay — Cooking Mode (Ngày 5–7)
- [ ] Kích hoạt `wakelock_plus` khi vào màn hình, tự tắt khi thoát.
- [ ] Giao diện thẻ từng bước lớn (PageView hoặc nút Trước/Sau kích thước lớn dễ chạm bằng khớp tay).
- [ ] **Multi-Timer tích hợp:**
  - Nếu bước có `durationSeconds > 0`, hiện nút **"Bắt đầu hẹn giờ X phút"**.
  - Cho phép chạy nhiều hẹn giờ song song (hiển thị thanh mini-timer cố định phía trên cùng màn hình) và phát thông báo chuông khi hết giờ.
- [ ] **Giọng nói (TTS + Voice Commands):**
  - Nút bật/tắt tự động đọc bước hiện tại khi chuyển bước.
  - Nút Mic nghe khẩu lệnh tiếng Việt cơ bản: *"tiếp theo"*, *"quay lại"*, *"đọc lại"*, *"hẹn giờ"*.

### Bước 5: Tích hợp AI Gemini — Quét ảnh & AI Chef SOS (Ngày 8–10)
- [ ] Xây dựng `GeminiService` hỗ trợ 3 tác vụ chính:
  1. `analyzeIngredientsAndSuggest(List<Uint8List> images, FamilyProfile profile)` → trả về danh sách nguyên liệu nhận diện được + 3–5 món gợi ý.
  2. `generateFullRecipe(String dishName, List<String> ingredients, FamilyProfile profile)` → trả về đối tượng `Recipe` hoàn chỉnh theo JSON Schema.
  3. `askKitchenSos(Recipe currentRecipe, CookingStep currentStep, String question, {Uint8List? image})` → trả lời ngắn gọn, thực tế trong ngữ cảnh bước đang nấu.
- [ ] Xây dựng UI luồng **Scan AI (`features/scan_ai`)**:
  - Chọn chụp ảnh mới hoặc chọn từ thư viện (hỗ trợ nhiều ảnh: ngăn mát + bàn bếp).
  - Nén ảnh về tối đa ~1024px trước khi gửi để phản hồi nhanh.
  - Màn hình xác nhận nguyên liệu dạng chips (thêm/xóa nhanh) + tùy chọn nhanh (*"Nấu dưới 20 phút"*, *"Cho bé ăn được"*).
  - Chọn 1 món gợi ý → loading sinh công thức → mở thẳng Recipe Detail / Cooking Mode, kèm nút **"Lưu vào Sổ tay món nhà"**.
- [ ] Xây dựng BottomSheet **AI Chef SOS** ngay trong Cooking Mode (nhập text, nói bằng mic, hoặc chụp ảnh chảo/nồi đang nấu để hỏi cứu nguy).

### Bước 6: Hồ sơ khẩu vị gia đình (Ngày 11)
- [ ] Màn hình cấu hình `FamilyProfile`:
  - Số người ăn mặc định (ví dụ: 4 người).
  - Khẩu vị vùng miền (Bắc / Trung / Nam).
  - Nguyên liệu dị ứng hoặc không ăn (ví dụ: hải sản, đậu phộng, hành ngò).
  - Ghi chú chế độ ăn (ít dầu mỡ, ít cay, có bé 3 tuổi).
- [ ] Tự động gắn `FamilyProfile` vào mọi prompt gửi Gemini.

### Bước 7: Kiểm thử thực tế & Đóng gói dùng hàng ngày (Ngày 12–14)
- [ ] Test chạy thực tế trong bếp (kiểm tra độ dễ đọc, độ nhạy giọng nói, chuông hẹn giờ khi tắt màn hình).
- [ ] Xử lý các trạng thái lỗi mượt mà: mất mạng (fallback kho offline), AI trả JSON lỗi (retry tự động 1 lần), ảnh mờ không thấy rõ nguyên liệu.
- [ ] Build bản release APK (Android) hoặc cài qua Xcode (iOS) để dùng hàng ngày cho gia đình.

---

## 6. Kế hoạch mở rộng sau MVP (Phase 2 & Phase 3)

- **Phase 2 (Gia đình & Tiện ích tuần):**
  - Lập thực đơn tuần (Weekly Meal Plan) bằng AI + tự gom danh sách đi chợ (Shopping List).
  - Import công thức từ link YouTube/TikTok hoặc ảnh chụp sách nấu ăn.
  - Nhật ký bếp nhà: chụp ảnh thành phẩm + AI nhận xét & ghi chú điều chỉnh cho lần sau.
  - Đồng bộ gia đình (Firebase / Supabase) để vợ/chồng cùng xem thực đơn & danh sách đi chợ.
- **Phase 3 (Học nấu ăn bài bản):**
  - Lộ trình học theo cấp độ (Skill Tree: sơ chế → luộc/xào → kho/hầm → mâm cơm 30 phút).
  - Thống kê chuỗi ngày tự nấu ăn (streak) và ước lượng chi phí tiết kiệm được.

---

## 7. Rủi ro kỹ thuật & Cách xử lý

| Rủi ro | Cách giảm thiểu ngay từ đầu |
| :--- | :--- |
| AI nhận diện nhầm nguyên liệu trong ảnh mờ | Luôn có bước **Xác nhận chips nguyên liệu** trước khi sinh công thức |
| AI sinh công thức sai định dạng JSON | Dùng Gemini Structured Output (`responseMimeType: application/json` + `responseSchema`) + parse an toàn có retry |
| Môi trường bếp ồn (máy hút mùi, tiếng xào) khó nhận giọng nói | Thiết kế **nút bấm to** song song với giọng nói, không phụ thuộc 100% vào mic |
| Ảnh chụp dung lượng lớn gửi AI bị chậm | Nén ảnh về cạnh lớn nhất `1024px`, chất lượng `75–80%` trước khi gửi |
| Lộ API Key khi push lên Git | Đọc từ `--dart-define=GEMINI_API_KEY=...` và ignore file `.env` trong `.gitignore` |
