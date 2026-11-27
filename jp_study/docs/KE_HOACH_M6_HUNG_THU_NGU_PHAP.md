# KẾ HOẠCH M6–M11 — TĂNG HỨNG THÚ HỌC & HỌC NGỮ PHÁP CHỦ ĐỘNG

**Ngày lập:** 28/11/2026 · **Người lập/review:** Claude (Opus) · **Người triển khai:** agent Sonnet
**Căn cứ:** `docs/DE_XUAT_CAI_THIEN_HUNG_THU_HOC_TAP.md` (gọi tắt **HT**), `docs/KHAO_SAT_CAI_THIEN_HOC_NGU_PHAP.md` (gọi tắt **NP**).
**Áp dụng cùng:** `DEV_RULES.md` (đặc biệt §8 mới) và `DEV_CHECKLIST.md` (mục M6–M11).

---

## 0. PHÂN TÍCH ĐỀ XUẤT — GIỮ / SỬA / HOÃN

### 0.1. Hiện trạng code liên quan (đã kiểm tra)
| Hạng mục | Hiện trạng | Ảnh hưởng tới kế hoạch |
| :--- | :--- | :--- |
| Phiên ôn FSRS | `ReviewSession` (thuần) + `ReviewSessionScreen`; thẻ chỉ lật mặt, 4 nút đánh giá; màn tổng kết chỉ có 1 dòng chữ | Là chỗ cắm combo, phản hồi, chế độ hỏi, chia phiên |
| Hàng đợi | `ReviewService.buildQueue()` trả **toàn bộ** thẻ đến hạn + thẻ mới | Cần thêm chia phiên/ưu tiên, không đổi lịch |
| Chuỗi ngày | `studyStreak()` thuần trong `stats_calculator.dart` (ngày có ≥1 lượt ôn) | Mở rộng: ngày đạt mục tiêu + băng bảo vệ |
| progress.db | `schemaVersion = 1`, chưa có migration | M6 lên v2 (migration đầu tiên, cần test kỹ) |
| Backup | Khôi phục bản cũ hơn → drift tự nâng schema trên bản tạm | Bảng mới tự vào backup; phải test khôi phục backup v1 |
| Ngữ pháp | `GrammarDetailScreen` 1 trang cuộn; đã có nút "Làm bài tập" (`exercisesForGrammar` theo `linked_uids`) | NP Giai đoạn A mục 3 đã có một nửa |
| JSON gói | `JsonObj` **không từ chối trường lạ** | Trường tuỳ chọn mới trong `grammar.json` tương thích ngược thật |
| Dữ liệu | Repo chỉ có `sample_packs/n5_sample` (50 từ, 20 Kanji, 10 ngữ pháp). Gói N5/N4 đầy đủ (75 + 58 mẫu) **không nằm trong repo** | Giai đoạn B: agent chỉ làm schema + app + làm giàu 10 mẫu của gói mẫu; nội dung gói thật do người dùng soạn sau |
| `pos` | Chuỗi tiếng Việt tự do: `Động từ nhóm I/II/III`, `Tính từ -i`, … Từ ở thể từ điển | Bộ chia thể cần bảng ánh xạ `pos` → nhóm, không đoán |
| Audio | `just_audio` phát tiền cảnh; chưa có audio nền, chưa có TTS | Nghe rảnh tay cần plugin mới → để sau cùng |

### 0.2. Điều chỉnh so với đề xuất (lý do kỹ thuật)
1. **Không tạo bảng `daily_progress` lưu `cards_reviewed`, `minutes_studied`** (HT §6). Các số này suy ra được từ `review_logs`; lưu lặp thì dễ lệch nhau và backup phình to. Chỉ lưu những gì **không suy ra được**: ngày dùng băng bảo vệ, thành tích đã mở khoá, kỷ lục trò chơi.
2. **Gamification không bao giờ ảnh hưởng lịch FSRS.** Combo, XP, huy hiệu chỉ để hiển thị. Không có phần thưởng nào gắn với việc bấm "Dễ" (tránh khuyến khích tự chấm gian). Combo = chuỗi đánh giá ≠ "Quên".
3. **Chế độ hỏi xoay vòng phải tất định** (HT 2.1.A): chế độ chọn theo `(uid, reps, cài đặt, dữ liệu có sẵn)`, không random lúc dựng lại màn hình; thiếu dữ liệu (không có ví dụ chứa từ, không có audio) thì **lùi về lật thẻ**.
4. **Điền khuyết từ vựng:** từ trong ví dụ thường đã chia thể (`食べる` → `食べます`). Thuật toán che phải hiểu ruby và gốc động từ; không tìm thấy thì không dùng cloze cho thẻ đó.
5. **Gõ Kana sai → chỉ cho chấm "Quên"**, kèm nút "Tôi gõ nhầm, chấp nhận" để mở lại 4 nút (tránh phạt lỗi gõ phím).
6. **Đáp án nhiễu chia thể** (HT 2.3.1 có ví dụ trùng `書いて` 2 lần): sinh từ lỗi áp sai quy tắc, loại trùng, loại trùng với đáp án đúng, có test.
7. **Đấu Boss cuối Phần:** gói không có khái niệm "Phần". Định nghĩa: cụm **5 bài liên tiếp theo `order_index` trong 1 gói**. Mở khoá khi ≥ 80% mục của cụm đã vào `srs_cards`.
8. **Nghe rảnh tay:** TTS tiếng Việt offline phụ thuộc giọng cài trên máy. Không có giọng `vi-VN` thì bỏ bước đọc nghĩa (hiện chữ trên thông báo), không lỗi. Cần `audio_service`/`just_audio_background` + `flutter_tts` → để M11, sau khi các phần khác ổn định.
9. **Tô màu cụm ngữ pháp (NP Giai đoạn A):** chưa có dữ liệu đánh dấu nên dùng heuristic theo `pattern`, không khớp thì không tô. Giai đoạn B thêm trường tường minh `highlight` cho ví dụ/hội thoại (bổ sung ngoài đề xuất NP §4) để tô chính xác.
10. **Android Home Widget (HT 3.3):** cần mã native Kotlin + package `home_widget`, rủi ro cao/giá trị vừa → **hoãn, không nằm trong M6–M11** (ghi vào backlog).

### 0.3. Ngoài phạm vi (backlog)
Home Widget · Bot chat AI (`KHAO_SAT_BOT_CHAT_ON_TAP.md`, kế hoạch riêng) · soạn nội dung Giai đoạn B cho 133 mẫu N5/N4 thật · từ điển M5.5 · KanjiVG M5.6.

---

## 1. TỔNG QUAN MILESTONE

| MS | Tên | Nguồn | Ưu tiên | Phụ thuộc | Ước lượng |
| :-: | :--- | :--- | :-: | :--- | :-: |
| **M6** | Phản hồi tức thì & Thói quen hằng ngày | HT 3.1, 3.2, 4, P0 | P0 | — | 4–5 ngày |
| **M7** | Ôn tập FSRS đa chế độ | HT 2.1.A, 2.2.3, NP §3 | P0 | M6 (combo/feedback dùng chung) | 4–5 ngày |
| **M8** | Ngữ pháp Giai đoạn A (UI 3 tab) | NP §5-A | P0 | M7 (cloze ngữ pháp dùng chung engine) | 2–3 ngày |
| **M9** | Trò chơi tiến bộ: Kanji Wall, Ghép 60s, Chia thể 60s, Boss, Personal Best | HT 2.2, 2.3.1, 2.4 | P1 | M6 | 5–6 ngày |
| **M10** | Ngữ pháp Giai đoạn B (`.jpack` grammar mở rộng, học 4 bước, 3 drill) | NP §2, §4, §5-B | P1 | M8 | 5–6 ngày |
| **M11** | Nghe rảnh tay + Huy hiệu | HT 2.1.B, 3.2 | P1/P2 | M6, M9 | 4–5 ngày |

Thứ tự triển khai bắt buộc: M6 → M7 → M8 → M9 → M10 → M11. Mỗi milestone: agent làm, Claude review/sửa, test xanh, rồi mới giao milestone kế.

---

## 2. THAY ĐỔI DỮ LIỆU (chốt trước để các milestone không đá nhau)

### 2.1. `progress.db` v2 (M6), cộng dồn, không sửa bảng cũ
```text
streak_freeze_days   day TEXT PK ('YYYY-MM-DD' ngày địa phương), used_at INT (epoch ms)
activity_records     id INT PK AUTO, kind TEXT, scope_key TEXT, score INT, max_score INT,
                     duration_ms INT, at INT                                -- index (kind, scope_key)
achievements         achievement_id TEXT PK, unlocked_at INT                -- (dùng ở M11, tạo luôn ở v2)
```
- `kind`: `speed_match` | `conj_blitz` | `boss` | `quick_session` (mở rộng được). `scope_key`: vd `pack:n5_sample`, `boss:n5_sample:1`, `all`.
- Khoá `app_settings` mới: `daily_card_goal` (mặc định 30; chọn 15/30/60), `streak_freezes_count` (0–3), `last_freeze_award_day`, `sound_enabled` (1), `haptic_enabled` (1), `review_modes_enabled` (1), `typing_mode_enabled` (0), `session_chunk_size` (20).
- Chỉ **1 lần** nâng schema v1→v2 ở M6 (gom cả 3 bảng). Milestone sau cần bảng mới → v3 kèm migration test riêng.

### 2.2. `content.db` v2 (M10)
- `grammars.extras_json TEXT NULL`: JSON các trường mở rộng (dialogue, morph_steps, common_mistakes, mini_drills). Content.db dựng lại được, migration chỉ `addColumn`; gói cũ → NULL.

### 2.3. `.jpack` `grammar.json` (M10), trường tuỳ chọn, `schema_version` giữ 1
Theo NP §4 + bổ sung `highlight`:
```json
"dialogue":        [{ "speaker": "A", "jp": "...ruby...", "vi": "...", "highlight": "できるように", "audio_ref": "media/audio/..." }],
"morph_steps":     [{ "label": "Khả năng", "steps": ["合格する", "合格できる", "合格できるように"] }],
"common_mistakes": [{ "wrong_jp": "...", "right_jp": "...", "reason_vi": "..." }],
"mini_drills":     [
  { "type": "build",      "chunks": ["{日本語|にほんご}が", "{話|はな}せる", "ように", "{練習|れんしゅう}します"], "vi": "...", "explanation_vi": "..." },
  { "type": "cloze",      "prompt_jp": "...（　）...", "hint_vi": "...", "options": ["..."], "correct_index": 1, "explanation_vi": "..." },
  { "type": "spot_error", "sentence_chunks": ["..."], "error_index": 2, "correction": "ように", "explanation_vi": "..." }
]
```
Thêm `highlight` (tuỳ chọn) vào `Example` dùng chung. Quy tắc validate xem §M10.

### 2.4. UID cho mục sinh tự động (không thuộc gói)
| Nguồn | Mẫu uid | Ghi `mistake_bank.source` |
| :--- | :--- | :--- |
| Mini-drill ngữ pháp | `drill:<grammar_uid>:<index>` | `drill` |
| Chia thể | `conj:<vocab_uid>:<form>` | `drill` |
| Boss | dùng uid câu gốc (`quiz:*` hoặc uid câu hỏi gói) | `quiz` |
Đẩy sang SRS luôn dùng `linked_uids` gốc (`grammar_uid`/`vocab_uid`), không tạo thẻ SRS cho uid tự sinh.

---

## 3. CHI TIẾT TỪNG MILESTONE

### M6 — Phản hồi tức thì & Thói quen hằng ngày (P0)

**M6.1 Migration progress.db v2.** Tạo 3 bảng §2.1, `schemaVersion = 2`, `onUpgrade` `if (from < 2)`. Test: DB v1 có dữ liệu → mở bằng v2 → dữ liệu cũ nguyên + bảng mới dùng được; backup tạo từ v1 khôi phục được trên app v2.

**M6.2 Feedback service.** `FeedbackService` (interface, DEV_RULES §2.5): `correct()`, `wrong()`, `sessionDone()`, `comboMilestone(n)`. Bản thật: `HapticFeedback` (light/medium) + phát âm thanh asset qua just_audio (player riêng, không tranh với `AudioPlayerService`). Âm thanh: 3 file ngắn `assets/sfx/{ting,bup,fanfare}.wav` (< 30 KB/file), **tự sinh bằng script** `tools/sfx/gen_sfx.mjs` (tổng hợp sóng sin, không dùng âm thanh có bản quyền). Tôn trọng `sound_enabled`/`haptic_enabled`; nút bật/tắt trong Cài đặt.

**M6.3 Combo trong phiên.** `ComboTracker` thuần: tăng khi rating ≥ Khó (hoặc trả lời đúng ở quiz/bài tập), về 0 khi Quên/sai; ghi `maxCombo`; mốc 5/10/15/… → `comboMilestone`. Badge `🔥 x10` góc trên phiên ôn, Quick Quiz, bài tập ngữ pháp. **Không lưu DB.**

**M6.4 Màn tổng kết phiên.** Thay `_Summary`: số thẻ, % nhớ (rating ≥ Khó / tổng), combo cao nhất, thời gian (tổng `durationMs`, mỗi thẻ cắt trần 60 s), tiến độ mục tiêu ngày (vd `18 → 30/30 ✓`), nút "Ôn tiếp phiên sau" nếu còn thẻ. Hiệu ứng chúc mừng nhẹ (scale/fade bằng animation Flutter có sẵn, không thêm package confetti; nếu thêm phải ghi lý do).

**M6.5 Mục tiêu ngày & chuỗi có băng bảo vệ.** Logic thuần `habit_calculator.dart`:
- `dailyActivity(day)` = số `review_logs` trong ngày địa phương (gồm cả cram).
- Ngày "đạt" = activity ≥ `daily_card_goal`. Ngày "giữ chuỗi" = ngày đạt **hoặc** ngày có trong `streak_freeze_days`.
- Chuỗi hiện tại: như `studyStreak` (hôm nay chưa đạt thì vẫn tính từ hôm qua).
- Tự dùng băng (`reconcileFreezes`, chạy khi mở app/Home): các ngày bị lỡ từ sau ngày giữ chuỗi gần nhất đến **hôm qua** được băng **chỉ khi đủ băng cho tất cả** (tất cả hoặc không — *sửa khi review M6*: thiếu băng thì chuỗi đứt dù sao, nên giữ băng lại). Idempotent: chạy 2 lần không trừ thêm.
- *Bổ sung khi review M6:* đổi mục tiêu ngày **không áp ngược** lên ngày đã qua. Lưu lịch sử `daily_goal_history` (`YYYY-MM-DD:goal,...`) trong `app_settings`, mỗi ngày so với mục tiêu có hiệu lực ngày đó.
- Tặng băng: khi hôm nay vừa đạt mục tiêu và chuỗi hiện tại là bội của 7 và `last_freeze_award_day != hôm nay` → +1 (tối đa 3), ghi `last_freeze_award_day`.
- Test bắt buộc: lỡ 1 ngày có băng / không băng; lỡ 2 ngày chỉ có 1 băng; đổi múi giờ; chạy reconcile 2 lần; đạt mốc 7, 14; trần 3 băng.
- Thống kê (`StatsScreen`) giữ "chuỗi ngày học" cũ, thêm "chuỗi mục tiêu".

**M6.6 Chia phiên & Học nhanh 3 phút (Overload Rescue).** `ReviewService` thêm `buildSession({int? limit, ReviewTypeFilter filter})`, **không đổi lịch**:
- Ưu tiên thẻ đến hạn theo `overdueRatio = (now - due_at) / max(stability_ngày, 1)` giảm dần (thẻ sắp quên nhất trước), hoà thì theo `due_at`, rồi `uid`; sau đó tới thẻ mới.
- Phiên thường: `limit = session_chunk_size` (20). Home hiện "Phiên 1/N" khi tổng > 60, không hiện con số đáng sợ.
- Học nhanh 3 phút: `limit = 8` thẻ ưu tiên nhất (không có thẻ mới nếu đã có ≥ 8 thẻ đến hạn), ghi `activity_records(kind='quick_session')` khi xong.
- Ước tính thời gian = trung vị `durationMs` của 200 log gần nhất (mặc định 12 s/thẻ khi chưa có log).

**M6.7 Bố cục Home mới (HT §4).** Đầu trang: lời chào theo buổi, `🔥 n ngày`, `❄️ xk`, vòng tròn mục tiêu ngày. **1 CTA chính** "Tiếp tục ôn (x thẻ) · ~y phút" (ẩn khi 0 thẻ → hiện "Học bài mới"). Hàng "Học nhanh": nút Học nhanh 3 phút; các ô Kanji 60s / Chia thể 60s / Nghe rảnh tay hiện dạng "Sắp có" cho tới milestone tương ứng. Khối tiến độ: thanh % theo gói đang bật (mục đã vào SRS / tổng mục). Danh sách tiện ích cũ chuyển xuống dưới (giữ nguyên key widget cũ để không vỡ test). Home ≤ 400 dòng → tách widget sang `features/home/widgets/`.

**M6.8 Cài đặt.** Mục tiêu ngày (15/30/60), âm thanh, rung, cỡ phiên (10/20/30).

**Nghiệm thu M6:** checklist M6; migration test; habit test; tổng kết hiển thị đúng với ReviewSession giả.

---

### M7 — Ôn tập FSRS đa chế độ (P0)

**M7.1 Engine thuần trong `jpack_core`** (`lib/src/learn/`):
- `cloze.dart`: `ClozeResult? makeCloze(String rubyJp, {required String target, String? reading, String? pos})`. Làm việc trên segment ruby (dùng parser có sẵn), trả `before`, `answer`, `after` (giữ ruby ngoài phần che). Thứ tự khớp: (1) đúng chữ `word`; (2) nếu động từ/tính từ-i: gốc (bỏ kana cuối của thể từ điển, vd `食べ`, `飲`, `大き`) + phần đuôi kana liền sau trong câu → che cả cụm; (3) khớp theo `reading` trên chuỗi đã `toKana()`. Không khớp → `null`. Test ≥ 12 ca (kanji thuần, kana thuần, động từ đã chia ます/て/た, tính từ-i đã chia, từ xuất hiện 2 lần → che lần đầu, ruby nằm vắt qua ranh giới).
- `kana_input.dart`: `romajiToHiragana(String)` (Hepburn + kunrei phổ biến, `nn`/`n'`, âm ngắt kép `tt`, `kya`…, `-` → `ー`), `normalizeKanaAnswer()` (katakana→hiragana, bỏ khoảng trắng, NFKC đơn giản). `isKanaAnswerCorrect(input, reading)`. Test bảng chuyển đổi ≥ 30 ca.
- `grammar_cloze.dart`: heuristic che mẫu ngữ pháp: tách `pattern` theo `～ 〜 ~ … / ( ) N V A` và khoảng trắng, lấy các mảnh kana/kanji dài nhất có trong câu ví dụ (đã strip ruby), che mảnh dài nhất khớp. Không khớp → null. Test với 10 mẫu của gói mẫu (ghi rõ mẫu nào không khớp trong báo cáo).

**M7.2 Chọn chế độ** (thuần, `app/lib/data/srs/review_mode.dart`): `enum ReviewMode { flip, cloze, listen, typing }`.
```
vocab:   reps 0–1 → flip | reps 2–3 → cloze (nếu makeCloze != null) | reps ≥4 → listen (nếu có audio)
         typing (nếu bật) thay cho listen khi (reps + hash(uid)) chẵn
kanji:   flip (+ gợi ý 2 lớp M7.4)
grammar: reps ≥1 và có cloze ngữ pháp → cloze; còn lại flip
note:    flip
review_modes_enabled = 0 → luôn flip. Mọi nhánh thiếu dữ liệu → flip.
```
Test bảng quyết định đầy đủ, tất định.

**M7.3 UI các chế độ** (`features/review/modes/`, mỗi chế độ 1 widget):
- *cloze*: mặt trước = câu có `[ ＿＿ ]`, nghĩa tiếng Việt của câu, nút loa (audio ví dụ nếu có); gợi ý xám: nghĩa của từ (vocab) / `meaning_vi` của mẫu (grammar, kiểu Bunpro NP §3). Mặt sau = đáp án tô màu + câu đầy đủ + toàn bộ thông tin thẻ như cũ.
- *listen*: ẩn chữ, tự phát audio từ (nút phát lại); mặt sau như flip.
- *typing*: ô nhập + bàn phím hệ thống; chấp nhận romaji (chuyển ngay sang hiragana hiển thị) hoặc kana; "Kiểm tra" → đúng: hiện đáp án, 4 nút bình thường; sai: hiện so sánh, chỉ bật "Quên" + nút "Tôi gõ nhầm, chấp nhận".
- Thẻ hiển thị nhãn nhỏ loại chế độ (vd "Điền khuyết").
- Rating/FSRS **không đổi**: vẫn `ReviewSession.rate`.

**M7.4 Gợi ý 2 lớp cho Kanji.** Trước khi lật, nút "Gợi ý": lần 1 hiện bộ thủ + Hán-Việt, lần 2 hiện `mnemonic_vi`. Đã dùng gợi ý thì không chặn chấm điểm (chỉ ghi nhãn "đã gợi ý" trên thẻ).

**M7.5 Combo + feedback** gắn vào phiên ôn (dùng M6.2/M6.3).

**Nghiệm thu M7:** test engine trong jpack_core; widget test mỗi chế độ (cloze hiện chỗ trống, typing sai khoá nút, listen ẩn chữ); không thay đổi dữ liệu `srs_cards` ngoài `review()`.

---

### M8 — Ngữ pháp Giai đoạn A (P0, không sửa gói)

**M8.1** `GrammarDetailScreen` → 3 tab (`TabBar`/`PageView` có chỉ báo bước): **Hiểu nhanh** (pattern, cấu trúc, nghĩa, giải thích), **Ví dụ & So sánh** (ví dụ ruby + audio, khung so sánh mẫu dễ nhầm), **Luyện ngay** (câu hỏi `exercisesForGrammar` hiển thị ngay trong tab, dùng lại widget `mcq`/`star_order` có sẵn; không có câu → "Chưa có bài tập cho mẫu này" + nút Thêm vào ôn tập). Tách file nếu > 400 dòng.
**M8.2** Tô màu cụm ngữ pháp trong ví dụ bằng `grammar_cloze` heuristic (M7.1), widget `RubyText` thêm tham số `highlight` (khoảng ký tự trên chuỗi đã strip, không phá ruby).
**M8.3** Thẻ FSRS ngữ pháp dạng cloze đã có ở M7; M8 chỉ kiểm lại trên 10 mẫu gói mẫu và ghi bảng khớp/không khớp vào báo cáo.
**M8.4** Bài tập trong tab Luyện ngay ghi Mistake Bank (`source='drill'`) và combo/feedback như M6.

---

### M9 — Trò chơi tiến bộ (P1)

**M9.1 Bức tường Kanji.** Màn lưới theo gói đang bật (chọn gói), mỗi ô 1 chữ; màu theo `srs_cards`: chưa có thẻ/state mới → xám; learning/relearning → vàng; review & stability > 7 ngày → xanh dương; stability > 30 ngày → xanh ngọc. Ngưỡng 7 ngày chưa đạt (review nhưng stability ≤ 7) → vàng. Đếm "x/y chữ đã nhớ" (stability > 7) cho Home. Bấm ô → chi tiết Kanji. Màu lấy từ `ColorScheme`/token, chạy được cả dark mode. Logic phân loại thuần + test.
**M9.2 Ghép Kanji 60 giây.** Bảng 4×3: 6 Kanji + 6 nghĩa/Hán-Việt lấy từ Kanji đã có trong SRS (thiếu thì lấy theo bài đã mở; < 6 chữ → báo cần học thêm). Ghép đúng ẩn cặp, hết bảng thì sinh bảng mới, đếm số cặp trong 60 s. Timer theo mốc thời gian (`Clock`), không đếm tick. Kỷ lục = max `activity_records(kind='speed_match')`. Không đụng FSRS.
**M9.3 Bộ chia thể** (`jpack_core/lib/src/learn/conjugation.dart`): đầu vào thể từ điển + `WordClass` (`godan`, `ichidan`, `suru`, `kuru`, `adjI`, `adjNa`). `wordClassFromPos(String? pos)`: ánh xạ chuỗi `pos` của gói (`Động từ nhóm I` → godan, `nhóm II` → ichidan, `nhóm III` → suru/kuru theo đuôi `する`/`来る`/`くる`, `Tính từ -i`/`Tính từ い` → adjI, `Tính từ -na`/`Tính từ な` → adjNa, khác → null). Thể: `masu, masuNeg, te, ta, nai, potential, volitional, ba, passive, causative` (tính từ: `negative, past, pastNegative, te, adverb`). Ngoại lệ bắt buộc: `行く`→`行って/行った`, `ある`→`ない`, `いい`→`よくない/よかった`, `する`/`〜する`, `来る`(`来|く`→`来|こ`), `問う/請う` không cần. Giữ chữ Hán, chỉ đổi okurigana. Test ≥ 60 ca (mỗi nhóm × mỗi thể + ngoại lệ). `distractors(word, cls, form)`: sinh 3 đáp án sai từ lỗi áp nhầm quy tắc (nhầm nhóm I/II, nhầm âm tiện て `って/んで/いて`, quên bỏ い), đảm bảo khác nhau và khác đáp án đúng; không đủ 3 thì lấy thể khác của cùng từ.
**M9.4 Đấu trường Chia thể 60 giây.** Câu hỏi `書きます → Thể て ?` (hiển thị thể ます làm gốc, đáp án theo thể yêu cầu), 4 lựa chọn; chọn thể muốn luyện (lọc). Nguồn: vocab đã cài có `wordClassFromPos != null`. Sai → Mistake Bank (`conj:<vocab_uid>:<form>`, `linked_uids=[vocab_uid]`). Kỷ lục ở `activity_records(kind='conj_blitz')`.
**M9.5 Đấu Boss.** Cụm 5 bài theo `order_index` trong 1 gói (bài cuối có thể < 5). Mở khoá khi ≥ 80% (vocab+kanji+grammar) của cụm đã có trong `srs_cards`. Đề 15 câu: Quick Quiz từ vựng/Kanji (generator có sẵn) + câu `questions` không thuộc đề thi có `linked_uids` trong cụm; thiếu câu thì bù quiz. Đạt ≥ 80% → "Đã chinh phục Phần k" + hiệu ứng chúc mừng; lưu `activity_records(kind='boss', scope_key='boss:<pack>:<k>')`. Lối vào từ danh sách bài (nhóm theo cụm).
**M9.6 Personal Best đề thi.** Màn kết quả: nếu có lượt trước cùng `exam_uid` (lấy lượt gần nhất trước lượt này): tổng điểm `82 → 108 (+26)`, % từng nhóm điểm, chênh thời gian. Logic so sánh thuần + test.
**M9.7** Gỡ trạng thái "Sắp có" của các ô Home tương ứng.

---

### M10 — Ngữ pháp Giai đoạn B (P1, nâng dữ liệu gói)

**M10.1 jpack_core.** Model `GrammarExtras` (`dialogue`, `morphSteps`, `commonMistakes`, `miniDrills` với 3 kiểu `build`/`cloze`/`spot_error`), `Example.highlight`. Validator (chỉ khi trường có mặt): ruby hợp lệ ở mọi chuỗi `*_jp`/`chunks`; `highlight` phải là chuỗi con của `stripRuby(jp)`; `morph_steps[].steps` ≥ 2 phần tử; `cloze.options` 2–6 phần tử không trùng, `correct_index` trong phạm vi; `spot_error.error_index` trong phạm vi, `correction` ≠ chunk sai; `build.chunks` ≥ 3; `type` lạ → lỗi; `audio_ref` theo quy tắc ref hiện có. Thông báo dạng `<file> <jsonPath>: <lý do>`. Gói không có trường mới → hợp lệ như cũ (test). Cập nhật `docs/JPACK_SPEC.md` (mục grammar mở rộng, ví dụ đầy đủ).
**M10.2 Builder & audio.** `jpack_builder` đóng gói/validate trường mới; `tools/voice/gen_audio.mjs` sinh audio cho `dialogue[].jp` (giọng nam/nữ xen kẽ theo `speaker`, nếu script hỗ trợ giọng; không thì 1 giọng, ghi báo cáo), `--dry-run` liệt kê đúng.
**M10.3 content.db v2.** `grammars.extras_json` (§2.2), importer ghi, repository đọc → `GrammarItem.extras`. Test cài gói có/không có extras; cập nhật gói giữ `srs_cards`.
**M10.4 UI học 4 bước** (khi mẫu có extras; không có thì giữ 3 tab M8): Stepper ngang 4 bước theo NP §2: (1) Hội thoại bong bóng chat + loa + `highlight` tô màu; (2) Giải mã: hộp biến đổi `morph_steps` bấm chuyển từng bước, ví dụ tô màu, hộp ❌/✅ `common_mistakes`; (3) So sánh: `compare_notes` (bảng nếu chuỗi có dạng bảng đơn giản, không thì khung chữ); (4) "Luyện nhanh": chạy lần lượt `mini_drills` rồi tới câu hỏi `linked_uids`.
**M10.5 3 drill widget.** `build` (chạm mảnh để xếp, đúng thứ tự gốc của `chunks`; mảnh hiển thị trộn tất định theo seed uid; có nút xoá mảnh), `cloze` (4 lựa chọn), `spot_error` (chạm mảnh sai → chọn sửa trong 4 lựa chọn: `correction` + 3 nhiễu lấy từ các chunk/đáp án khác của cùng mẫu). Chấm điểm thuần trong jpack_core (`scoreDrill`) + test. Sai → Mistake Bank `drill:<grammar_uid>:<i>`; làm lại đúng → resolved; đẩy `grammar_uid` sang SRS (cơ chế có sẵn).
**M10.6 Gói mẫu v1.1.0.** Bổ sung đủ 4 loại trường cho **cả 10 mẫu** của `sample_packs/n5_sample` (nội dung N5 chuẩn, DEV_RULES §6), mỗi mẫu ≥ 1 drill mỗi kiểu; bump `version` 1.1.0, build lại `dist/`, gói < 5 MB, validate sạch.

---

### M11 — Nghe rảnh tay + Huy hiệu (P1/P2)

**M11.1 Playlist thuần.** `CommutePlaylistBuilder`: nguồn = 1 bài / thẻ hay quên (`lapses ≥ 2` hoặc trong Mistake Bank) / thẻ đến hạn; mỗi mục = `[audio từ] → nghỉ 1,5 s → [TTS nghĩa vi] → [audio ví dụ]`; bỏ bước thiếu file. Test.
**M11.2 Phát nền.** Package `audio_service` (hoặc `just_audio_background`, chọn 1, ghi lý do) + `flutter_tts`; thông báo media có Play/Pause/Next; chạy khi tắt màn hình; quyền/manifest Android (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, service khai báo). Không có giọng TTS `vi-VN` → bỏ bước TTS, hiện chữ nghĩa trên thông báo, báo 1 lần trong UI. Màn điều khiển: chọn nguồn, tốc độ 0.75–1.25x, khoảng nghỉ 1–3 s, hẹn giờ tắt 15/30/45 phút. **Không** ghi review_logs (nghe thụ động không phải ôn FSRS). `flutter build apk --debug` bắt buộc.
**M11.3 Huy hiệu.** Định nghĩa tĩnh trong code (id, tên, mô tả, hàm điều kiện thuần trên dữ liệu đã có): chuỗi 7 ngày; 100 thẻ stability > 30 ngày; phủ xanh 100% Kanji Wall của 1 gói; đỗ 1 đề ở chế độ Thi thật; ≥ 80% nhóm Nghe trong 1 lượt thi; 5 Boss chinh phục; kỷ lục Chia thể ≥ 20. Kiểm tra sau mỗi phiên/lượt thi/trò chơi, mở khoá → ghi `achievements` + thông báo nhẹ (SnackBar + âm). Màn "Huy hiệu" (đã/chưa mở, tiến độ). Test từng điều kiện.

---

## 4. QUY TRÌNH THỰC HIỆN & REVIEW

1. Claude giao **1 milestone/lần** cho agent Sonnet kèm: kế hoạch này, `DEV_RULES.md`, `DEV_CHECKLIST.md`, phạm vi task ID.
2. Agent code trong `c:\workspace\ai_project\jp_study\`, chạy kiểm tra theo DEV_RULES §5, báo cáo theo §7.
3. Claude review: đọc diff, chạy lại toàn bộ kiểm tra, đối chiếu checklist, sửa lỗi trực tiếp hoặc trả agent làm lại.
4. Đạt → sao chép `jp_study/` sang worktree `c:\workspace\ai_project_jpstudy_wt` (nhánh `feature/jp-study`), commit 1 commit/milestone (`feat(jp-study): M6 - ...`), không push.
5. Sau M11: báo cáo tổng hợp + danh sách QA thủ công trên máy thật.
