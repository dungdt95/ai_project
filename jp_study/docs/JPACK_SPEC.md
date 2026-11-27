# Đặc tả gói `.jpack` — schema v1

Bản chi tiết của §2 `KE_HOACH_TRIEN_KHAI_CHI_TIET.md`. Validator chính thức là `packages/jpack_core` (`validatePack`); app và `jpack_builder` dùng chung code đó. Nếu tài liệu và code lệch nhau, sửa tài liệu cho khớp code (hoặc báo để đổi code).

## 1. Cấu trúc file

`.jpack` là **ZIP chuẩn**, tên `<pack_id>_v<version>.jpack`. JSON nén DEFLATE, media lưu STORE (không nén lại).

```text
manifest.json                      bắt buộc
data/lessons.json                  mảng — file vắng = mảng rỗng
data/vocab.json                    mảng
data/kanji.json                    mảng
data/grammar.json                  mảng
data/exams.json                    mảng
data/questions.json                object { "passages": [...], "questions": [...] }
media/audio/*.mp3|m4a|ogg|opus
media/images/*.webp|png|jpg|jpeg   (và media/**/*.svg cho svg_ref)
```

Mã hoá UTF-8 (BOM được bỏ qua khi đọc). Trường lạ không có trong spec bị **bỏ qua** (tương thích tiến). Builder chỉ đóng gói các file media **được tham chiếu**; file thừa trong thư mục nguồn bị cảnh báo và không vào gói.

## 2. Quy tắc chung

- `uid`, `pack_id`, id nhóm điểm, id phần thi: regex `^[a-z0-9][a-z0-9_]*$`, tối đa 64 ký tự.
- `uid` **duy nhất trong gói, xuyên mọi loại** (bài, từ, kanji, ngữ pháp, đề, đoạn văn, câu hỏi). Importer (M1) còn từ chối nếu `uid` đang thuộc gói khác. Khuyến nghị tiền tố theo gói (`n5s_v_0001`). Không tái sử dụng `uid` cho nội dung khác nghĩa.
- Mọi `*_ref` (`audio_ref`, `image_ref`, `svg_ref`): đường dẫn tương đối dùng `/`, bắt đầu bằng `media/`, không chứa `..`, `.`, thành phần rỗng, `\`, ký tự điều khiển, không tuyệt đối, không có ổ đĩa (`C:`), đúng đuôi cho phép, **file phải tồn tại**. (Cùng hàm `isSafeEntryPath` dùng chống zip-slip khi giải nén.)
- Cross-reference: `lesson_uid`, `exam_uid`, `passage_uid`, `section_id`, `score_group` phải trỏ tới đối tượng tồn tại → lỗi. `linked_uids` được phép trỏ sang gói khác → chỉ **cảnh báo** nếu không thấy trong gói này.
- Chuỗi tiếng Nhật (ví dụ, `prompt_jp`, `options`, `pieces`, `prompt_prefix/suffix`, `script_jp`, `text_jp`) có thể chứa ruby (mục 3).
- Mọi chuỗi bắt buộc không được rỗng/chỉ khoảng trắng (trừ `prompt_prefix`, `prompt_suffix` của `star_order`).
- Thời gian dùng ISO 8601 (`created_at`). `version` là semver (`MAJOR.MINOR.PATCH`, cho phép hậu tố `-pre`, `+build`).

## 3. Ruby `{漢字|かな}`

- Dạng `{chữ gốc|phần đọc}`: đúng một `|`, chữ gốc không rỗng, phần đọc chỉ gồm hiragana, katakana hoặc `ー`.
- Ngoặc phải cân đối, không lồng nhau; `}` lẻ hoặc `{` thiếu `}` là lỗi.
- Ruby chỉ đặt trên chữ Hán (quy ước nội dung, validator không ép), phần đọc đúng theo ngữ cảnh: `{毎朝|まいあさ}パンを{食|た}べます。`
- API: `parseRuby` → danh sách `RubySegment(text, ruby?)`; `stripRuby` → `毎朝パンを食べます。`; `toKana` → `まいあさパンをたべます。`

## 4. `manifest.json`

```json
{
  "schema_version": 1,
  "pack_id": "n5_sample",
  "name": "JLPT N5 – Gói mẫu",
  "version": "1.0.0",
  "pack_type": "course_pack",
  "jlpt_level": "N5",
  "description": "50 từ, 20 Kanji, 10 ngữ pháp, 1 đề N5 rút gọn.",
  "author": "personal",
  "created_at": "2026-11-26T10:00:00Z",
  "min_app_schema": 1,
  "counts": { "lessons": 5, "vocabs": 50, "kanjis": 20, "grammars": 10, "exams": 1, "questions": 36, "media_files": 116 }
}
```

| Trường | Quy tắc |
|---|---|
| `schema_version` | bắt buộc, hiện chỉ `1` |
| `pack_id` | bắt buộc, regex mục 2, **không chứa `__`** (app dùng hậu tố `__staging`/`__old` cho thư mục tạm) |
| `name`, `version`, `created_at` | bắt buộc |
| `pack_type` | `course_pack` `vocab_pack` `kanji_pack` `grammar_pack` `exam_pack` `dictionary_pack` |
| `jlpt_level` | `N5`…`N1` hoặc `null` (gói hỗn hợp) |
| `description`, `author` | tuỳ chọn |
| `min_app_schema` | mặc định 1; lớn hơn schema app hiểu → từ chối |
| `counts` | **do builder tự tính**; nguồn không cần có. Nếu có (trong gói hoặc nguồn) phải khớp thực tế; file `.jpack` bắt buộc có (`requireCounts`) |

`counts.media_files` = số file media **khác nhau** được tham chiếu bởi dữ liệu. `counts.questions` đếm câu hỏi (không đếm đoạn văn).

## 5. Dữ liệu học

**`lessons.json`**: `[{ "uid", "title", "order_index" }]` — cả ba bắt buộc.

**`vocab.json`**
```json
{ "uid": "n5s_v_0014", "lesson_uid": "n5s_l_02",
  "word": "毎朝", "reading": "まいあさ", "pitch": 1,
  "han_viet": "MỖI TRIÊU", "meaning_vi": "mỗi sáng", "pos": "Danh từ chỉ thời gian",
  "audio_ref": "media/audio/n5s_v_0014.mp3",
  "examples": [{ "jp": "{毎朝|まいあさ}パンを{食|た}べます。", "vi": "Mỗi sáng tôi ăn bánh mì.",
                 "audio_ref": "media/audio/n5s_v_0014_ex1.mp3" }] }
```
Bắt buộc `uid, word, reading, meaning_vi`. `pitch`: số nguyên ≥ 0 hoặc `null` (0 = bằng phẳng). `lesson_uid` nếu có phải tồn tại. `reading` nên chỉ gồm kana (không phải → cảnh báo). `examples[].jp`, `examples[].vi` bắt buộc; `examples[].audio_ref` tuỳ chọn.

**`kanji.json`**
```json
{ "uid": "n5s_k_0016", "lesson_uid": "n5s_l_03", "character": "食", "han_viet": "THỰC",
  "onyomi": ["ショク"], "kunyomi": ["た.べる", "く.う"], "strokes": 9, "radicals": ["食"],
  "meaning_vi": "ăn", "mnemonic_vi": "…", "svg_ref": null }
```
Bắt buộc `uid, character, meaning_vi`. `character` đúng 1 ký tự. `strokes` ≥ 1 hoặc `null`. `svg_ref` là `media/…​.svg` hoặc `null`.

**`grammar.json`**
```json
{ "uid": "n5s_g_0009", "lesson_uid": "n5s_l_05", "pattern": "～てもいいです",
  "structure": "Vて + もいいです", "meaning_vi": "Làm … cũng được",
  "usage_notes": "…", "compare_notes": "Phân biệt với ～てはいけません.",
  "examples": [{ "jp": "ここで{写真|しゃしん}を{撮|と}ってもいいですか。", "vi": "Tôi chụp ảnh ở đây được không?" }] }
```
Bắt buộc `uid, pattern, meaning_vi`.

### 5.1. Mở rộng ngữ pháp (M10) — toàn bộ trường **tuỳ chọn**

Thêm vào mỗi object của `grammar.json`; `schema_version` **vẫn là 1**. Gói không có các trường này vẫn hợp lệ và được cài/hiển thị như cũ (app hiện 3 tab); app cũ đọc gói mới không lỗi (trường lạ bị bỏ qua). Có ít nhất một trường mở rộng ⇒ app M10 hiện luồng học 4 bước (Tình huống → Giải mã → So sánh → Luyện nhanh). Mảng rỗng được coi như không có.

```json
{ "uid": "n5s_g_0009", "pattern": "～てもいいです", "…": "…",
  "examples": [
    { "jp": "ここで{写真|しゃしん}を{撮|と}ってもいいですか。", "vi": "Tôi chụp ảnh ở đây được không?",
      "highlight": "撮ってもいいですか" } ],

  "dialogue": [
    { "speaker": "A", "jp": "ここで{写真|しゃしん}を{撮|と}ってもいいですか。", "vi": "Tôi chụp ảnh ở đây được không?",
      "highlight": "撮ってもいいですか", "audio_ref": "media/audio/n5s_g_0009_d1.mp3" },
    { "speaker": "B", "jp": "はい、{撮|と}ってもいいです。", "vi": "Vâng, chụp cũng được.",
      "highlight": "撮ってもいいです", "audio_ref": "media/audio/n5s_g_0009_d2.mp3" } ],

  "morph_steps": [
    { "label": "Nhóm I (る → って)", "steps": ["{撮|と}る", "{撮|と}って", "{撮|と}ってもいいです"] } ],

  "common_mistakes": [
    { "wrong_jp": "ここで{写真|しゃしん}を{撮|と}るもいいですか。",
      "right_jp": "ここで{写真|しゃしん}を{撮|と}ってもいいですか。",
      "reason_vi": "Phải chia động từ sang thể て trước も." } ],

  "mini_drills": [
    { "type": "build", "chunks": ["ここで", "{写真|しゃしん}を", "{撮|と}っても", "いいですか。"],
      "vi": "Tôi chụp ảnh ở đây được không?", "explanation_vi": "Vて + もいいですか dùng để xin phép." },
    { "type": "cloze", "prompt_jp": "{水|みず}を{飲|の}（　）いいですか。", "hint_vi": "Tôi uống nước được không?",
      "options": ["みても", "んでも", "いても", "むても"], "correct_index": 1, "explanation_vi": "飲む → 飲んで + も." },
    { "type": "spot_error", "sentence_chunks": ["ここで", "{写真|しゃしん}を", "{撮|と}るも", "いいですか。"],
      "error_index": 2, "correction": "{撮|と}っても", "explanation_vi": "Thiếu thể て." } ] }
```

| Trường | Ý nghĩa & quy tắc kiểm tra (chỉ khi trường có mặt) |
| :--- | :--- |
| `examples[].highlight` | (dùng chung cho mọi `examples`, kể cả vocab) cụm cần tô/che; phải là **chuỗi con không rỗng** của `jp` đã bỏ ruby (`stripRuby`). App ưu tiên nó hơn heuristic theo `pattern` (tô màu M8, che chữ khi ôn cloze M7); không có/không khớp thì dùng heuristic như cũ |
| `dialogue[]` | hội thoại mở đầu (khuyến nghị 2–3 câu). `speaker` (nhãn bất kỳ, vd `A`/`B`; người nói đầu tiên hiện bên trái), `jp` (ruby hợp lệ), `vi` bắt buộc; `highlight` như trên; `audio_ref` theo quy tắc ref mục 2 (`media/…`, đuôi âm thanh, file tồn tại) |
| `morph_steps[]` | `label` + `steps[]` **≥ 2 phần tử** (mỗi bước ruby hợp lệ, không rỗng): các dạng biến đổi dần tới mẫu câu |
| `common_mistakes[]` | `wrong_jp`, `right_jp` (ruby hợp lệ), `reason_vi` bắt buộc — hiện hộp ❌/✅ |
| `mini_drills[]` | mỗi phần tử có `type` ∈ `build` / `cloze` / `spot_error` (kiểu lạ → lỗi) và `explanation_vi` bắt buộc |

`mini_drills` theo từng `type`:

| `type` | Trường | Quy tắc |
| :--- | :--- | :--- |
| `build` | `chunks[]`, `vi` | `chunks` ≥ 3 mảnh, **đã ở đúng thứ tự câu**; app tự trộn tất định theo uid; ruby hợp lệ ở mọi mảnh |
| `cloze` | `prompt_jp`, `hint_vi?`, `options[]`, `correct_index` | 2–6 lựa chọn, không trùng nhau (so sánh sau khi bỏ ruby), `0 ≤ correct_index < số lựa chọn`; chỗ trống ghi `（　）`; đúng 1 đáp án đúng |
| `spot_error` | `sentence_chunks[]`, `error_index`, `correction` | `0 ≤ error_index < số mảnh`; `correction` **khác** mảnh sai (sau khi bỏ ruby). App tạo 3 đáp án nhiễu từ các mảnh/đáp án khác của cùng mẫu |

Định danh sinh tự động (không thuộc gói): mỗi drill dùng uid `drill:<grammar_uid>:<index>` (index trong `mini_drills`) cho Sổ lỗi sai (`source = drill`, `linked_uids = [grammar_uid]`). **Thứ tự `mini_drills` không nên đổi/chèn giữa khi cập nhật gói** vì uid gắn với chỉ số; chỉ số không còn → dòng lỗi sai hiện "Nội dung không còn".

Cài đặt: app lưu các trường mở rộng ở `content.db` v2, cột `grammars.extras_json` (NULL với gói cũ); `highlight` của `examples` nằm trong `examples_json`.

## 6. Đề thi

**`exams.json`**
```json
{ "uid": "n5s_exam_01", "title": "Đề N5 rút gọn số 01", "jlpt_level": "N5", "pass_total": 80,
  "score_groups": [
    { "id": "lang_reading", "title": "Kiến thức ngôn ngữ · Đọc hiểu", "max": 120, "cutoff": 38 },
    { "id": "listening", "title": "Nghe hiểu", "max": 60, "cutoff": 19 } ],
  "sections": [
    { "id": "vocab", "title": "Từ vựng", "duration_minutes": 20, "order_index": 1 },
    { "id": "grammar_reading", "title": "Ngữ pháp · Đọc hiểu", "duration_minutes": 40, "order_index": 2 },
    { "id": "listening", "title": "Nghe hiểu", "duration_minutes": 30, "order_index": 3, "strict_single_play": true } ] }
```
Validator kiểm:
- `score_groups`, `sections` không rỗng; id duy nhất trong đề; `max > 0`; `0 ≤ cutoff ≤ max`; `duration_minutes > 0`.
- **Tổng `max` các nhóm = 180.**
- `0 ≤ pass_total ≤ tổng max`. Nếu `jlpt_level` có trong bảng chuẩn và `pass_total` khác chuẩn → cảnh báo.
- Mỗi `score_group` phải có ≥ 1 câu hỏi (lỗi); mỗi `section` không có câu nào → cảnh báo.
- `strict_single_play` (mặc định `false`): phần nghe ở chế độ Thi thật chỉ phát 1 lần, không tua/tạm dừng.

**`questions.json`** = `{ "passages": [ { "uid", "exam_uid?", "text_jp", "text_vi?" } ], "questions": [ … ] }`.

Trường chung của câu hỏi: `uid`, `exam_uid`, `section_id`, `mondai_index`, `order_index`, `question_type`, `score_group`, `points` (mặc định 1, ≥ 1), `explanation_vi` (**bắt buộc**), `linked_uids[]` (tuỳ chọn).

- `exam_uid` ≠ null: đề phải tồn tại, `section_id` phải là một phần của đề đó, `score_group` phải là một nhóm của đề đó.
- `exam_uid` = null: câu luyện tập/bài tập ngữ pháp; `section_id`, `score_group` để `null`.

| `question_type` | Trường riêng | Kiểm tra |
|---|---|---|
| `mcq` | `prompt_jp`, `options[]`, `correct_index` | 2–4 lựa chọn không rỗng; `0 ≤ correct_index < số lựa chọn` |
| `star_order` | `prompt_prefix`, `prompt_suffix`, `pieces[4]`, `star_position`, `correct_order` | đúng 4 mảnh; `star_position` ∈ 0..3; `correct_order` là **hoán vị của [0,1,2,3]** |
| `reading_mcq` | `passage_uid`, `prompt_jp`, `options[]`, `correct_index` | như mcq; đoạn văn phải tồn tại và cùng `exam_uid` với câu hỏi |
| `listening_mcq` | `audio_ref`, `image_ref?`, `prompt_jp?`, `options[]`, `correct_index`, `script_jp`, `script_vi` | như mcq; `audio_ref`/`image_ref` tồn tại |

`star_order`: `correct_order[i]` là chỉ số (trong `pieces`) của mảnh đặt ở ô thứ `i`; câu được sắp theo `prompt_prefix` + 4 ô + `prompt_suffix`, ô thứ `star_position` mang ★. Đáp án = mảnh ở ô ★ = `pieces[correct_order[star_position]]` (thuộc tính `Question.correctAnswer`). Người soạn đảm bảo thứ tự là **duy nhất** (validator không kiểm được).

Quy ước hiển thị trong gói mẫu: ký hiệu `【…】` bao từ cần đọc/viết (thay cho gạch chân), `＿＿＿` hoặc `（　）` là chỗ trống. Với `script_jp` nhiều người nói, mỗi lượt lời một dòng bắt đầu `男：` hoặc `女：` (dòng không nhãn dùng giọng nữ); `gen_audio.mjs` dùng nhãn để chọn giọng.

## 7. Chấm điểm (`jpack_core/scoring`)

- `group_score = round(group_max × Σ points câu đúng / Σ points của nhóm)`; `total = Σ group_score`.
- **Đỗ** ⇔ `total ≥ pass_total` **và** mọi `group_score ≥ cutoff`; trả về danh sách nhóm bị liệt (`failedGroups`) và thông báo tiếng Việt (`failureReasons`, vd `Liệt phần Nghe hiểu (15/60, điểm liệt 19)`).
- Câu bỏ trống = sai. `star_order` đúng khi chọn đúng mảnh ở ô ★.
- Chỉ là **xấp xỉ**: JLPT thật quy đổi điểm theo IRT.

Hằng số chuẩn (`jlptStandards`): N1 100 (3 nhóm 60/19; 110+55 phút) · N2 90 (3 nhóm; 105+50) · N3 95 (3 nhóm; 30+70+40) · N4 90 (120/38 + 60/19; 25+55+35) · N5 80 (120/38 + 60/19; 20+40+30).

## 8. Giới hạn khi nạp (importer, M1)

Số entry ≤ 50 000; tổng dung lượng giải nén ≤ 2 GB; từ chối entry không qua `isSafeEntryPath` hoặc là symlink (`isSymlinkMode`); giải nén bằng stream. Cài đặt tham chiếu là `extractJpack` trong `packages/jpack_core/lib/jpack_io.dart` (app và `jpack_builder` dùng chung): kiểm theo khai báo trước khi ghi, đồng thời đếm số byte thực ghi ra và dừng khi vượt giới hạn (chống zip bomb khai man `size`).

## 9. Định dạng lỗi

`<file> <jsonPath>: <lý do>`, ví dụ:

```text
data/vocab.json [12].audio_ref: file không tồn tại: media/audio/n5s_v_0013.mp3
data/exams.json [0].score_groups: tổng max các nhóm phải bằng 180 (hiện là 170)
data/questions.json questions[3].correct_order: phải là hoán vị của [0,1,2,3] (nhận được [0, 0, 1, 2])
manifest.json counts: số lượng không khớp — vocabs: khai báo 50, thực tế 49
```
