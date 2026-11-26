# KẾ HOẠCH TRIỂN KHAI CHI TIẾT — ỨNG DỤNG HỌC TIẾNG NHẬT ANDROID (FLUTTER + OFFLINE + GÓI `.jpack`)

**Phiên bản:** 1.1 (đã rà soát 26/11/2026) — **tài liệu chuẩn duy nhất để code**. Khi mâu thuẫn với `BAO_CAO_*.md`, theo tài liệu này.
**Nền tảng:** Android (minSdk 24, targetSdk 35). Package: `com.personal.jpstudy`.
**Công nghệ:** Flutter 3.47 / Dart 3.13 + Drift (2 file SQLite) + Google Drive API v3 + **Dart CLI** đóng gói + **Node (msedge-tts)** sinh audio.
**Quy tắc làm việc:** xem `DEV_RULES.md`; tiêu chí nghiệm thu: `DEV_CHECKLIST.md`.

---

## 0. NHẬT KÝ RÀ SOÁT (v1.0 → v1.1)

| # | Vấn đề ở v1.0 | Sửa ở v1.1 |
|---|---|---|
| 1 | Đường dẫn `d:\ai_workspace\JP_study` không tồn tại | `c:\workspace\ai_project\jp_study\` |
| 2 | Pack Builder dùng Python — máy **không có Python**, không có ffmpeg | Builder viết bằng **Dart CLI**, dùng chung thư viện `jpack_core` với app (validator & model giống hệt nhau 2 phía). Audio sinh bằng Node + `msedge-tts` (đã chạy được trong `kids_english_app`) |
| 3 | Audio `.opus` cần ffmpeg để chuyển đổi | Mặc định **MP3 24 kHz / 48 kbps mono** (Edge TTS xuất trực tiếp). Spec vẫn chấp nhận `.mp3 .m4a .ogg .opus` |
| 4 | `score_group` gắn vào *section* → sai với N3 (phần "Ngữ pháp·Đọc hiểu" chứa cả nhóm *Kiến thức ngôn ngữ* lẫn *Đọc hiểu*) | `score_groups` khai báo ở cấp đề; **mỗi câu hỏi** mang `score_group` + `points`. Có công thức quy đổi thang 180 rõ ràng (§2.4) |
| 5 | Không nói cách xử lý item bị **xoá** khi cập nhật gói | Cập nhật = **thay toàn bộ dữ liệu của `pack_id`** trong 1 transaction; tiến độ theo `uid` vẫn giữ (item mồ côi bị ẩn, không xoá) |
| 6 | `uid` có thể trùng giữa 2 gói khác nhau | `uid` duy nhất toàn cục; importer **từ chối** gói nếu `uid` đang thuộc gói khác |
| 7 | Trường `furigana` là chuỗi kana rời, không ghép được vào từng chữ Hán | Cú pháp ruby trong câu: `{毎朝|まいあさ}パンを{食|た}べます。` |
| 8 | Thiếu chống **zip-slip**, giới hạn dung lượng, dọn file tạm khi crash | Bổ sung vào quy trình nạp (§4.2) |
| 9 | Timer thi đếm bằng tick → sai khi app ra nền; không có bảng lưu nháp | Timer tính theo **đồng hồ thực** (`started_at` + `duration`); bảng `exam_sessions` lưu nháp |
| 10 | Nghe hiểu 30–55 phút có thể bị tắt màn hình | `wakelock_plus` giữ màn hình trong phòng thi |
| 11 | OAuth: `drive.file` không đọc được file bạn upload từ PC; chế độ Testing hết hạn token ~7 ngày | `drive.readonly` để đọc gói + `drive.file` để ghi backup; chấp nhận đăng nhập lại khi token hết hạn (chỉ cần mạng lúc tải) |
| 12 | Drive OAuth cần bạn tự cấu hình Google Cloud → agent không tự test được | Làm **nạp file cục bộ trước** (M1.3), Drive sau (M1.5) qua interface `PackSource` có bản giả (fake) để test |
| 13 | `pack_type` 2 tài liệu không khớp (`vocab_kanji_pack` vs `vocab_pack`/`kanji_pack`) | Chốt 6 loại ở §2.1 |
| 14 | Thiếu schema `lessons.json`, `kanji.json`, `questions.json` | Bổ sung đầy đủ ở §2.2–2.3 |
| 15 | Quiz tự sinh không có `uid` câu hỏi để lưu Mistake Bank | uid tổng hợp: `quiz:<kiểu>:<item_uid>` |
| 16 | Dữ liệu từ điển tiếng Việt (JMdict chỉ có tiếng Anh) chưa rõ nguồn; KanjiVG 2.136 chữ là phần việc lớn | Chuyển **M5.1 Từ điển** và **M5.2 KanjiVG** thành ưu tiên P1 (sau khi app chính dùng ổn) |
| 17 | Không có thiết bị Android cắm sẵn để agent chạy thử | Agent nghiệm thu bằng `flutter analyze`, `flutter test`, `flutter build apk --debug`; phần chạy thật trên máy do bạn làm theo §6 |

---

## 1. CẤU TRÚC WORKSPACE & THƯ VIỆN

### 1.1. Cấu trúc monorepo `c:\workspace\ai_project\jp_study\`
```text
jp_study/
├── packages/
│   └── jpack_core/               # Thư viện Dart THUẦN (không phụ thuộc Flutter) dùng chung cho app + builder
│       ├── lib/src/models/       # Manifest, Vocab, Kanji, Grammar, Lesson, Exam, Question...
│       ├── lib/src/validate/     # Validator spec v1 (báo lỗi: file + đường dẫn JSON + lý do)
│       ├── lib/src/ruby/         # Parser cú pháp {漢字|かな}
│       ├── lib/src/scoring/      # Chấm điểm JLPT (thang 180, điểm liệt) — thuần, có test
│       └── test/
├── tools/
│   ├── jpack_builder/            # Dart CLI: validate → đóng gói .jpack → sinh catalog.json
│   │   └── bin/jpack_builder.dart
│   └── voice/                    # Node: gen_audio.mjs (msedge-tts) sinh MP3 còn thiếu theo audio_ref
├── app/                          # Flutter Android app
│   ├── android/
│   ├── lib/
│   │   ├── core/                 # theme, router, clock, errors, utils
│   │   ├── data/
│   │   │   ├── content_db/       # Drift: content.db
│   │   │   ├── progress_db/      # Drift: progress.db
│   │   │   ├── packs/            # PackSource (local/drive), importer, storage media
│   │   │   └── srs/              # SrsScheduler (bọc thư viện fsrs)
│   │   └── features/
│   │       ├── pack_manager/  vocab/  grammar/  kanji/  review/
│   │       ├── quiz/  mistakes/  exam/  notes/  stats_backup/  settings/
│   └── test/
├── sample_packs/
│   └── n5_sample/                # Nguồn JSON + media của gói mẫu
├── dist/                         # File .jpack đã build (gitignore)
└── docs/
    ├── JPACK_SPEC.md             # Đặc tả gói v1 (bản chi tiết của §2)
    └── GOOGLE_CLOUD_SETUP.md     # Hướng dẫn tạo OAuth client cho bạn tự làm
```

### 1.2. Thư viện
| Nhóm | Package | Ghi chú |
|---|---|---|
| State & Routing | `flutter_riverpod`, `go_router` | |
| SQLite | `drift`, `drift_flutter` (hoặc `sqlite3_flutter_libs`), `path_provider`, `path` | FTS5 có sẵn trong sqlite3 bản đóng kèm |
| Drive | `google_sign_in` (v7), `http` | Tham khảo cách gọi ở `kids_english_app/app/lib/data/drive_sync_service.dart` (chỉ đọc, không sửa) |
| File | `archive` (v4, dùng `InputFileStream`), `file_picker`, `crypto` | **Không** `readAsBytes` cả file `.jpack` |
| SRS | `fsrs` | Bọc sau interface `SrsScheduler`, khoá version |
| Audio | `just_audio`, `wakelock_plus` | |
| Biểu đồ | `fl_chart` (heatmap tự vẽ bằng `CustomPaint`/Grid) | Bỏ `flutter_heatmap_calendar` (ít bảo trì) |
| Kanji (P1) | `flutter_svg` | |
| Builder | `args`, `archive`, `crypto`, `path` + `jpack_core` | |

---

## 2. ĐẶC TẢ GÓI `.jpack` (SCHEMA v1)

File `.jpack` = **ZIP chuẩn**. Media lưu chế độ STORE (không nén lại MP3), JSON nén DEFLATE.
```text
<pack_id>_v<version>.jpack
├── manifest.json                 # bắt buộc
├── data/lessons.json  vocab.json  kanji.json  grammar.json  exams.json  questions.json   # tuỳ loại gói, file nào không có = mảng rỗng
└── media/audio/*.mp3   media/images/*.webp|png|jpg
```

**Quy tắc chung (validator bắt buộc kiểm):**
- `uid`, `pack_id`: regex `^[a-z0-9][a-z0-9_]*$`, ≤ 64 ký tự; `pack_id` không chứa `__`. `uid` **duy nhất trong gói** và **duy nhất toàn cục** (khuyến nghị tiền tố theo gói, VD `n5s_v_0001`). Không bao giờ tái sử dụng `uid` cho nội dung khác nghĩa.
- Mọi `*_ref` là đường dẫn tương đối, bắt đầu bằng `media/`, không chứa `..`, không bắt đầu bằng `/`, và **file phải tồn tại** trong gói.
- Mọi tham chiếu chéo (`lesson_uid`, `exam_uid`, `linked_uids`, `passage_uid`) phải trỏ tới uid tồn tại (trong gói, hoặc — với `linked_uids` — được phép trỏ gói khác nhưng builder cảnh báo).
- Chuỗi tiếng Nhật có thể chứa ruby `{漢字|かな}`. Validator kiểm cặp ngoặc hợp lệ, phần `かな` chỉ chứa kana/ー.

### 2.1. `manifest.json`
```json
{
  "schema_version": 1,
  "pack_id": "n5_sample",
  "name": "JLPT N5 – Gói mẫu",
  "version": "1.0.0",
  "pack_type": "course_pack",
  "jlpt_level": "N5",
  "description": "50 từ, 20 Kanji, 10 ngữ pháp, 1 đề rút gọn.",
  "author": "personal",
  "created_at": "2026-11-26T10:00:00Z",
  "min_app_schema": 1,
  "counts": { "lessons": 5, "vocabs": 50, "kanjis": 20, "grammars": 10, "exams": 1, "questions": 30, "media_files": 120 }
}
```
- `pack_type`: `course_pack` | `vocab_pack` | `kanji_pack` | `grammar_pack` | `exam_pack` | `dictionary_pack`.
- `jlpt_level`: `N5`…`N1` hoặc `null` (gói hỗn hợp).
- `version`: semver. `counts` do builder **tự tính** (không nhập tay); importer kiểm khớp.

### 2.2. Dữ liệu học
**`lessons.json`**: `[{ "uid": "n5s_l_01", "title": "Bài 1 – Chào hỏi", "order_index": 1 }]`

**`vocab.json`**
```json
[{
  "uid": "n5s_v_0001", "lesson_uid": "n5s_l_01",
  "word": "食べる", "reading": "たべる", "pitch": 2,
  "han_viet": "THỰC", "meaning_vi": "ăn", "pos": "Động từ nhóm II",
  "audio_ref": "media/audio/n5s_v_0001.mp3",
  "examples": [{ "jp": "{毎朝|まいあさ}パンを{食|た}べます。", "vi": "Mỗi sáng tôi ăn bánh mì.", "audio_ref": "media/audio/n5s_v_0001_ex1.mp3" }]
}]
```
Bắt buộc: `uid, word, reading, meaning_vi`. `pitch`: số nguyên ≥ 0 hoặc null.

**`kanji.json`**
```json
[{ "uid": "n5s_k_0001", "lesson_uid": "n5s_l_01", "character": "食", "han_viet": "THỰC",
   "onyomi": ["ショク"], "kunyomi": ["た.べる", "く.う"], "strokes": 9, "radicals": ["食"],
   "meaning_vi": "ăn", "mnemonic_vi": "...", "svg_ref": null }]
```

**`grammar.json`**
```json
[{ "uid": "n5s_g_0001", "lesson_uid": "n5s_l_03", "pattern": "～てもいいです",
   "structure": "Vて + もいいです", "meaning_vi": "Làm … cũng được",
   "usage_notes": "...", "compare_notes": "Phân biệt với ～てはいけません.",
   "examples": [{ "jp": "ここで{写真|しゃしん}を{撮|と}ってもいいですか。", "vi": "Tôi chụp ảnh ở đây được không?" }] }]
```

### 2.3. Đề thi & câu hỏi
**`exams.json`**
```json
[{
  "uid": "n5s_exam_01", "title": "Đề N5 rút gọn số 01", "jlpt_level": "N5",
  "pass_total": 80,
  "score_groups": [
    { "id": "lang_reading", "title": "Kiến thức ngôn ngữ · Đọc hiểu", "max": 120, "cutoff": 38 },
    { "id": "listening", "title": "Nghe hiểu", "max": 60, "cutoff": 19 }
  ],
  "sections": [
    { "id": "vocab", "title": "Từ vựng", "duration_minutes": 20, "order_index": 1 },
    { "id": "grammar_reading", "title": "Ngữ pháp · Đọc hiểu", "duration_minutes": 40, "order_index": 2 },
    { "id": "listening", "title": "Nghe hiểu", "duration_minutes": 30, "order_index": 3, "strict_single_play": true }
  ]
}]
```
Validator kiểm: tổng `max` các nhóm = 180; mọi câu trong đề thuộc 1 section và 1 score_group hợp lệ; mỗi score_group có ≥ 1 câu.

**`questions.json`** — trường chung: `uid, exam_uid (null = câu luyện tập/bài tập ngữ pháp), section_id, mondai_index, order_index, question_type, score_group, points (mặc định 1), explanation_vi, linked_uids[]`.

| `question_type` | Trường riêng | Đáp án |
|---|---|---|
| `mcq` | `prompt_jp`, `options[]` (2–4 chuỗi) | `correct_index` |
| `star_order` | `prompt_prefix`, `prompt_suffix`, `pieces[4]`, `star_position` (0–3) | `correct_order` = hoán vị 4 chỉ số của `pieces`; đáp án câu hỏi = mảnh nằm ở `star_position` |
| `reading_mcq` | `passage_uid`, `prompt_jp`, `options[]` | `correct_index` |
| `listening_mcq` | `audio_ref`, `image_ref?`, `prompt_jp?`, `options[]`, `script_jp`, `script_vi` | `correct_index` |

Đoạn văn đọc hiểu nằm trong `"passages": [{ "uid", "exam_uid", "text_jp", "text_vi?" }]` ở cùng file `questions.json` (file có dạng `{ "passages": [...], "questions": [...] }`).

### 2.4. Quy tắc chấm điểm (module `jpack_core/scoring`)
- `group_score = round(group_max × Σ points câu đúng / Σ points của nhóm)`; `total = Σ group_score`.
- **Đỗ** ⇔ `total ≥ pass_total` **và** mọi `group_score ≥ cutoff`. Trả về danh sách nhóm bị liệt.
- Câu bỏ trống = sai. `star_order` đúng khi chọn đúng mảnh tại vị trí ★.
- Đây là **xấp xỉ** (JLPT thật dùng điểm quy đổi theo IRT) — ghi chú điều này trên màn hình kết quả.

Thông số chuẩn JLPT (từ 2020) để builder/mẫu đề dùng:

| Cấp | Phần thi (phút) | Nhóm điểm (max / liệt) | Đỗ |
|---|---|---|---|
| N1 | Ngôn ngữ·Đọc 110, Nghe 55 | Ngôn ngữ 60/19, Đọc 60/19, Nghe 60/19 | 100 |
| N2 | Ngôn ngữ·Đọc 105, Nghe 50 | 60/19, 60/19, 60/19 | 90 |
| N3 | Từ vựng 30, Ngữ pháp·Đọc 70, Nghe 40 | 60/19, 60/19, 60/19 | 95 |
| N4 | Từ vựng 25, Ngữ pháp·Đọc 55, Nghe 35 | Ngôn ngữ·Đọc 120/38, Nghe 60/19 | 90 |
| N5 | Từ vựng 20, Ngữ pháp·Đọc 40, Nghe 30 | Ngôn ngữ·Đọc 120/38, Nghe 60/19 | 80 |

---

## 3. DUAL-SQLITE (DRIFT)

### 3.1. `content.db` — **dữ liệu có thể dựng lại** từ gói (hỏng thì xoá & nạp lại gói)
| Bảng | Cột chính | Ghi chú |
|---|---|---|
| `packs` | `pack_id PK, name, version, pack_type, jlpt_level, source (local/drive), drive_file_id?, md5?, is_enabled, size_bytes, media_dir, installed_at` | |
| `lessons` | `uid PK, pack_id, title, order_index` | |
| `vocabs` | `uid PK, pack_id, lesson_uid, word, reading, pitch, han_viet, meaning_vi, pos, audio_path, examples_json` | idx `(pack_id, lesson_uid)` |
| `kanjis` | `uid PK, pack_id, lesson_uid, character, han_viet, onyomi_json, kunyomi_json, strokes, radicals_json, meaning_vi, mnemonic_vi, svg_path` | idx `character` |
| `grammars` | `uid PK, pack_id, lesson_uid, pattern, structure, meaning_vi, usage_notes, compare_notes, examples_json` | |
| `exams` | `uid PK, pack_id, title, jlpt_level, pass_total, score_groups_json, sections_json` | |
| `passages` | `uid PK, pack_id, exam_uid, text_jp, text_vi` | |
| `questions` | `uid PK, pack_id, exam_uid, section_id, mondai_index, order_index, question_type, score_group, points, payload_json, explanation_vi, linked_uids_json` | idx `(exam_uid, section_id, order_index)` |
| `dict_entries` (P1) | `uid PK, pack_id, word, reading, meaning_vi, pos` + bảng ảo FTS5 | |

Mọi bảng có `pack_id` và FK logic; xoá gói = `DELETE ... WHERE pack_id = ?` trên mọi bảng trong 1 transaction.

### 3.2. `progress.db` — **dữ liệu cá nhân, không bao giờ bị xoá khi đổi gói**
| Bảng | Cột chính |
|---|---|
| `srs_cards` | `item_uid PK, item_type (vocab/kanji/grammar/note), state, stability, difficulty, step, reps, lapses, due_at, last_review_at, created_at` |
| `review_logs` | `id PK, item_uid, rating 1–4, reviewed_at, duration_ms, is_cram` |
| `exam_sessions` | `id PK, exam_uid, mode, current_section_id, section_started_at_json, answers_json, flags_json, status (in_progress/submitted/abandoned), updated_at` — nháp bài thi |
| `exam_attempts` | `id PK, exam_uid, mode, answers_json, group_scores_json, total_score, is_passed, failed_groups_json, duration_sec, taken_at` |
| `mistake_bank` | `question_uid PK, source (exam/quiz/drill), item_uids_json, wrong_count, last_wrong_at, is_resolved` |
| `personal_notes` | `uid PK (note_<timestamp>), item_type, title, reading, meaning_vi, note, created_at, updated_at` |
| `app_settings` | `key PK, value` (`drive_folder_id`, `daily_new_cards`, `target_retention`, `theme_mode`, `show_furigana`...) |

- `srs_cards.state`: 0 = thẻ mới (app tự quy ước; package `fsrs` 2.0.1 không có trạng thái này), 1 learning, 2 review, 3 relearning. `reps`/`lapses` do app tự đếm.
- `exam_sessions.flags_json` là object `{flags[], played[], cursor, ended_at}` (played = câu nghe đã phát ở Thi thật; vẫn đọc được dạng mảng cũ). Đáp án trong `answers_json`: chỉ số lựa chọn (`int`), riêng `star_order` là mảng 4 ô.
- `review_logs` có thể chứa dòng `is_cram = 1` (ôn cấp tốc, dùng cho thống kê); mọi truy vấn lịch ôn và giới hạn thẻ mới/ngày phải lọc `is_cram = 0`.
- Migration Drift **chỉ cộng dồn** (không drop cột/bảng chứa dữ liệu người dùng). Có test migration.
- Thời gian lưu UTC (epoch ms). Mọi chỗ lấy "bây giờ" đi qua `Clock` inject được.

---

## 4. GOOGLE DRIVE & QUY TRÌNH NẠP GÓI

### 4.1. Bạn tự cấu hình Google Cloud (1 lần) — agent viết hướng dẫn chi tiết ở `docs/GOOGLE_CLOUD_SETUP.md`
1. Tạo project, bật **Google Drive API**.
2. OAuth consent: External, trạng thái **Testing**, thêm email của bạn vào Test users; scope `drive.readonly` + `drive.file`.
3. Tạo OAuth Client **Android** (package `com.personal.jpstudy` + SHA-1 debug và release) và 1 OAuth Client **Web** (dùng làm `serverClientId` nếu `google_sign_in` v7 yêu cầu).
4. Lưu ý: app ở chế độ Testing có thể phải đăng nhập lại sau ~7 ngày — chỉ ảnh hưởng lúc tải gói/backup.

### 4.2. Quy trình nạp gói an toàn (dùng chung cho nguồn Local & Drive)
```text
PackSource (LocalFilePackSource | DrivePackSource | FakePackSource)
  └─ list() → [RemotePack{id, name, size, md5?, modifiedTime}]   (Drive: duyệt đệ quy folder, trashed=false, đuôi .jpack)
  └─ download(id, onProgress, cancelToken) → File tạm trong cache/

PackImporter.install(File jpack):
 1. (Drive) so MD5 file tạm với md5Checksum → lệch = lỗi, xoá file tạm.
 2. Đọc manifest.json trước (đọc riêng 1 entry); kiểm schema_version, kích thước giải nén ≤ 2 GB, số entry ≤ 50 000.
 3. Giải nén streaming (InputFileStream) vào packs/<pack_id>__staging/ — từ chối entry có `..`, đường dẫn tuyệt đối, symlink (zip-slip).
 4. Validate toàn bộ bằng jpack_core (cùng code với builder); kiểm uid không thuộc gói khác.
 5. content.db: BEGIN → DELETE mọi bảng WHERE pack_id → INSERT dữ liệu mới → UPDATE/INSERT packs → COMMIT. Lỗi = ROLLBACK.
 6. Đổi thư mục: packs/<pack_id> → __old, __staging → packs/<pack_id>, xoá __old. Xoá file tạm.
 7. Khởi động app: dọn mọi __staging/__old/cache/*.jpack còn sót (crash giữa chừng).
Trạng thái hiển thị: ☁️ Chưa tải · ✅ Đã cài · 🔄 Có bản mới (md5 hoặc version khác) · ⚠️ Lỗi (thông báo tiếng Việt, rõ nguyên nhân).
```

---

## 5. LỘ TRÌNH MILESTONE

Ưu tiên: **P0** = phải có để dùng hằng ngày; **P1** = làm sau khi P0 ổn định.

### M0 — Chuẩn gói, `jpack_core`, Builder, gói mẫu (P0)
| ID | Công việc | DoD |
|---|---|---|
| M0.1 | Tạo khung monorepo, `.gitignore` (Flutter, Dart, Node, `dist/`), `README.md` | Cấu trúc đúng §1.1 |
| M0.2 | `packages/jpack_core`: model + `fromJson/toJson`, validator spec v1, parser ruby, scoring JLPT | `dart test` xanh; test có các ca lỗi (uid trùng, ref thiếu, zip-slip path, ruby sai, tổng max ≠ 180, đề N3 liệt Nghe 15/60 với tổng 110 → TRƯỢT) |
| M0.3 | `docs/JPACK_SPEC.md` (bản chi tiết của §2, kèm ví dụ) | Khớp code validator |
| M0.4 | `tools/jpack_builder`: `validate <src>`, `build <src> --out <dir>` (tự tính counts, STORE media, tên file `<pack_id>_v<version>.jpack`), `catalog <dir>` | Lỗi in dạng `data/vocab.json [12].audio_ref: file không tồn tại`; exit code ≠ 0 khi lỗi; có test |
| M0.5 | `tools/voice/gen_audio.mjs`: đọc nguồn, sinh MP3 còn thiếu theo `audio_ref` (từ: `reading`; ví dụ: `jp` đã bỏ ruby; nghe hiểu: `script_jp`), `--dry-run` | Không ghi đè file đã có |
| M0.6 | `sample_packs/n5_sample`: 5 bài, 50 từ (có audio), 20 Kanji, 10 ngữ pháp + 10 câu bài tập, 1 đề N5 rút gọn đủ 3 phần (≥ 6 câu/phần, có `star_order`, `reading_mcq`, `listening_mcq` có audio) | Build ra `dist/n5_sample_v1.0.0.jpack` < 5 MB; nội dung tiếng Nhật đúng chuẩn N5 |

### M1 — Khung app, Dual-SQLite, Pack Manager (P0)
| ID | Công việc | DoD |
|---|---|---|
| M1.1 | Tạo Flutter app (Android, `com.personal.jpstudy`), Riverpod, GoRouter, theme sáng/tối, font hiển thị tốt chữ Nhật, widget `RubyText` render `{漢字|かな}` (bật/tắt furigana toàn cục) | `flutter analyze` sạch, `flutter build apk --debug` thành công |
| M1.2 | Drift `content.db` + `progress.db`, DAO cơ bản, `Clock` | Test DAO với DB in-memory xanh |
| M1.3 | `PackImporter` + `LocalFilePackSource` (File Picker) theo §4.2 | Test: cài gói mẫu; cài lại v1.0.1 sửa nghĩa 2 từ & bớt 1 từ → nghĩa mới, từ bị bớt biến mất, `srs_cards` nguyên vẹn; gói hỏng giữa chừng → rollback, không còn rác |
| M1.4 | Màn hình Pack Manager: danh sách, bật/tắt, xoá, dung lượng, nạp file | Hoạt động với gói mẫu |
| M1.5 | `DrivePackSource` (Google Sign-In v7 + Drive v3 REST) + màn hình nhập Folder ID + `docs/GOOGLE_CLOUD_SETUP.md` | Test với HTTP giả (duyệt thư mục con, so md5); chạy thật do bạn kiểm |

### M2 — Học Từ vựng & Ngữ pháp (P0)
| ID | Công việc | DoD |
|---|---|---|
| M2.1 | Danh sách bài học (lọc gói đang bật/cấp độ), chi tiết từ: Hán tự, ruby, Hán-Việt, pitch, ví dụ, audio cục bộ | Audio phát offline |
| M2.2 | Flashcard (lật, tự phát âm, "Thêm vào ôn tập" → tạo `srs_cards`) | |
| M2.3 | Màn hình ngữ pháp (cấu trúc, giải thích, so sánh, ví dụ) | |
| M2.4 | Bài tập ngữ pháp: `mcq` + `star_order` (chọn mảnh vào 4 ô, chấm ngay, giải thích) | Widget test cho star_order |

### M3 — FSRS, Quiz, Mistake Bank (P0)
| ID | Công việc | DoD |
|---|---|---|
| M3.1 | `SrsScheduler` bọc `fsrs`, lưu `srs_cards` + `review_logs` | Unit test với Clock cố định: 4 mức đánh giá ra `due_at` tăng dần Again<Hard<Good<Easy |
| M3.2 | Ôn tập hằng ngày (lọc loại thẻ, giới hạn thẻ mới/ngày), Cram Mode (**không ghi** `srs_cards`), số thẻ đến hạn ở Home | |
| M3.3 | Quick Quiz tự sinh (nghĩa↔từ, đọc Kanji) từ gói đang bật, chọn số câu | uid câu `quiz:<kiểu>:<item_uid>` |
| M3.4 | Mistake Bank: tự lưu câu sai, làm lại đúng → `is_resolved`; 1 chạm đẩy `linked_uids` sang SRS | |

### M4 — Phòng thi JLPT (P0)
| ID | Công việc | DoD |
|---|---|---|
| M4.1 | Danh sách đề (lọc cấp), chọn Thi thật / Luyện tập, hiện số lần thi & điểm cao nhất | |
| M4.2 | Engine thi: timer theo đồng hồ thực từng phần, hết giờ tự chuyển phần, điều hướng câu, Flag, lưu nháp `exam_sessions` mỗi lần trả lời, khôi phục khi mở lại | Test: kill app giữa chừng → mở lại đúng câu & thời gian còn lại |
| M4.3 | Dokkai chia màn hình kéo được; Choukai: ảnh, Thi thật phát 1 lần không tua/không tạm dừng, Luyện tập tua/tốc độ 0.75–1.25x/lặp A–B/script; `wakelock_plus` | |
| M4.4 | Kết quả: điểm từng nhóm + tổng, Đỗ/Trượt, cảnh báo liệt, xem lại đáp án + giải thích + script, "Đẩy kiến thức sai sang ôn tập" | Dùng `jpack_core/scoring`; test ca N3 110/180, Nghe 15 → TRƯỢT "Liệt phần Nghe hiểu" |

### M5 — Tiện ích & phát hành
| ID | Ưu tiên | Công việc | DoD |
|---|---|---|---|
| M5.1 | P0 | Backup/Restore: `VACUUM INTO` → file `.jpbackup` (zip: progress.db + meta.json) xuất cục bộ & lên `_Backups/` trên Drive; restore kiểm schema rồi thay file an toàn | Test: backup → xoá DB → restore → đủ thẻ, lịch sử thi, sổ tay |
| M5.2 | P0 | Sổ tay cá nhân (Quick Add) + đưa vào ôn tập | |
| M5.3 | P0 | Thống kê: heatmap ngày ôn, biểu đồ điểm thi | |
| M5.4 | P0 | Build release APK ký `release.keystore` (hướng dẫn tạo key, không commit key) | |
| M5.5 | P1 | Từ điển offline FTS5 + chạm tra từ (cần chốt nguồn dữ liệu Nhật–Việt trước) | Tra < 30 ms |
| M5.6 | P1 | Kanji + KanjiVG (thứ tự nét, vẽ tay) | |

---

## 6. QA THỦ CÔNG TRÊN MÁY THẬT (bạn thực hiện, sau M4 và M5)
1. **Chế độ máy bay:** nạp gói → bật máy bay → học, nghe, ôn, làm trọn 1 đề → không lỗi mạng/crash.
2. **Cập nhật giữ tiến độ:** ôn 10 từ → sửa nghĩa 2 từ, build `v1.0.1`, upload Drive → Cập nhật → nghĩa mới, lịch ôn giữ nguyên.
3. **Gói lớn:** gói ~250 MB → không OOM, không rác file tạm.
4. **Điểm liệt:** đề N3 tổng 110, Nghe 15 → TRƯỢT + "Liệt phần Nghe hiểu".
5. **Backup/Restore:** backup Drive → Clear data → restore → nguyên vẹn.
6. **Thi nền:** đang thi bấm Home 5 phút → quay lại thời gian đã trừ đúng 5 phút; khoá màn hình trong lúc nghe → audio không bị ngắt.
