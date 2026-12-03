# CHECKLIST PHÁT TRIỂN & NGHIỆM THU — Bếp Nhà AI

Đánh dấu `[x]` khi đã **kiểm chứng** (chạy test / đọc code / chạy app), không phải khi "đã viết code".

## A. Definition of Done — mọi milestone
- [ ] Chỉ thay đổi file trong `cooking_app/`
- [ ] Đúng PLAN v2; mọi điểm lệch có trong báo cáo
- [ ] `flutter analyze`: 0 error, 0 warning
- [ ] `flutter test`: tất cả xanh; logic mới có test kèm ca lỗi
- [ ] `flutter build apk --debug` thành công (khi đổi pubspec/android)
- [ ] Chuỗi UI/lỗi tiếng Việt có dấu
- [ ] Widget không gọi trực tiếp sqflite/Dio/SharedPreferences/plugin
- [ ] Không key/bí mật trong code, log, git
- [ ] Báo cáo theo mẫu DEV_RULES §9

## B. Theo milestone

### M0 — Khởi tạo
- [ ] `applicationId com.personal.bepnha`, label "Bếp Nhà AI", minSdk 24
- [ ] Đủ packages PLAN §2.2; `flutter pub get` OK
- [ ] AndroidManifest đủ quyền + `<queries>` cho TTS/RecognitionService; receiver của flutter_local_notifications (scheduled + boot)
- [ ] Core library desugaring bật (yêu cầu của flutter_local_notifications)
- [ ] Info.plist có 4 khoá quyền camera/ảnh/mic/nhận giọng nói
- [ ] Theme ấm, chữ lớn; GoRouter đủ route §2.4; bottom nav 4 tab chạy được
- [ ] Đã xoá widget_test counter mặc định; build debug OK

### M1 — Dữ liệu & Kho món
- [ ] `Recipe.fromJson/toJson` round-trip; `quantity` null được hỗ trợ
- [ ] Validator: từ chối thiếu title / ingredients rỗng / steps rỗng / servings ngoài 1–20 / duration âm hoặc > 6h; tự đánh lại order; map enum lạ về mặc định (chế độ AI) — có test
- [ ] `removeDiacritics`: "Cá kho tộ" → "ca kho to", "Đậu" → "dau"; tìm "ca kho" ra Cá kho tộ; tìm theo nguyên liệu ("trung") ra món có trứng — có test
- [ ] `scaleQuantity/formatQuantity` đúng các quy tắc §3.3 (trứng 2→3 quả khi 4→6 người; 1 thìa ×1,5 = "1½ thìa"; 500 g ×0,5 = "250 g"; null giữ nguyên "vừa đủ"; dấu phẩy thập phân) — có test
- [ ] Seed 18–20 món qua validator; phân bố đủ DEV_RULES §8.4; reviewer soát ≥ 5 món
- [ ] Seed lần đầu chạy 1 lần; tăng seedVersion → cập nhật builtin, giữ yêu thích, không đụng ai_saved — có test
- [ ] Khám phá: tìm + lọc thời gian/độ khó/nguồn/yêu thích hoạt động
- [ ] Chi tiết: −/+ servings (1–12) đổi định lượng ngay; checklist; hint thay thế; nút yêu thích lưu DB; Bắt đầu nấu
- [ ] Home: gợi ý theo khung giờ (Clock inject, có test chọn buổi), món nhanh ≤ 20', yêu thích, "Tiếp tục nấu"

### M2 — Cooking Mode
- [ ] Wakelock bật khi vào / tắt khi ra
- [ ] Bước lớn, nút Trước/Sau ≥ 64dp, chữ ≥ 24sp; hiển thị đúng định lượng theo servings đã chọn
- [ ] Timer: nhiều timer song song (≤ 5), thanh mini-timer, huỷ, +1 phút
- [ ] Remaining tính từ `endAtMs` (test với Clock giả); khôi phục sau khi mở lại app, bỏ timer hết > 10' (test)
- [ ] Thông báo `zonedSchedule` đặt đúng giờ; huỷ timer huỷ thông báo; xin POST_NOTIFICATIONS khi cần; fallback inexact khi chưa có quyền exact
- [ ] Hết giờ khi đang mở app: dialog/banner + rung
- [ ] TTS tiếng Việt, công tắc tự đọc; máy không có giọng vi → báo, không crash
- [ ] Mic push-to-talk: dừng TTS trước khi nghe; `parseVoiceCommand` đủ next/previous/repeat/startTimer(số chữ & số)/askAi (test ≥ 15 câu, có/không dấu)
- [ ] Nút "Nguyên liệu (X người)" mở danh sách đã quy đổi; nhắc khi servings ≠ base
- [ ] Phiên nấu lưu khi đổi bước; Home hiện "Tiếp tục nấu"; Hoàn thành → ghi cooking_logs, xoá phiên

### M3 — AI
- [ ] Cài đặt: nhập/xoá key (ẩn ký tự), lưu secure storage, "Kiểm tra key", chọn/tải model
- [ ] Key gửi qua header, không có trong URL/log (đọc code + test bắt header)
- [ ] GeminiClient: responseSchema, timeout, map lỗi tiếng Việt, retry 1 lần khi JSON hỏng (test Dio giả)
- [ ] Ảnh nén ≤ 1024px, ≤ 4 ảnh
- [ ] Luồng quét: chưa có key → hướng dẫn; ảnh → chips sửa được → 3–5 gợi ý → "Gợi ý lại" không gửi lại ảnh → sinh công thức → Chi tiết bản nháp → Lưu / Nấu
- [ ] Công thức AI qua validator; lưu thành `ai_saved` dùng offline được; hiện trong Khám phá lọc nguồn "AI đã lưu"
- [ ] Prompt chèn hồ sơ + nguyên liệu cấm; `findAllergenConflicts` + banner cảnh báo (test)
- [ ] Hồ sơ gia đình lưu/đọc; defaultServings dùng làm giá trị mặc định ở Chi tiết
- [ ] SOS trong Cooking Mode: text / mic / ảnh; kèm ngữ cảnh bước; lỗi mạng hiển thị thân thiện
- [ ] Mất mạng / không key: các màn không-AI vẫn chạy

### M4 — Hoàn thiện
- [ ] Mọi màn có trạng thái tải/trống/lỗi
- [ ] `flutter build apk --release` thành công
- [ ] README: cách lấy Gemini API key, cài APK, giới hạn đã biết
- [ ] Danh sách kiểm thử thủ công trên máy thật (camera, mic, TTS, chuông khi tắt màn hình, quyền thông báo)

## C. Kiểm thử thủ công trên máy thật (người dùng)
- [ ] Hẹn giờ 1 phút → tắt màn hình → có chuông đúng giờ
- [ ] 2 timer chạy song song, kill app, mở lại → còn đúng thời gian
- [ ] TTS đọc tiếng Việt rõ; mic nhận "tiếp theo", "hẹn giờ năm phút"
- [ ] Chụp ảnh tủ lạnh thật → nhận diện hợp lý → nấu theo công thức AI
- [ ] Màn hình không tắt suốt khi nấu 20+ phút

## D. Phase 2 (đặc tả: `docs/PLAN_PHASE2.md`)

### M5 — Tủ lạnh & hạn dùng
- [ ] DB v2: bảng `pantry_items`, `meal_plan_entries`, `shopping_items`, cột mới ở `cooking_logs`, index; test migration v1 → v2 giữ dữ liệu
- [ ] Bottom nav 5 tab (Trang chủ · Khám phá · Thực đơn · Tủ lạnh · Hồ sơ); `/scan` vẫn mở được từ Home và Tủ lạnh; test Phase 1 vẫn xanh
- [ ] `categorizeIngredient`: ca dễ nhầm (cà chua/cá, đậu hũ/đậu que, dầu ăn/đậu, cá lóc) — test
- [ ] Tủ lạnh: thêm nhanh, chip hạn, nhóm tự đoán sửa được, hạn mặc định theo nhóm, sửa/xoá/đã dùng hết, nhãn Hết hạn/≤2 ngày
- [ ] Thông báo hạn dùng 08:00 ngày trước hạn; không đặt nếu đã qua; sửa/xoá → huỷ/đặt lại; dải id 2001+; công tắc tắt trong Cài đặt — test với Clock + FakeNotifications
- [ ] `rankRecipesByPantry`: bỏ optional + gia vị khô, ngưỡng 0,5, ưu tiên đồ sắp hết hạn, hiện "thiếu: …" — test
- [ ] "Hỏi AI gợi ý thêm" dùng `analyzeIngredients(images: [])`
- [ ] Quét AI có "Lưu vào tủ lạnh", bỏ trùng
- [ ] Home: thẻ Sắp hết hạn + Nấu được ngay

### M6 — Thực đơn tuần & Đi chợ
- [ ] Màn tuần T2→CN, đổi tuần, 3 bữa, thêm/xoá/đổi số người; "Thêm vào thực đơn" ở Chi tiết
- [ ] AI xếp lịch: gửi danh mục rút gọn (không gửi toàn bộ công thức); lọc id/ngày/bữa sai, trùng; xem trước + Áp dụng (ô trống / ghi đè có xác nhận); cảnh báo dị ứng — test lọc
- [ ] `buildShoppingList`: scale theo servings, gộp cùng tên+đơn vị, g↔kg & ml↔l, null + số, bỏ optional, nhóm, đánh dấu tủ lạnh có sẵn — test ≥ 8 ca
- [ ] Tạo lại danh sách giữ dòng manual & dòng đã tick
- [ ] Tick, thêm tay, xoá đã tick, xoá hết (xác nhận), "Đã mua xong → thêm vào tủ lạnh"
- [ ] Chia sẻ văn bản có nhóm + ☐ (share_plus)
- [ ] Món đã bị xoá khỏi thư viện vẫn hiển thị an toàn trong thực đơn

### M7 — Import, Nhật ký, Sao lưu
- [ ] Import: ảnh / văn bản / link bài viết (timeout 15s, ≤ 2 MB, chỉ text/html, JSON-LD Recipe ưu tiên) / YouTube (file_uri) / link không hỗ trợ → hướng dẫn dán văn bản — test nhận diện link + htmlToText
- [ ] `notRecipe` → thông báo; kết quả qua validator; lưu thành `user_custom` kèm `sourceUrl`
- [ ] Nhật ký: sheet sau Hoàn thành (bỏ qua được), ảnh copy vào thư mục app, sao, ghi chú, AI nhận xét; màn Nhật ký + chi tiết + sửa/xoá (xoá file ảnh)
- [ ] Chi tiết món hiện "Lần nấu gần nhất"; Home hiện số lần nấu 7 ngày
- [ ] Sao lưu: không có API key (test), đủ các phần; khôi phục Gộp/Thay thế, transaction + rollback (test với file hỏng giữa chừng), đặt lại thông báo hạn dùng
- [ ] README cập nhật tính năng Phase 2; `flutter build apk --release` OK

### Kiểm thử thủ công Phase 2 (máy thật)
- [ ] Thông báo hạn dùng lúc 08:00 (đặt hạn ngày mai rồi chỉnh giờ máy để thử)
- [ ] Chia sẻ danh sách đi chợ sang Zalo/Messenger hiển thị đúng
- [ ] Import 1 link YouTube công thức + 1 link bài viết thật
- [ ] Sao lưu → gỡ app → cài lại → khôi phục đủ dữ liệu

## E. Phase 3 (đặc tả: `docs/PLAN_PHASE3.md`)

### M8 — Lộ trình học
- [ ] Seed v2: +8 món thực hành, qua validator; nâng seed 1→2 giữ yêu thích + món AI/người dùng (test)
- [ ] `skills_vi.json`: 3 cấp, 17 kỹ năng, mỗi kỹ năng 3–5 section, 3–6 keyPoints; validator + test trên file thật (id duy nhất, levelId, order, recipe id tồn tại)
- [ ] Reviewer đọc soát ≥ 5 kỹ năng: đúng, dễ làm, an toàn thực phẩm
- [ ] DB v3 `skill_progress` + test migration v2→v3 giữ dữ liệu
- [ ] Nấu xong món thực hành → tự hoàn thành kỹ năng + SnackBar; thủ công "Tôi đã nắm được"; bỏ đánh dấu (test)
- [ ] Backfill từ cooking_logs cũ, chạy 1 lần, idempotent (test)
- [ ] Khám phá 3 tab con; `/recipes` vẫn mở tab Món ăn; test Phase 1–2 xanh
- [ ] UI: danh sách cấp + % tiến độ, khoá mềm, chi tiết bài học (section, keyPoints, nút nấu món thực hành, mẹo liên quan), Home "Bài học tiếp theo"
- [ ] Sao lưu formatVersion 2 có skillProgress; đọc được file v1 (test)

### M9 — Mẹo bếp, Thống kê, Động lực
- [ ] `tips_vi.json` ≥ 40 mẹo (mỗi nhóm ≥ 6) + ≥ 30 thay thế; validator + test file thật; reviewer soát ≥ 10 mục
- [ ] Tìm mẹo không dấu, lọc nhóm, chi tiết, liên kết kỹ năng; Hỏi AI Chef (chưa key → hướng dẫn)
- [ ] Chi tiết món: 🔄 cho nguyên liệu có mục thay thế
- [ ] Thống kê đúng §4.1: streak hiện tại/dài nhất, món chinh phục, món mới tháng, số suất, tiết kiệm ước tính — test ca biên (nửa đêm, đổi tháng/năm, chưa nấu hôm nay, log trùng ngày, món đã xoá)
- [ ] Biểu đồ 8 tuần bằng widget, không thêm gói
- [ ] Cài đặt giá ăn ngoài/tự nấu (0–1.000.000), chữ "ước tính"
- [ ] Huy hiệu §4.2 tính đúng + tiến độ (test)
- [ ] Streak trên Home
- [ ] Nhắc hằng ngày: mặc định tắt, chọn giờ, id 3001, lặp hằng ngày, tắt → huỷ (test với FakeNotifications)
- [ ] README cập nhật; `flutter build apk --release` OK

### Kiểm thử thủ công Phase 3 (máy thật)
- [ ] Cài đè bản Phase 3 lên bản cũ: 27 món, yêu thích/món đã lưu còn nguyên, kỹ năng đã nấu được backfill
- [ ] Nấu xong món thực hành → kỹ năng tự hoàn thành
- [ ] Nhắc hằng ngày đúng giờ đã chọn
