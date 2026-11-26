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
