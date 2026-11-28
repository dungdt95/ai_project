# QUY TẮC PHÁT TRIỂN — JP Study

Áp dụng cho mọi người/agent viết code trong `jp_study/`. Vi phạm rule **[BẮT BUỘC]** = task không được nghiệm thu.

## 1. Phạm vi & nguồn sự thật
1. **[BẮT BUỘC]** Chỉ tạo/sửa file trong `c:\workspace\ai_project\jp_study\`. Thư mục khác trong repo (`kids_english_app/`, …) chỉ được **đọc để tham khảo**.
2. **[BẮT BUỘC]** Đặc tả chuẩn: `KE_HOACH_TRIEN_KHAI_CHI_TIET.md` v1.1 và `docs/JPACK_SPEC.md`. Muốn lệch khỏi đặc tả → dừng lại, ghi vào mục "Đề xuất thay đổi" trong báo cáo, không tự ý đổi.
3. **[BẮT BUỘC]** Không `git commit`, `git push`, đổi branch, `git stash`, `git reset`, `git clean`. Người review sẽ commit.
4. Làm đúng phạm vi milestone được giao; không làm trước milestone sau.

## 2. Kiến trúc
1. **[BẮT BUỘC]** Logic thuần (model, validate, ruby, chấm điểm) nằm trong `packages/jpack_core` — **không import Flutter**. App và builder dùng chung qua `path:` dependency; không sao chép code validate sang chỗ khác.
2. **[BẮT BUỘC]** `content.db` = dữ liệu gói (dựng lại được). `progress.db` = dữ liệu người dùng. Không có thao tác nào với gói (cài/cập nhật/xoá) được phép ghi/xoá `progress.db`.
3. **[BẮT BUỘC]** Tiến độ chỉ tham chiếu `uid` (chuỗi), không dùng id tự tăng của content.db.
4. Phân lớp app: `features/*` (UI + controller Riverpod) → `data/*` (repository, DAO, sources). Widget không gọi trực tiếp Drift/HTTP/File.
5. Mọi phụ thuộc bên ngoài đặt sau interface để test: `Clock`, `PackSource`, `SrsScheduler`, `AudioPlayerService`, `DriveAuth`.
6. Không có mạng ở bất kỳ luồng học/ôn/thi nào. Chỉ `DrivePackSource` và backup Drive được dùng mạng.

## 3. Dữ liệu & an toàn file
1. **[BẮT BUỘC]** Không đọc toàn bộ `.jpack` vào RAM (`readAsBytes`, `decodeBytes`) — dùng `InputFileStream`/stream.
2. **[BẮT BUỘC]** Chống zip-slip: từ chối entry có `..`, đường dẫn tuyệt đối, ký tự ổ đĩa, symlink. Kiểm giới hạn dung lượng & số entry trước khi giải nén.
3. **[BẮT BUỘC]** Cài/cập nhật gói trong 1 transaction; lỗi ở bất kỳ bước nào → rollback DB + xoá staging + xoá file tạm. Có dọn rác lúc khởi động.
4. Migration `progress.db` chỉ cộng dồn; tăng `schemaVersion` và viết test migration.
5. Thời gian lưu UTC epoch ms; luôn lấy giờ qua `Clock`. Timer phòng thi tính từ mốc thời gian đã lưu, không đếm tick.
6. Không commit bí mật: keystore, `key.properties`, client secret, token. Thêm vào `.gitignore`.

## 4. Code style
1. Dart: `flutter_lints`/`lints` mặc định, null-safety đầy đủ, không `dynamic` khi tránh được, không `!` bừa bãi trên dữ liệu từ JSON.
2. Parse JSON qua model có `fromJson` kiểm kiểu; lỗi dữ liệu → `PackValidationError(file, jsonPath, message)`, không ném `TypeError` thô.
3. Hàm/tên biến tiếng Anh; **chuỗi hiển thị cho người dùng và thông báo lỗi bằng tiếng Việt**; comment ngắn, tiếng Việt hoặc tiếng Anh, chỉ khi cần giải thích "tại sao".
4. File ≤ ~400 dòng; tách widget/hàm khi dài hơn.
5. Không thêm package ngoài danh sách §1.2 của kế hoạch nếu không ghi lý do trong báo cáo.
6. Node script: ESM (`.mjs`), không thêm dependency ngoài `msedge-tts` nếu không cần.
7. **[BẮT BUỘC]** Chỉ chạy `dart format --page-width 120` trên **file mình tạo/sửa**, không bao giờ format cả thư mục (tránh diff nhiễu ở code đã review). Không sửa file `*.g.dart` bằng tay — chỉ sinh lại bằng `build_runner` khi đổi schema.

## 5. Kiểm thử
1. **[BẮT BUỘC]** Mỗi task có test tự động cho logic (không cần test cho UI thuần trình bày). Logic quan trọng phải có test ca lỗi: validator, importer, scoring, SRS, timer thi, backup/restore.
2. **[BẮT BUỘC]** Trước khi báo xong: chạy và **dán kết quả thật** của:
   - `dart analyze` + `dart test` trong `packages/jpack_core` và `tools/jpack_builder`
   - `flutter analyze` + `flutter test` trong `app/` (từ M1)
   - `flutter build apk --debug` trong `app/` (từ M1, khi có thay đổi Android/plugin)
3. Không được sửa/xoá test để cho xanh; không `skip` test khi chưa ghi lý do.
4. Không có thiết bị Android: những gì cần máy thật phải liệt kê ở mục "Cần kiểm thủ công".

## 6. Nội dung tiếng Nhật (gói mẫu)
1. Từ vựng/ngữ pháp/đề phải đúng cấp độ N5, chính tả kana/kanji chuẩn, nghĩa tiếng Việt tự nhiên.
2. Mỗi câu hỏi có đúng 1 đáp án đúng, có `explanation_vi`.
3. Ruby chỉ đặt trên chữ Hán, phần đọc đúng với ngữ cảnh.

## 7. Báo cáo khi hoàn thành task/milestone
Trả về theo mẫu:
```
## Kết quả <Milestone>
- Đã làm: <task ID → file chính>
- Lệnh kiểm tra & kết quả: <dán output tóm tắt: số test pass/fail, analyze issues>
- Chưa làm / làm dở: ...
- Quyết định kỹ thuật tự đưa ra: ...
- Đề xuất thay đổi đặc tả: ...
- Cần kiểm thủ công trên máy thật: ...
```
Nói thật trạng thái: test fail thì ghi fail kèm lỗi; không ghi "đã xong" khi chưa chạy kiểm tra.

## 8. Quy tắc bổ sung cho M6–M11 (hứng thú học & ngữ pháp)
Đặc tả chuẩn của giai đoạn này: `docs/KE_HOACH_M6_HUNG_THU_NGU_PHAP.md` (ưu tiên hơn 2 file đề xuất gốc khi mâu thuẫn).
1. **[BẮT BUỘC]** Gamification (combo, XP, huy hiệu, kỷ lục, chuỗi) **không được** đổi `srs_cards` hay lịch FSRS. Chỉ `ReviewService.review()` được ghi `srs_cards`. Không thưởng gắn với rating "Dễ".
2. **[BẮT BUỘC]** Không lưu số liệu suy ra được từ `review_logs`/`exam_attempts` (số thẻ/ngày, phút học, % nhớ…) vào bảng mới; tính khi cần. Chỉ lưu thứ không suy ra được (ngày dùng băng, thành tích đã mở, kỷ lục trò chơi).
3. **[BẮT BUỘC]** Schema `progress.db`/`content.db` chỉ đổi đúng như §2 của kế hoạch; mỗi lần tăng `schemaVersion` có test migration từ DB phiên bản trước **có dữ liệu thật** (không chỉ DB rỗng) và test khôi phục backup phiên bản trước.
4. **[BẮT BUỘC]** Logic thuần mới (cloze, romaji→kana, chia thể, chấm drill, chọn chế độ ôn, chuỗi/băng, ưu tiên hàng đợi, kỷ lục, huy hiệu) đặt trong `jpack_core` (nếu không phụ thuộc DB) hoặc file Dart thuần trong `app/lib/data/**` — không nằm trong widget; mỗi hàm có test, gồm ca biên.
5. **[BẮT BUỘC]** Mọi tính năng phải **lùi về hành vi cũ** khi thiếu dữ liệu: không có ví dụ/audio/extras/giọng TTS → dùng lật thẻ / 3 tab / bỏ bước, không crash, không màn trắng.
6. **[BẮT BUỘC]** Lựa chọn "ngẫu nhiên" (chế độ ôn, trộn mảnh ghép, đáp án nhiễu, chọn câu Boss) phải tất định theo seed (uid/ngày) hoặc nhận `Random` inject để test được.
7. **[BẮT BUỘC]** Đếm giờ (trò chơi 60 s, phiên, hẹn giờ tắt) tính từ mốc `Clock`, không cộng dồn tick.
8. Âm thanh hiệu ứng tự sinh bằng script trong repo (không tải âm thanh bên ngoài); tổng asset mới < 200 KB. Tôn trọng cài đặt tắt âm/rung.
9. Package mới chỉ được thêm khi kế hoạch cho phép (`audio_service` hoặc `just_audio_background`, `flutter_tts` ở M11); thêm package khác phải ghi lý do ở mục "Quyết định kỹ thuật".
10. Giữ nguyên `ValueKey` của widget cũ khi sắp xếp lại màn hình (test cũ phải xanh mà không sửa test). Nếu bắt buộc đổi test cũ → giải thích trong báo cáo.
11. Màu sắc lấy từ `Theme.of(context).colorScheme` (chạy được dark mode); không hardcode `Colors.xxx` trừ màu ngữ nghĩa có tên (đúng/sai) đặt trong 1 file token.
12. Trường mới trong `.jpack` luôn **tuỳ chọn**, `schema_version` giữ 1; gói cũ phải validate và cài được như trước (có test).

## 9. Quy tắc bổ sung cho M12–M13 (Bot chat ôn tập)
Đặc tả chuẩn: `docs/KE_HOACH_M12_BOT_CHAT.md`.
1. **[BẮT BUỘC]** Ngoại lệ của §2.6: chỉ `GeminiClient` (sau interface `ChatLlmClient`) được gọi mạng cho chat. Mọi luồng học/ôn/thi/trò chơi vẫn 100% offline; lỗi chat không được chặn hay làm chậm màn khác. Bot đố offline không dùng mạng.
2. **[BẮT BUỘC]** API key chỉ nằm trong `flutter_secure_storage` (qua `ApiKeyStore`). Không ghi vào `progress.db`, `app_settings`, backup, log, thông báo lỗi, URL query, hay test fixture thật. Hiển thị tối đa 4 ký tự cuối.
3. **[BẮT BUỘC]** Test không gọi mạng thật: dùng `http.Client` giả / `MockClient`. Có test khẳng định key ở header `x-goog-api-key` và không ở URL.
4. **[BẮT BUỘC]** Chat không ghi `srs_cards`. Bot đố offline chỉ được đổi `mistake_bank` qua đúng hàm của luồng "làm lại" hiện có.
5. **[BẮT BUỘC]** Dữ liệu gửi đi đúng §1.3 của kế hoạch (có giới hạn độ dài, tắt được `weak_items`); không gửi uid nội bộ, đường dẫn file, email, ghi chú cá nhân.
6. Văn bản từ AI là dữ liệu không tin cậy: chỉ hiển thị (renderer nhẹ + ruby khoan dung), không bao giờ thực thi/điều hướng/ghi DB theo nội dung của nó; ruby lỗi không được làm vỡ bong bóng.
7. Model ID không hardcode rải rác: 1 hằng mặc định + cài đặt. Thông báo lỗi tiếng Việt theo bảng §1.5.
8. Package mới cho phép: `flutter_secure_storage`. Không thêm `dio`, `flutter_markdown`, `connectivity_plus`.
