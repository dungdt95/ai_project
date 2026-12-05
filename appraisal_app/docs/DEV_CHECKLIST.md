# CHECKLIST PHÁT TRIỂN & NGHIỆM THU — Giám Định AI

Đánh dấu `[x]` khi đã **kiểm chứng** (chạy test / đọc code / chạy app), không phải khi "đã viết code".

## A. Definition of Done — mọi milestone
- [ ] Chỉ thay đổi file trong `appraisal_app/`
- [ ] Đúng PLAN; mọi điểm lệch có trong báo cáo
- [ ] `flutter analyze`: 0 error, 0 warning
- [ ] `flutter test`: xanh; logic mới có test kèm ca lỗi
- [ ] `flutter build apk --debug` OK (khi đổi pubspec/android)
- [ ] Chuỗi UI/lỗi tiếng Việt có dấu; không có "chứng nhận"/"100%"/"đảm bảo"
- [ ] Widget không gọi trực tiếp sqflite/Dio/SharedPreferences/File/plugin
- [ ] Không key/bí mật trong code, log, git, backup, PDF

## B. Theo milestone

### M0 — Khởi tạo
- [x] `applicationId com.personal.giamdinh`, label "Giám Định AI", minSdk 24
- [x] Packages theo PLAN §2.2 (ghi phiên bản); `flutter pub get` OK
- [x] Router đủ route §2.4 (v2), bottom nav + FAB chạy; đã xoá test counter mặc định
- [x] `GeminiClient`/`SecureKeyStore`/`AiSettings` đã sao chép, test chạy
- [x] `docs/SPIKE.md`: (a) schema bước 1 với ảnh cây/con vật/áo; (b) schema bước 2 có module tuỳ chọn; (c) grounding + schema dùng chung được không
- [x] `.gitignore` có key.properties, *.jks, *.keystore, .env

### M1 — Dữ liệu & chụp ảnh
- [x] Migration v1 tạo đủ 4 bảng (items, checks, check_photos, chat_messages); test bằng sqflite_common_ffi
- [x] Model round-trip JSON; dữ liệu sai kiểu → exception tiếng Việt
- [x] `foldVietnamese`: "Trầu bà lá xẻ" → "trau ba la xe"; "Đuôi" → "duoi"; tìm "trau ba" ra hồ sơ — có test
- [x] `categories.json` đủ 4 danh mục, ô ảnh + câu hỏi đúng PLAN §3.3; validator bắt id trùng / module lạ / thiếu ô bắt buộc / choice không có options — có test
- [x] Chất lượng ảnh: fixture nét/mờ/tối/lóa cho đúng issue — có test
- [x] Ảnh lưu đã xoá EXIF GPS — có test bằng fixture có GPS
- [x] Xử lý ảnh chạy ngoài UI isolate
- [x] Form câu hỏi sinh từ JSON (choice/multi/text/bool), tất cả tuỳ chọn
- [x] Nháp (ảnh + câu trả lời) tự lưu (test tích hợp); [ ] tắt app mở lại – thử máy thật
- [x] Xoá hồ sơ xoá cả thư mục ảnh; có xác nhận

### M2 — AI
- [x] `schema_builder`: chỉ chứa module đang bật — có test cho 4 danh mục + clothing bật/tắt authenticity
- [x] Validator: enum lạ → giá trị an toàn; thiếu summary/module bắt buộc → lỗi; photoIndex ngoài phạm vi → null — có test
- [x] `ResultPolicy` — có test từng luật §4.6: thiếu ảnh (1 / ≥2 ô), fail→suspicious, not_visible>50%, issue high→unhealthy, critical→urgent, triệu chứng khó thở/chảy máu→urgent, lọc cụm từ cấm (ăn được, liều…), possiblyDangerous→warning
- [x] Retry JSON hỏng đúng 1 lần; Huỷ hoạt động; lỗi giữ nguyên ảnh + câu trả lời
- [x] Giới hạn ảnh (≤3 / ≤8, ≤1600px); nhãn "Ảnh i: <ô>" gửi kèm
- [x] Đổi danh mục sau bước 1 có hỏi; ô đề xuất thêm vào màn chụp
- [x] `isAnalyzable=false` hiện lý do, không lưu kết quả
- [x] Banner khẩn cấp / nguy hiểm ở đầu kết quả; miễn trừ trách nhiệm đúng theo danh mục
- [x] Không key → dẫn sang Cài đặt; key sai / hết hạn mức / mất mạng → thông báo đúng

### M3 — Theo dõi & P1
- [ ] Kiểm tra lại: câu trả lời lần trước làm mặc định; bỏ qua bước 1 nếu cùng danh mục
- [ ] Module comparison chỉ có khi có check trước; gửi kèm đúng 1 ảnh toàn cảnh trước
- [ ] Dòng thời gian đúng thứ tự; xem ảnh cùng ô qua các lần
- [ ] Tìm kiếm bỏ dấu, lọc danh mục/trạng thái/yêu thích; sửa thông tin cập nhật `search_text`
- [ ] Parse giá: JSON sạch / có rác / không có JSON / low > high / số âm — có test
- [ ] Không ước giá khi `likely_fake` hoặc nhận dạng < 50
- [ ] Hỏi đáp giữ ngữ cảnh; ảnh đính kèm lưu vào hồ sơ; vẫn áp dụng luật an toàn

### M4 — Xuất & hoàn thiện
- [ ] PDF tiếng Việt có dấu, có ảnh, ngữ cảnh, kết quả theo module, miễn trừ trách nhiệm
- [ ] Backup → khôi phục round-trip (DB + ảnh) — có test; manifest sai → báo lỗi, không ghi đè
- [ ] Backup không chứa API key
- [ ] Build release split-per-abi OK

## C. QA máy thật (Android)
- [ ] Chụp bằng camera + chọn từ thư viện (Photo Picker) đều OK
- [ ] Trọn luồng 3 danh mục: 1 cây có lá vàng/đốm, 1 thú cưng, 1 áo có mác + nhãn giặt; thêm 1 lần "Khác"
- [ ] Cây: không có câu nào gợi ý ăn/uống/làm thuốc; có cảnh báo độc với chó/mèo khi phù hợp
- [ ] Động vật: chọn triệu chứng "khó thở" → banner khẩn cấp; không có tên thuốc/liều
- [ ] Kiểm tra lại cùng cây sau vài ngày → có so sánh + dòng thời gian
- [ ] Ảnh mờ thật được cảnh báo; ảnh tốt không bị cảnh báo nhầm
- [ ] Tắt mạng giữa chừng → báo lỗi, ảnh + câu trả lời còn nguyên
- [ ] Đưa app xuống nền khi đang phân tích không crash
- [ ] Chia sẻ PDF qua Zalo/Drive mở được
