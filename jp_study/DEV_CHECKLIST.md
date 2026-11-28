# CHECKLIST PHÁT TRIỂN & NGHIỆM THU — JP Study

Đánh dấu `[x]` khi đã **kiểm chứng** (không phải khi "đã viết code"). Reviewer điền cột ghi chú.

## A. Checklist chung cho MỌI task (Definition of Done)
- [ ] Chỉ thay đổi file trong `jp_study/`
- [ ] Đúng đặc tả v1.1; mọi điểm lệch đã ghi trong báo cáo
- [ ] `analyze` sạch (0 error, 0 warning; info phải có lý do)
- [ ] Test mới cho logic, có ca lỗi; toàn bộ test xanh
- [ ] Chuỗi hiển thị/thông báo lỗi tiếng Việt, rõ nguyên nhân
- [ ] Không đọc cả file lớn vào RAM; không gọi mạng ngoài luồng Drive/backup
- [ ] Không bí mật/keystore trong repo; `.gitignore` cập nhật
- [ ] Báo cáo theo mẫu DEV_RULES §7, dán output kiểm tra thật

## B. Theo milestone

### M0 — jpack_core, Builder, gói mẫu
- [ ] M0.1 Cấu trúc thư mục đúng §1.1; `.gitignore` có `dist/`, `build/`, `.dart_tool/`, `node_modules/`
- [ ] M0.2 Model đủ 7 loại (manifest, lesson, vocab, kanji, grammar, exam, passage/question 4 kiểu)
- [ ] M0.2 Validator bắt được: uid sai regex, uid trùng, ref thiếu file, ref có `..`/tuyệt đối, tham chiếu chéo hỏng, ruby sai, `pack_type` sai, tổng max nhóm ≠ 180, câu không thuộc nhóm/section hợp lệ, `correct_index` ngoài phạm vi, `correct_order` không phải hoán vị
- [ ] M0.2 Thông báo lỗi có dạng `<file> <jsonPath>: <lý do>`
- [ ] M0.2 Scoring: công thức §2.4; test N5 đỗ, N5 liệt nhóm Ngôn ngữ, N3 tổng 110 + Nghe 15 → TRƯỢT, câu bỏ trống = sai, `points` ≠ 1
- [ ] M0.2 Ruby parser: `{毎朝|まいあさ}パン` → segment đúng; chuỗi không ruby; ngoặc lỗi → lỗi; hàm `stripRuby()` / `toKana()`
- [ ] M0.3 `docs/JPACK_SPEC.md` khớp validator
- [ ] M0.4 `validate` / `build` / `catalog` chạy trên Windows; exit code ≠ 0 khi lỗi; counts tự tính; media STORE; tên file đúng mẫu
- [ ] M0.4 File build ra được validator đọc lại thành công (round-trip test)
- [ ] M0.5 `gen_audio.mjs --dry-run` liệt kê đúng; chạy thật không ghi đè; text ví dụ đã bỏ ruby
- [ ] M0.6 Gói mẫu đủ số lượng, < 5 MB, `validate` sạch, nội dung N5 chuẩn (reviewer đọc soát ngẫu nhiên ≥ 15 mục)

### M1 — App khung, DB, Pack Manager
- [ ] M1.1 `applicationId com.personal.jpstudy`, minSdk 24, targetSdk 35; `flutter build apk --debug` OK
- [ ] M1.1 `RubyText` hiển thị furigana trên chữ Hán; tắt furigana toàn cục hoạt động
- [ ] M1.2 2 file DB riêng biệt; DAO test in-memory; `Clock` inject
- [ ] M1.3 Cài gói mẫu từ file; cập nhật v1.0.1 (sửa 2 nghĩa, bớt 1 từ) → `srs_cards` nguyên vẹn (test)
- [ ] M1.3 Gói hỏng (JSON lỗi / zip-slip / thiếu media / uid thuộc gói khác) → từ chối, rollback, không rác (test)
- [ ] M1.3 Dọn `__staging`/`__old`/file tạm khi khởi động (test)
- [ ] M1.4 Pack Manager: bật/tắt ẩn nội dung khỏi học, xoá gói xoá media + dữ liệu content nhưng giữ progress
- [ ] M1.5 Drive: duyệt đệ quy thư mục con, lọc `.jpack`, bỏ file trong thùng rác, trạng thái Chưa tải/Đã cài/Có bản mới, kiểm md5, huỷ tải được (test với HTTP giả)
- [ ] M1.5 `docs/GOOGLE_CLOUD_SETUP.md` đủ bước SHA-1 debug/release, Test users, scope

### M2 — Học
- [ ] Danh sách bài theo gói đang bật; chi tiết từ đủ trường; audio phát từ file cục bộ
- [ ] Flashcard thêm thẻ vào `srs_cards` (không trùng nếu thêm 2 lần)
- [ ] Ngữ pháp: cấu trúc, so sánh, ví dụ có ruby
- [ ] Bài tập `mcq`, `star_order` chấm đúng (widget test star_order)

### M3 — SRS, Quiz, Mistake Bank
- [ ] `SrsScheduler` test với Clock cố định: Again < Hard < Good < Easy về `due_at`
- [ ] Giới hạn thẻ mới/ngày tính theo ngày địa phương
- [ ] Cram Mode không đổi `srs_cards` (test)
- [ ] Quiz uid dạng `quiz:<kiểu>:<item_uid>`; đáp án nhiễu không trùng đáp án đúng
- [ ] Câu sai vào Mistake Bank; làm lại đúng → resolved; đẩy `linked_uids` sang SRS

### M4 — Phòng thi
- [ ] Timer theo mốc thời gian lưu; ra nền/kill app → thời gian còn lại đúng (test với Clock giả)
- [ ] Hết giờ tự nộp phần & chuyển phần; không quay lại phần đã hết giờ (Thi thật)
- [ ] Nháp lưu mỗi lần trả lời; mở lại khôi phục đúng câu/Flag
- [ ] Thi thật: nghe 1 lần, không tua, không pause; Luyện tập: tua, tốc độ 0.75–1.25x, A–B, script
- [ ] `wakelock_plus` bật trong phòng thi, tắt khi thoát
- [ ] Kết quả dùng `jpack_core/scoring`; cảnh báo liệt theo tên nhóm; ghi chú "điểm xấp xỉ"
- [ ] Đẩy kiến thức sai sang SRS

### M5 — Tiện ích & phát hành
- [ ] Backup `VACUUM INTO` → `.jpbackup`; restore kiểm schema, thay file an toàn, mở lại DB (test round-trip)
- [ ] Upload/tải backup `_Backups/` trên Drive
- [ ] Quick Add ghi `personal_notes`, ôn tập được
- [ ] Heatmap + biểu đồ điểm
- [ ] Release APK ký bằng keystore ngoài repo; hướng dẫn trong `docs/`

## C. QA thủ công trên máy thật (người dùng) — xem §6 kế hoạch
- [ ] Máy bay · [ ] Cập nhật giữ tiến độ · [ ] Gói 250 MB · [ ] Điểm liệt · [ ] Backup/Restore · [ ] Thi khi ra nền/khoá màn hình

## D. Giai đoạn hứng thú & ngữ pháp (kế hoạch `docs/KE_HOACH_M6_HUNG_THU_NGU_PHAP.md`)
Checklist chung A vẫn áp dụng + DEV_RULES §8.

### M6 — Phản hồi tức thì & Thói quen
- [x] M6.1 progress.db v2: 3 bảng mới; test nâng cấp DB v1 có dữ liệu → dữ liệu cũ nguyên vẹn; khôi phục backup v1 trên app v2 OK
- [x] M6.2 `FeedbackService` có interface + bản giả; tắt âm/rung trong Cài đặt có hiệu lực; 3 file sfx sinh bằng script, < 30 KB/file
- [x] M6.3 Combo: tăng khi rating ≥ Khó, reset khi Quên; mốc 5/10/15; không ghi DB (test thuần)
- [x] M6.4 Tổng kết phiên: số thẻ, % nhớ, combo max, thời gian (trần 60 s/thẻ), tiến độ mục tiêu ngày
- [x] M6.5 Chuỗi + băng: test lỡ 1 ngày có/không băng, lỡ 2 ngày 1 băng, reconcile chạy 2 lần không trừ thêm, thưởng ở mốc 7/14, trần 3, đổi múi giờ
- [x] M6.6 `buildSession` không đổi lịch; ưu tiên theo overdueRatio; chia phiên 20; "Phiên 1/N" khi > 60; Học nhanh 3 phút = 8 thẻ
- [x] M6.7 Home: 1 CTA chính, chuỗi/băng/vòng mục tiêu, khối tiến độ; key widget cũ giữ nguyên; file ≤ 400 dòng
- [x] M6.8 Cài đặt: mục tiêu ngày, âm thanh, rung, cỡ phiên — lưu `app_settings`

### M7 — Ôn tập đa chế độ
- [x] M7.1 `makeCloze` ≥ 12 ca test (kể cả động từ/tính từ đã chia, ruby); `romajiToHiragana` ≥ 30 ca; grammar cloze chạy trên 10 mẫu gói mẫu (báo cáo bảng khớp)
- [x] M7.2 Bảng chọn chế độ tất định; thiếu dữ liệu → flip; tắt `review_modes_enabled` → luôn flip
- [x] M7.3 Widget test: cloze có chỗ trống; listen ẩn chữ + tự phát; typing sai chỉ bật "Quên" + nút chấp nhận
- [x] M7.4 Gợi ý Kanji 2 lớp (bộ thủ + Hán-Việt → mnemonic)
- [x] M7.5 Combo/feedback trong phiên ôn; `srs_cards` chỉ đổi qua `review()`

### M8 — Ngữ pháp Giai đoạn A
- [x] M8.1 3 tab Hiểu nhanh / Ví dụ & So sánh / Luyện ngay; tab Luyện ngay chạy được mcq + star_order tại chỗ
- [x] M8.2 `RubyText` hỗ trợ `highlight` không phá ruby (test); không khớp → không tô
- [x] M8.3 Bảng khớp cloze ngữ pháp 10 mẫu trong báo cáo
- [x] M8.4 Sai trong Luyện ngay → Mistake Bank `drill`; combo/feedback hoạt động

### M9 — Trò chơi tiến bộ
- [x] M9.1 Kanji Wall: phân loại màu thuần + test ngưỡng 7/30 ngày; dark mode đọc được
- [x] M9.2 Ghép 60 s: timer theo Clock (test Clock giả); kỷ lục từ `activity_records`; không đụng FSRS
- [x] M9.3 Chia thể ≥ 60 ca test gồm ngoại lệ 行く/ある/いい/する/来る; đáp án nhiễu không trùng nhau & không trùng đáp án (test)
- [x] M9.4 Blitz: sai → Mistake Bank `conj:*` với `linked_uids=[vocab_uid]`
- [x] M9.5 Boss: cụm 5 bài, mở khoá ≥ 80%, đề 15 câu tất định, đạt ≥ 80% lưu kết quả
- [x] M9.6 Personal Best: so với lượt trước cùng đề (test thuần)

### M10 — Ngữ pháp Giai đoạn B
- [x] M10.1 Model + validator trường mở rộng; gói cũ vẫn hợp lệ (test); lỗi có `<file> <jsonPath>`; JPACK_SPEC cập nhật
- [x] M10.2 Builder đóng gói; gen_audio `--dry-run` liệt kê audio hội thoại
- [x] M10.3 content.db v2 `extras_json`; cài gói có/không extras; cập nhật gói giữ `srs_cards`
- [x] M10.4 Học 4 bước khi có extras; không có → 3 tab M8
- [x] M10.5 `scoreDrill` thuần + test 3 kiểu; widget test build/cloze/spot_error; sai → Mistake Bank `drill:*`
- [x] M10.6 Gói mẫu v1.1.0: 10/10 mẫu đủ 4 trường, validate sạch, < 5 MB; reviewer đọc soát nội dung tiếng Nhật

### M11 — Nghe rảnh tay & Huy hiệu
- [x] M11.1 Playlist thuần + test (bỏ bước thiếu file)
- [x] M11.2 Phát nền + thông báo media; thiếu giọng vi-VN không lỗi; hẹn giờ tắt theo Clock; không ghi review_logs; `flutter build apk --debug` OK
- [x] M11.3 Huy hiệu: test từng điều kiện; mở khoá 1 lần (idempotent)

### QA thủ công bổ sung (người dùng, máy thật)
- [ ] Âm/rung dễ chịu, tắt được · [ ] Gõ romaji trên bàn phím Gboard · [ ] Nghe rảnh tay khi khoá màn hình 15 phút · [ ] Có/không có giọng TTS tiếng Việt · [ ] Nâng cấp app giữ nguyên tiến độ (DB v1 → v2/v3)

## E. Bot chat ôn tập (kế hoạch `docs/KE_HOACH_M12_BOT_CHAT.md`)
Checklist chung A + DEV_RULES §8, §9.

### M12 — Nền tảng chat + Hỏi Sensei + Bot đố offline
- [x] M12.1 Key chỉ trong secure storage (test bản giả); màn AI Sensei: dán/kiểm tra/xoá key, chọn model, công tắc gửi ngữ cảnh, xoá lịch sử
- [x] M12.2 Parser SSE chịu dòng cắt ngang chunk, nhiều `data:`/chunk; blockReason/finishReason; mã lỗi 400/403/404/429/5xx/timeout; huỷ được; key ở header, không ở URL (test)
- [x] M12.3 progress.db v3: test nâng cấp v2 có dữ liệu; khôi phục backup v2; xoá phiên xoá tin trong transaction
- [x] M12.4 ContextBuilder: giới hạn độ dài, tắt gửi ngữ cảnh → không weak_items, không lọt uid/đường dẫn; cửa sổ 12 tin; prompt chứa đủ ràng buộc (test)
- [x] M12.5 Stream từng chữ, Dừng, Thử lại, status partial/error; ruby khoan dung (test jpack_core); Lưu vào Sổ tay
- [x] M12.6 "Hỏi Sensei" ở ngữ pháp (3 tab + 4 bước), câu sai đề thi, Sổ lỗi sai, bài tập/quiz sai; Chat tự do từ Home
- [x] M12.7 Bot đố offline không mạng; đúng → resolved như luồng làm lại; sai → giải thích + nút Hỏi Sensei khi có key
- [x] M12.8 Hybrid: chưa key / lỗi mạng → đề xuất offline; system_note không gửi lên API

### M13 — Sentence Coach + Kaiwa
- [ ] M13.1 Coach lấy thẻ đến hạn không ghi FSRS; khung chấm cố định; không key → chặn có hướng dẫn
- [ ] M13.2 8 kịch bản Kaiwa (nội dung N5/N4 chuẩn, reviewer đọc soát); gợi ý câu tiếp; kết thúc & nhận xét
- [ ] M13.3 TTS ja-JP: thiếu giọng → ẩn nút; dừng Nghe rảnh tay khi phát
- [ ] M13.4 `docs/AI_SENSEI_SETUP.md` (key, model, free tier, quyền riêng tư)

### QA thủ công (người dùng, có key Gemini thật)
- [ ] Key sai/đúng · [ ] Stream mượt, Dừng giữa chừng · [ ] Furigana trong câu trả lời · [ ] Tắt Wi-Fi giữa phiên → chuyển offline · [ ] Hết quota (429) · [ ] Backup/restore giữ lịch sử chat, KHÔNG chứa key
