# Kế Hoạch Triển Khai — Bếp Nhà AI (Flutter) — v2

Cụ thể hóa [IDEA.md](./IDEA.md). Đây là **đặc tả chuẩn** cho việc phát triển; quy tắc ở [DEV_RULES.md](./DEV_RULES.md), tiêu chí nghiệm thu ở [DEV_CHECKLIST.md](./DEV_CHECKLIST.md).

---

## 0. Thay đổi so với v1 (kết quả review)

| # | Vấn đề ở v1 | Quyết định v2 |
|---|---|---|
| 1 | API key nạp bằng `--dart-define` → **bị nhúng vào APK** (giải nén là đọc được), đổi key phải build lại. | **BYOK**: người dùng nhập Gemini API Key trong màn Cài đặt, lưu bằng `flutter_secure_storage`. Gửi key qua header `x-goog-api-key`, **không** đặt trong query `?key=` (tránh lọt vào log). |
| 2 | Hẹn giờ dùng `Timer` của Dart → app bị đưa xuống nền / tắt màn hình là **chết đồng hồ**, không có chuông. | Timer lưu mốc **`endAtMs` (epoch ms)**, thời gian còn lại = `endAt − now` (không đếm tick). Mỗi timer đặt sẵn 1 thông báo `zonedSchedule` đúng giờ kết thúc; huỷ timer = huỷ thông báo. Lưu danh sách timer để khôi phục khi mở lại app. |
| 3 | "Ra lệnh giọng nói liên tục" — `speech_to_text` chỉ nghe vài giây/lần, bếp ồn, mic thu lại chính giọng TTS. | **Push-to-talk**: bấm nút Mic to → nghe 1 câu lệnh → dừng. Dừng TTS trước khi nghe. Nút bấm luôn là đường chính, giọng nói là phụ. Không làm wake-word. |
| 4 | Định lượng `quantity` luôn là số; nhân tuyến tính mọi thứ. Thực tế có "muối vừa đủ", "1 quả trứng" (không thể ra 1,33 quả). | `quantity` **nullable** (null = "vừa đủ/tùy khẩu vị", không nhân). Làm tròn theo loại đơn vị (§3.3). |
| 5 | Trang chủ gợi ý theo Sáng/Trưa/Tối nhưng model **không có** trường bữa ăn. | Thêm `mealTypes: [breakfast, lunch, dinner]`. |
| 6 | IDEA nói drift/hive/isar, PLAN nói sqflite — chưa chốt. | Chốt **`sqflite`**: bảng `recipes` có cột chỉ mục + cột `data_json` chứa toàn bộ recipe. Test bằng `sqflite_common_ffi`. |
| 7 | Tìm kiếm tiếng Việt: gõ "ca kho" phải ra "Cá kho tộ". | Lưu cột `search_text` đã **bỏ dấu + chữ thường** (tên món + nguyên liệu); so khớp trên chuỗi bỏ dấu. |
| 8 | Phase 1 quá rộng cho 1–2 tuần, chưa chia milestone, chưa có tiêu chí nghiệm thu. | Chia **M0–M4** (§5), mỗi milestone có checklist; "calo ước lượng" và ảnh món **dời khỏi MVP** (AI ước calo không tin cậy; ảnh dùng icon/màu theo nhóm món). |
| 9 | Kết quả AI không được kiểm tra; profile có dị ứng nhưng không có chốt chặn. | Mọi JSON AI qua `RecipeValidator` (§3.4). Sau khi sinh công thức, **đối chiếu nguyên liệu với danh sách dị ứng** (so khớp bỏ dấu) → hiện cảnh báo đỏ nếu trùng. |
| 10 | Model Gemini cứng. | Model chọn trong Cài đặt, có nút tải danh sách model (ListModels). Mặc định giống app `music_player`. |
| 11 | Cập nhật kho món có sẵn ở bản sau sẽ đè/mất dữ liệu người dùng. | Seed có `seedVersion`; chỉ ghi đè bản ghi `source = builtin`; **không** đụng `ai_saved`/`user_custom`; giữ cờ yêu thích. |
| 12 | Không xử lý "món đang nấu dở". | Lưu phiên nấu `{recipeId, stepIndex, servings, updatedAt}`; Home hiện "Tiếp tục nấu" nếu < 12 giờ. |
| 13 | iOS: phát triển trên Windows, không build được iOS. | MVP **Android-first**. Vẫn khai báo `Info.plist` nhưng không nghiệm thu iOS. |

---

## 1. Phạm vi MVP (Phase 1)

1. **Kho món cơm nhà offline** (18–20 món), tìm/lọc, quy đổi định lượng theo số người, yêu thích.
2. **Chế độ Nấu rảnh tay**: chữ lớn, màn hình luôn sáng, nhiều hẹn giờ song song có chuông kể cả khi tắt màn hình, đọc bước (TTS), lệnh giọng nói push-to-talk.
3. **AI (Gemini, BYOK)**: chụp ảnh nguyên liệu → sửa chips → 3–5 món gợi ý → sinh công thức JSON → nấu ngay / lưu vào "Sổ tay món nhà"; **AI Chef SOS** hỏi đáp trong lúc nấu (text, có thể kèm ảnh).
4. **Hồ sơ khẩu vị gia đình** gắn vào mọi prompt.

Ngoài phạm vi MVP: thực đơn tuần, đi chợ, tồn kho, import link video, nhật ký ảnh, đồng bộ, skill tree, calo, iOS release.

App **phải dùng được hoàn toàn không cần API key / không mạng** (trừ các nút AI, khi đó hiện hướng dẫn nhập key hoặc thông báo mất mạng).

---

## 2. Kiến trúc

### 2.1 Thông tin project
- Thư mục: `D:\workspace\ai_project\cooking_app` (tài liệu ở `docs/`).
- Tên hiển thị: **Bếp Nhà AI**; `applicationId`: `com.personal.bepnha`; Dart package: `cooking_app`.
- Android `minSdk 24`, `compileSdk ≥ 37` (yêu cầu của flutter_local_notifications 23 / androidx.core 1.19), `targetSdk` theo mặc định Flutter.
- Flutter 3.47 (máy dev), Dart null-safety.

### 2.2 Packages (chỉ những gói này; thêm gói khác phải ghi lý do trong báo cáo)
| Nhóm | Gói |
|---|---|
| State / điều hướng | `flutter_riverpod`, `go_router` |
| Lưu trữ | `sqflite`, `path`, `path_provider`, `shared_preferences`, `flutter_secure_storage` |
| Mạng / AI | `dio` (REST Gemini, không dùng SDK `google_generative_ai`) |
| Ảnh | `image_picker`, `flutter_image_compress` |
| Trong bếp | `wakelock_plus`, `flutter_tts`, `speech_to_text`, `flutter_local_notifications`, `timezone`, `flutter_timezone` |
| Tiện ích | `uuid`, `intl` |
| Dev | `flutter_lints`, `sqflite_common_ffi` (test), `mocktail` (tuỳ chọn) |

### 2.3 Cấu trúc thư mục (feature-first)
```text
cooking_app/
├── docs/                         # IDEA, PLAN, DEV_RULES, DEV_CHECKLIST
├── assets/data/seed_recipes_vi.json
├── lib/
│   ├── main.dart / app.dart      # ProviderScope, MaterialApp.router, theme
│   ├── core/
│   │   ├── theme/                # màu ấm, chữ lớn, tương phản cao
│   │   ├── router/               # GoRouter
│   │   ├── utils/                # vn_text.dart (bỏ dấu), quantity_format.dart, clock.dart
│   │   ├── database/             # app_database.dart (sqflite, migration)
│   │   ├── services/             # tts_service, voice_command_service, timer_notification_service, wakelock_service
│   │   └── ai/                   # gemini_client, ai_settings, prompts, schemas
│   ├── models/                   # recipe.dart, family_profile.dart, active_timer.dart, scan_result.dart, cooking_session.dart
│   ├── data/                     # recipe_repository, seed_loader, profile_repository, timer_repository
│   └── features/
│       ├── home/  recipes/  cooking_mode/  scan_ai/  profile/  settings/
└── test/                         # unit test cho logic
```
Phân lớp: `features/*` (widget + controller Riverpod) → `data/*` (repository) → `core/database`, `core/ai`. **Widget không gọi trực tiếp sqflite / Dio / plugin.**

### 2.4 Điều hướng
`/` Home · `/recipes` Khám phá · `/recipes/:id` Chi tiết · `/cook/:id?servings=` Nấu · `/scan` Quét AI · `/profile` Hồ sơ · `/settings` Cài đặt AI.
Bottom nav 4 tab: Trang chủ · Khám phá · Quét AI · Hồ sơ. Recipe chưa lưu (AI vừa sinh) truyền qua `extra`/provider tạm, id dạng `draft-<uuid>`.

---

## 3. Dữ liệu

### 3.1 Model `Recipe` (JSON là dạng lưu trong `data_json` và dạng seed)
```json
{
  "id": "builtin-thit-kho-trung",
  "schemaVersion": 1,
  "source": "builtin",               // builtin | ai_saved | user_custom
  "title": "Thịt kho trứng",
  "description": "Món cơm nhà đậm đà.",
  "category": "man",                 // man | canh | xao | sang | trang_mieng | khac
  "region": "nam",                   // bac | trung | nam | chung
  "difficulty": "easy",              // easy | medium | hard
  "mealTypes": ["lunch", "dinner"],  // breakfast | lunch | dinner
  "tags": ["cho_be"],
  "prepTimeMinutes": 15,
  "cookTimeMinutes": 45,
  "baseServings": 4,
  "ingredients": [
    {"name": "Thịt ba chỉ", "quantity": 500, "unit": "g", "isOptional": false, "substituteHint": "Thịt nạc vai"},
    {"name": "Muối", "quantity": null, "unit": "vừa đủ", "isOptional": false, "substituteHint": null}
  ],
  "steps": [
    {"order": 1, "title": "Ướp thịt", "instruction": "...", "tip": "...", "durationSeconds": 900}
  ],
  "createdAtMs": 0
}
```
- `durationSeconds = 0` nghĩa là bước không hẹn giờ.
- Nhãn tiếng Việt (Món mặn, Dễ, Miền Nam…) do UI map từ mã; không lưu nhãn.
- `isFavorite` **không** nằm trong JSON mà ở cột riêng (để cập nhật seed không mất yêu thích).

### 3.2 SQLite (`bepnha.db`, `version = 1`)
```sql
recipes(id TEXT PK, source TEXT, title TEXT, search_text TEXT, category TEXT,
        difficulty TEXT, total_minutes INTEGER, meal_types TEXT,  -- "breakfast,lunch"
        is_favorite INTEGER DEFAULT 0, data_json TEXT, created_at_ms INTEGER, updated_at_ms INTEGER)
cooking_logs(id INTEGER PK AUTOINCREMENT, recipe_id TEXT, cooked_at_ms INTEGER, servings INTEGER)
```
- `search_text` = `removeDiacritics(lower(title + ' ' + tên nguyên liệu))`, `đ → d`.
- Seed: `shared_preferences['seed_version']` < `seedVersion` trong file → upsert các món builtin (giữ `is_favorite`), xoá builtin không còn trong file. Chạy trong 1 transaction.

### 3.3 Quy đổi & hiển thị định lượng (`scaleQuantity`, `formatQuantity`)
- `factor = servings / baseServings`; servings cho phép 1–12.
- `quantity == null` → không nhân, hiển thị nguyên `unit` ("Muối: vừa đủ").
- Đơn vị đếm được (`quả, củ, tép, trái, cây, lát, miếng, bó, nhánh, con, chén, bát, ổ, cái`) → làm tròn 0,5, tối thiểu 0,5.
- `g, ml` → < 20: làm tròn 1; < 100: làm tròn 5; còn lại làm tròn 10. `kg, l` → 2 chữ số thập phân, bỏ số 0 thừa.
- `thìa, muỗng, thìa canh, thìa cà phê, muỗng canh, muỗng cà phê` → làm tròn 0,25; hiển thị phân số `¼ ½ ¾` (ví dụ `1½ thìa`).
- Đơn vị khác → 1 chữ số thập phân. Dấu thập phân là dấu phẩy (`1,5 kg`).

### 3.4 `RecipeValidator` (dùng cho seed, AI, và dữ liệu đọc từ DB)
Lỗi (từ chối): thiếu `title`; `ingredients` hoặc `steps` rỗng; `baseServings` ngoài 1–20; `durationSeconds` âm hoặc > 6 giờ; `quantity` âm; mã enum lạ (với AI: map về giá trị mặc định thay vì từ chối — `category→khac`, `region→chung`, `difficulty→medium`, `mealTypes` rỗng → `[lunch, dinner]`).
Tự sửa: đánh lại `order` 1..n theo thứ tự mảng; cắt khoảng trắng; bỏ nguyên liệu tên rỗng.
Lỗi trả về `RecipeFormatException(path, message)` tiếng Việt, không ném `TypeError`.

### 3.5 Hồ sơ & cài đặt
- `FamilyProfile {defaultServings (1–12, mặc định 4), region, allergies: List<String>, dislikes: List<String>, hasKids, hasElderly, dietNote}` → `shared_preferences` (JSON).
- `AiSettings {model}` → `shared_preferences`; **API key** → `flutter_secure_storage`.

---

## 4. Thiết kế các luồng chính

### 4.1 Cooking Mode
- Vào màn: bật wakelock; thoát: tắt wakelock, dừng TTS, dừng nghe mic.
- PageView các bước + 2 nút Trước/Sau cao ≥ 64dp. Chữ hướng dẫn ≥ 24sp. Bước cuối có nút **"Hoàn thành"** → ghi `cooking_logs`, xoá phiên nấu, nếu là bản nháp AI thì hỏi "Lưu vào Sổ tay món nhà?".
- Phần đầu màn: thanh mini-timer các hẹn giờ đang chạy (tên bước + mm:ss), chạm để huỷ / +1 phút.
- Bước có `durationSeconds > 0` → nút "Hẹn giờ X phút". Hết giờ khi app đang mở: dialog/banner + rung + chuông hệ thống; khi app ở nền: thông báo đã đặt sẵn.
- TTS: công tắc "Tự đọc"; ngôn ngữ `vi-VN`; nếu máy không có giọng tiếng Việt → thông báo 1 lần, không crash.
- Mic (push-to-talk): dừng TTS → nghe tối đa 5 giây, locale `vi_VN` → `parseVoiceCommand(text)`:
  - `next`: "tiếp", "tiếp theo", "bước sau", "xong", "sang bước"
  - `previous`: "quay lại", "lùi lại", "bước trước"
  - `repeat`: "đọc lại", "nhắc lại", "lặp lại"
  - `startTimer(seconds?)`: "hẹn giờ", "bấm giờ", "đặt giờ" + số (chữ số hoặc "một…mười", "mười lăm", "hai mươi", "ba mươi") + "phút"/"giây"; không có số → dùng thời lượng của bước hiện tại
  - còn lại → `askAi(text)` (mở SOS với câu hỏi đó; nếu chưa có key → báo).
  So khớp trên chuỗi bỏ dấu, chữ thường.
- Phiên nấu lưu mỗi lần đổi bước. Bản nháp AI (`draft-…`, chưa lưu) **không** lưu phiên nấu dở; nấu xong hỏi "Lưu vào Sổ tay món nhà?" — Lưu → id `ai-<uuid>` và ghi cooking log; Không lưu → không ghi log.
- Lời hướng dẫn trong bước có ghi lượng cố định theo `baseServings`. Khi `servings ≠ baseServings`: hiện dòng nhắc "Lượng trong hướng dẫn tính cho N người" + nút **"Nguyên liệu (X người)"** mở bottom sheet danh sách nguyên liệu đã quy đổi. Nút này luôn có ở Cooking Mode.

### 4.2 Hẹn giờ (`TimerController` + `TimerNotificationService`)
- `ActiveTimer {id, recipeId, label, stepOrder, durationSeconds, endAtMs, notificationId}`; tối đa 5 timer.
- `remaining = max(0, endAtMs − clock.nowMs())`; UI làm mới bằng `Ticker`/`Timer.periodic(1s)` chỉ để vẽ lại.
- Start: tính `endAtMs`, `zonedSchedule` thông báo (channel `cooking_timer`, importance max, âm thanh mặc định phát theo luồng **báo thức** `AudioAttributesUsage.alarm`; lưu ý thuộc tính channel không đổi được sau khi đã cài app — muốn đổi phải dùng channel id mới). Android 13+: xin `POST_NOTIFICATIONS` lúc bấm hẹn giờ lần đầu. Exact alarm: dùng `SCHEDULE_EXACT_ALARM`; nếu chưa được cấp → `inexactAllowWhileIdle` + hiện gợi ý mở cài đặt (không chặn người dùng).
- Danh sách timer lưu `shared_preferences`; mở app lại → bỏ timer đã hết > 10 phút, còn lại khôi phục.

### 4.3 Gemini (`GeminiClient` qua Dio)
- Endpoint `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent`, header `x-goog-api-key`.
- `generationConfig: {responseMimeType: "application/json", responseSchema: ..., temperature: 0.4}` cho tác vụ JSON.
- Timeout: kết nối 20s, nhận 90s. Lỗi → `AiException` thông điệp tiếng Việt (mất mạng, key sai 400/401/403, 404 model, 429 hạn mức, 5xx). JSON hỏng / không qua validator → **thử lại đúng 1 lần**, sau đó báo lỗi.
- Ảnh: `flutter_image_compress` cạnh dài ≤ 1024px, JPEG 75, tối đa 4 ảnh, gửi `inline_data` base64.
- Ba tác vụ (`RecipeAiService`):
  1. `analyzeIngredients(images, profile)` → `ScanResult {ingredients: List<String>, suggestions: [{name, reason, totalMinutes, difficulty}]}` (3–5 gợi ý).
  2. `generateRecipe(dishName, ingredients, servings, profile, options)` → `Recipe` (`source` tạm = `ai_saved` khi lưu, `id = draft-<uuid>` khi chưa lưu).
  3. `askSos(recipe, stepIndex, question, image?)` → text ngắn (≤ 120 từ), tiếng Việt.
- Prompt luôn kèm: hồ sơ gia đình, yêu cầu "trả lời tiếng Việt, định lượng hệ mét/thìa Việt Nam, món nhà làm được", và **"KHÔNG dùng các nguyên liệu: <dị ứng + không ăn>"**. SOS kèm: tên món, bước hiện tại, nguyên liệu. Câu hỏi liên quan sức khoẻ trẻ em/dị ứng: AI phải nhắc tham khảo chuyên gia.
- Sau khi sinh công thức: `findAllergenConflicts(recipe, profile)` (so khớp bỏ dấu, chứa chuỗi) → nếu có, hiện banner cảnh báo ở Chi tiết món.
- Prompt và schema để trong `core/ai/prompts.dart`, `core/ai/schemas.dart`.

### 4.4 Luồng Quét AI
Chưa có key → màn hướng dẫn + nút "Nhập API Key" (sang Cài đặt). Chọn ảnh (camera / thư viện, nhiều ảnh) → loading "Đang nhận diện…" → chips nguyên liệu (xoá, thêm bằng ô nhập) + gợi ý món → tuỳ chọn nhanh (Dưới 20 phút / Cho bé / Ít dầu mỡ) → nút "Gợi ý lại" (gọi lại tác vụ 1 chỉ với text nguyên liệu, không gửi lại ảnh — tác vụ 1 nhận `images` có thể rỗng + `ingredients`) → chọn món → loading "Đang soạn công thức…" → Chi tiết món (bản nháp) có nút **Lưu** và **Bắt đầu nấu**.

---

## 5. Milestones

### M0 — Khởi tạo (nền tảng)
`flutter create --org com.personal --project-name cooking_app` trong `cooking_app/` (giữ `docs/`), sửa `applicationId` → `com.personal.bepnha`, label "Bếp Nhà AI". Thêm packages §2.2, quyền Android (`INTERNET, CAMERA, RECORD_AUDIO, POST_NOTIFICATIONS, SCHEDULE_EXACT_ALARM, RECEIVE_BOOT_COMPLETED, VIBRATE`, `<queries>` cho `android.speech.RecognitionService` và `android.intent.action.TTS_SERVICE`), cấu hình `flutter_local_notifications` (core library desugaring), `Info.plist` 4 khoá quyền. Theme, router, khung 4 tab, `.gitignore`. Xoá test counter mặc định.

### M1 — Dữ liệu & Kho món
Models + `RecipeValidator` + `vn_text` + `quantity_format` + DB + seed loader + repository + **seed 18–20 món** + Khám phá (tìm, lọc thời gian ≤15/≤30/≤60, độ khó, nguồn, yêu thích) + Chi tiết (servings −/+, checklist nguyên liệu tạm thời trong phiên, hint thay thế, yêu thích, Bắt đầu nấu) + Home (gợi ý theo khung giờ: 5–10h sáng, 10–14h trưa, còn lại tối; món nhanh ≤ 20 phút; yêu thích; Tiếp tục nấu).

### M2 — Cooking Mode
§4.1 + §4.2 đầy đủ (TTS, voice, multi-timer, thông báo, wakelock, phiên nấu, cooking log).

### M3 — AI
Cài đặt AI (key, model, nút "Kiểm tra key" gọi ListModels, nút tải danh sách model), Hồ sơ gia đình, `GeminiClient` + `RecipeAiService` + luồng Quét AI §4.4 + SOS bottom sheet trong Cooking Mode (text, mic, ảnh) + Lưu vào Sổ tay + cảnh báo dị ứng.

### M4 — Hoàn thiện
Trạng thái lỗi/trống/đang tải cho mọi màn; build `flutter build apk --release` (ký bằng debug key nếu không có `key.properties`; tên file đầu ra `BepNhaAI.apk` nếu cấu hình được); README hướng dẫn lấy API key và cài APK; danh sách kiểm thử thủ công.

---

## 6. Rủi ro & giảm thiểu

| Rủi ro | Giảm thiểu |
|---|---|
| AI nhìn nhầm nguyên liệu | Luôn có bước xác nhận chips trước khi sinh công thức |
| AI trả JSON sai / thiếu | `responseSchema` + `RecipeValidator` + retry 1 lần |
| AI gợi ý nguyên liệu gây dị ứng | Prompt cấm + kiểm tra hậu kỳ + banner cảnh báo |
| Bếp ồn, nhận giọng kém | Push-to-talk, nút bấm to luôn có |
| Timer chết khi tắt màn hình | Mốc `endAtMs` + thông báo đặt trước |
| Máy không có giọng TTS / STT tiếng Việt | Kiểm tra khả dụng, báo nhẹ nhàng, app vẫn dùng được |
| Lộ API key | BYOK + secure storage + header, không log key, không commit `.env` |
| Định lượng seed sai | Reviewer đọc soát ngẫu nhiên ≥ 5 món |
