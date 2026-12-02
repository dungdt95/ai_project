# BÁO CÁO KHẢO SÁT & KẾ HOẠCH PHÁT TRIỂN: ỨNG DỤNG HỌC TIẾNG NHẬT CÁ NHÂN (OFFLINE-FIRST & MODULAR PACKS)

> **Lưu ý (26/11/2026):** Đây là tài liệu định hướng. Đặc tả kỹ thuật chuẩn để code là `KE_HOACH_TRIEN_KHAI_CHI_TIET.md` v1.1 — các điểm khác biệt (Dart thay Python, MP3 thay Opus, đường dẫn `D:\workspace\ai_project\jp_study`, cấu trúc điểm JLPT…) xem mục 0 của tài liệu đó.

**Ngày lập báo cáo:** 26/11/2026  
**Định hướng sản phẩm:** Ứng dụng di động sử dụng **cá nhân** (phi thương mại), hoạt động **100% Offline**, kiến trúc **tách biệt Engine và Nội dung** — toàn bộ Từ vựng, Ngữ pháp, Bài thi JLPT và Audio được nạp/mở rộng linh hoạt qua các **Gói nội dung rời (Content Packs)**.

---

## 1. TƯ DUY KIẾN TRÚC & LỢI THẾ CỦA MÔ HÌNH CÁ NHÂN OFFLINE

Khi chuyển từ ứng dụng thương mại sang **ứng dụng cá nhân Offline + Nạp gói rời**, bài toán kỹ thuật trở nên **tinh gọn hơn 60%** nhưng lại **linh hoạt và mạnh mẽ hơn nhiều** cho việc học thực tế:

- **Chi phí vận hành = 0đ:** Không cần thuê Server Backend, Database Cloud, CDN hay duy trì tài khoản đăng nhập.
- **Tốc độ tức thì & Học mọi lúc mọi nơi:** Toàn bộ dữ liệu và audio nằm trên máy (SQLite + file cục bộ), không độ trễ mạng, không quảng cáo, dùng tốt trên máy bay, tàu điện.
- **Tách biệt hoàn toàn "App Engine" và "Dữ liệu học":**
  - Bản thân app là một **cỗ máy học & thi chuẩn JLPT** gọn nhẹ.
  - Khi muốn học thêm N4, N3, *Minna no Nihongo*, *Soumatome*, hay thêm 5 bộ đề thi thử mới → chỉ cần **nạp thêm file gói (`.jpack`)** vào app mà **không cần build hay cài đặt lại ứng dụng**.
- **Toàn quyền làm chủ dữ liệu (Data Ownership):** Tiến độ học (FSRS, lịch sử thi, ghi chú cá nhân) tách riêng khỏi gói nội dung, dễ dàng sao lưu/khôi phục bằng 1 file duy nhất.

```mermaid
flowchart LR
    subgraph PC ["Máy tính cá nhân (Tạo / Đóng gói nội dung)"]
        SRC["Nguồn dữ liệu<br/>(CSV, Excel, Anki .apkg,<br/>JMdict, VOICEVOX Audio)"] --> CLI["Pack Builder CLI<br/>(Python Script)"]
        CLI --> PACK["Gói nội dung rời<br/>(*.jpack / *.zip)"]
    end

    subgraph GDrive ["Google Drive cá nhân"]
        FOLDER["Folder: JP_Study_Packs/<br/>├── catalog.json (tùy chọn)<br/>├── N5/, N4/, N3/... (*.jpack)<br/>└── Backup/ (progress.db)"]
    end

    subgraph Mobile ["Mobile App (Học 100% Offline)"]
        PM["Pack Manager &<br/>Drive Folder Reader"]
        CDB[("Content DB<br/>(SQLite + Media Files)")]
        PDB[("Progress DB<br/>(FSRS, Điểm thi, Lỗi sai)")]
        ENG["Learning & JLPT<br/>Exam Engine"]

        PACK -->|Upload lên Drive| FOLDER
        FOLDER <-->|Quét folder, tải gói & Backup<br/>(chỉ cần mạng lúc tải)| PM
        PM --> CDB
        PM <--> PDB
        CDB <--> ENG
        PDB <--> ENG
    end
```

---

## 2. KHẢO SÁT CÁC MÔ HÌNH TƯƠNG TỰ & BÀI HỌC THIẾT KẾ

Để thiết kế mô hình **Offline + Gói nội dung rời** tối ưu, ta khảo sát 4 công cụ thực tế nổi tiếng nhất ở mảng Local-First:

| Công cụ tham chiếu | Cách họ làm rất tốt | Điểm yếu khi dùng học JLPT | Bài học rút ra cho App của bạn |
| :--- | :--- | :--- | :--- |
| **Anki** (`.apkg`) | Định dạng gói `.apkg` (ZIP chứa SQLite + media) cực kỳ bền bỉ; thuật toán **FSRS** tích hợp sẵn; tiến độ tách khỏi bộ thẻ. | Chỉ mạnh flashcard đơn lẻ; không có giao diện học ngữ pháp bài bản, không có **Phòng thi thử JLPT** (timer từng phần, khóa tua nghe hiểu, tính điểm liệt). | Học theo cấu trúc đóng gói ZIP + SQLite/JSON và thuật toán **FSRS** của Anki, nhưng nâng cấp UX cho ngữ pháp & phòng thi JLPT. |
| **Yomitan / Yomichan** | Quản lý từ điển theo từng gói `.zip` độc lập (bật/tắt, ưu tiên thứ tự, cập nhật không ảnh hưởng app). | Chỉ là công cụ tra từ trên trình duyệt, không phải app học & luyện thi. | Áp dụng cơ chế **Pack Manager** cho phép bật/tắt từng gói từ điển/bài học linh hoạt. |
| **Migii JLPT** | Trải nghiệm phòng thi JLPT sát thực tế (Mondai, đếm ngược, cảnh báo điểm liệt). | Đóng kín dữ liệu trên server, phụ thuộc mạng, phải trả phí định kỳ, không cho tự nạp đề riêng. | Tái tạo đúng **Exam Engine chuẩn JLPT** nhưng chạy 100% offline trên gói đề bạn tự nạp. |
| **Obsidian** | Triết lý Local-First: dữ liệu thuộc về người dùng, đồng bộ tùy chọn qua thư mục (Google Drive/iCloud/Syncthing). | Không chuyên cho học ngoại ngữ có audio & thi trắc nghiệm. | Tách `user_progress.db` siêu nhẹ để backup/sync thủ công cực dễ khi đổi điện thoại. |

---

## 3. THIẾT KẾ CHUẨN GÓI NỘI DUNG RỜI (`.jpack` SPECIFICATION)

Đây là **trái tim của toàn bộ ứng dụng**. Một chuẩn gói tốt phải: **dễ tạo trên máy tính**, **nhẹ dung lượng**, và **cập nhật được mà không làm mất tiến độ học**.

### 3.1. Cấu trúc một file gói `.jpack` (bản chất là file `.zip`)

```text
jlpt_n4_core_v1.2.jpack  (file ZIP chuẩn)
├── manifest.json          # Thông tin gói (ID, tên, phiên bản, loại, cấp độ, tác giả)
├── data/
│   ├── lessons.json       # Danh sách bài học / chương mục (tùy chọn)
│   ├── vocab.json         # Danh sách từ vựng
│   ├── kanji.json         # Danh sách Kanji + bộ thủ + Hán Việt
│   ├── grammar.json       # Danh sách mẫu ngữ pháp + câu so sánh
│   ├── exams.json         # Cấu trúc đề thi chuẩn JLPT (thời gian, điểm liệt)
│   └── questions.json     # Ngân hàng câu hỏi (Quiz / Mini-test / Đề thi)
└── media/
    ├── audio/             # File âm thanh (.opus hoặc .mp3 bitrate 48kbps)
    │   ├── v_0001.opus
    │   └── exam_n4_01_mondai1.opus
    └── images/            # Hình ảnh minh họa đề nghe / đọc hiểu (.webp)
        └── q_listen_01.webp
```

### 3.2. Phân loại 5 loại gói hỗ trợ (Pack Types)
1. **`course_pack` (Gói giáo trình tổng hợp):** Chứa Từ vựng + Kanji + Ngữ pháp + Bài tập cuối bài theo chương (VD: *Minna no Nihongo I*, *Soumatome N3*).
2. **`vocab_kanji_pack` (Gói Từ vựng / Kanji rời):** VD: *1000 từ N5*, *Core 2k/6k*, *Kanji theo bộ thủ*.
3. **`grammar_pack` (Gói Ngữ pháp):** Chứa cấu trúc, sắc thái, bảng so sánh mẫu dễ nhầm và bài tập điền khuyết / dấu sao (`★`).
4. **`exam_pack` (Gói Đề thi thử chuẩn JLPT):** Chứa 1 hoặc nhiều đề thi đầy đủ (Từ vựng, Ngữ pháp, Đọc hiểu, Nghe hiểu + Audio + Hình ảnh + Đáp án giải thích).
5. **`dictionary_pack` (Gói Từ điển Offline):** Nạp 1 lần từ dữ liệu mở (JMdict / Nhật–Việt / KanjiVG nét viết) để tra từ tức thì mọi nơi trong app.

### 3.3. Quy tắc vàng để cập nhật gói KHÔNG MẤT tiến độ học
- Mọi đơn vị kiến thức (`vocab`, `kanji`, `grammar`, `question`) đều có một **ID bất biến (`uid`)**, ví dụ: `n4_vocab_taberu` hoặc UUID cố định.
- Bảng tiến độ cá nhân (`user_srs_cards`, `exam_attempts`) chỉ tham chiếu tới `uid`.
- Khi bạn sửa lỗi chính tả hoặc bổ sung ví dụ trong gói `v1.1` rồi nạp đè lên `v1.0`, app chỉ cập nhật nội dung hiển thị, **toàn bộ lịch ôn FSRS và lịch sử điểm thi vẫn giữ nguyên 100%**.

### 3.4. Kiến trúc đọc Folder & Nạp gói từ Google Drive (Cơ chế chính)

Lưu trữ gói trên **Google Drive cá nhân** giúp bạn chỉ cần upload file `.jpack` từ máy tính lên 1 thư mục duy nhất, mở app trên điện thoại là thấy ngay danh sách gói để tải về dùng offline.

#### Cấu trúc thư mục đề xuất trên Google Drive
```text
Google Drive / JP_Study_Packs/
├── catalog.json                # (Tùy chọn) Danh mục tóm tắt tên, mô tả, version, size để hiển thị nhanh
├── N5/
│   ├── n5_vocab_v1.0.jpack
│   ├── n5_grammar_v1.0.jpack
│   └── n5_exam_01_v1.0.jpack
├── N4/
│   └── ...
├── Dictionary/
│   ├── jmdict_vi_v1.0.jpack
│   └── kanjivg_strokes_v1.0.jpack
└── _Backups/                   # (Tùy chọn) Lưu tự động bản sao lưu progress.db của bạn
    └── progress_2026-11-26.jpbackup
```

#### So sánh 2 cách kết nối Google Drive cho App cá nhân

| Tiêu chí | Phương án A: Google Drive API v3 + OAuth 2.0 *(Khuyến nghị)* | Phương án B: Public Folder + API Key |
| :--- | :--- | :--- |
| **Quyền riêng tư** | **Riêng tư 100% (Private).** Chỉ tài khoản Google của bạn đọc được folder. | Phải bật chia sẻ *"Bất kỳ ai có đường liên kết đều xem được"*. |
| **Chi phí & Cài đặt** | **Miễn phí 100%.** Tạo Google Cloud Project, để chế độ *Testing* và thêm email cá nhân làm Test User (không cần Google duyệt app). | Miễn phí, không cần màn hình đăng nhập Google trong app. |
| **Phát hiện bản cập nhật** | Rất chuẩn nhờ metadata `md5Checksum`, `modifiedTime`, `size` từ API. | Tốt (đọc được metadata file qua API v3). |
| **Tải file lớn (100–500MB)** | Rất ổn định qua endpoint `files.get?alt=media` (hỗ trợ thanh `%` và tải tiếp khi rớt mạng). | Ổn định nếu tải qua API key `alt=media` (tránh link web drive dễ vướng cảnh báo virus). |
| **Backup ngược tiến độ** | **Hỗ trợ luôn** (nếu cấp quyền `drive` hoặc `drive.file`) để đồng bộ `progress.db`. | Không hỗ trợ ghi file lên Drive. |

#### Luồng hoạt động trong App (Drive Pack Store cá nhân)
1. **Kết nối 1 lần:** Đăng nhập Google (hoặc dán `Folder ID` của thư mục `JP_Study_Packs`).
2. **Quét thư mục (Refresh):** App gọi Drive API v3 quét toàn bộ file `*.jpack` (kể cả trong thư mục con `N5/`, `N4/`...) và so sánh `md5Checksum` / `version` với các gói đã cài trên máy.
3. **Hiển thị trực quan trạng thái từng gói:**
   - ☁️ **Chưa tải:** Hiện dung lượng file + nút *Tải về & Nạp*.
   - ✅ **Đã cài:** Đã sẵn sàng dùng offline.
   - 🔄 **Có bản mới:** Khi bạn vừa sửa và upload đè gói mới trên máy tính → bấm *Cập nhật* (giữ nguyên 100% tiến độ FSRS).
4. **Tải & Nạp tự động:** Tải file `.jpack` về thư mục tạm (có thanh tiến trình `%`) → Giải nén streaming ra đĩa → Upsert vào `content.db` → Tự xóa file `.jpack` tạm để không tốn gấp đôi bộ nhớ điện thoại.
5. **Dự phòng hoàn toàn Offline:** Vẫn giữ nút **Nạp từ bộ nhớ máy (File Picker)** trong trường hợp không có mạng.

### 3.5. Chiến lược nén dung lượng Audio & Hình ảnh
- **Audio:** Dùng định dạng **Opus (`.opus`) hoặc AAC (`.m4a`) ở 32–48 kbps Mono** (chất lượng giọng nói cực rõ nhưng nhẹ gấp 3–4 lần MP3 truyền thống):
  - 1.000 file phát âm từ vựng ngắn (~2 giây/từ) chỉ tốn **~8–12 MB**.
  - 1 đề nghe hiểu JLPT đầy đủ (40 phút) chỉ tốn **~10–14 MB**.
- **Hình ảnh:** Dùng định dạng **WebP**, mỗi đề thi có 20 hình minh họa chỉ tốn **< 2 MB**.

---

## 4. HỆ THỐNG TÍNH NĂNG ĐỀ XUẤT (TỐI ƯU CHO SỬ DỤNG CÁ NHÂN)

### 4.1. Các tính năng cốt lõi (Core Features)
1. **Quản lý Gói nội dung (Pack Manager):**
   - Xem danh sách gói đã cài, phân loại theo cấp độ (`N5`–`N1`) và loại gói.
   - Bật/tắt gói (ẩn khỏi hàng đợi học nhưng không xóa dữ liệu), xem dung lượng chiếm dụng, cập nhật phiên bản mới, xóa gói.
   - Kiểm tra tính toàn vẹn dữ liệu khi nạp (báo rõ dòng nào lỗi JSON hoặc thiếu file audio nếu bạn tự soạn gói).
2. **Học Từ vựng & Kanji:**
   - Học theo từng bài trong gói đã nạp: Chữ Hán + Furigana (bật/tắt), Âm Hán-Việt, Nghĩa tiếng Việt, Trọng âm (Pitch Accent), Audio, Câu ví dụ.
   - **Tập viết Kanji Offline:** Đọc dữ liệu SVG từ gói `KanjiVG` để xem thứ tự nét động và vẽ tay trực tiếp trên màn hình.
3. **Học Ngữ pháp:**
   - Hiển thị cấu trúc, cách chia thể, giải thích, lưu ý và **mục so sánh ngữ pháp dễ nhầm**.
   - Bài tập thực hành ngay sau mỗi mẫu: điền từ vào chỗ trống, **sắp xếp câu dấu sao (`★`)**, chọn câu đúng.
4. **Ôn tập thông minh (FSRS Engine):**
   - Cài đặt thuật toán **FSRS** chạy thuần trên thiết bị (tùy chỉnh tỷ lệ ghi nhớ mục tiêu, số thẻ mới/ngày, chế độ ôn cấp tốc Cram Mode).
   - **Ngân hàng lỗi sai (Mistake Bank):** Tự động lưu mọi câu làm sai từ Mini-test và Đề thi JLPT; chỉ cần 1 chạm để đưa từ vựng/ngữ pháp liên quan vào lịch ôn FSRS.
5. **Bài kiểm tra nhanh (Quizzes & Mondai Drills):**
   - Tự động sinh bài kiểm tra 5–10 phút từ bất kỳ gói nào đã nạp (hoặc trộn nhiều gói).
   - Luyện chuyên sâu từng dạng bài JLPT (chỉ luyện đọc Kanji, chỉ luyện dấu sao `★`, chỉ luyện nghe phản xạ nhanh).
6. **Phòng thi thử chuẩn JLPT (Offline Exam Simulator):**
   - Hỗ trợ đầy đủ cấu trúc thời gian & thang điểm 180 của **N5, N4, N3, N2, N1** (bao gồm **kiểm tra điểm liệt từng phần**: 38/120 & 19/60 cho N5–N4; 19/60 mỗi phần cho N3–N1).
   - **2 chế độ làm bài:**
     - *Thi thật (Strict Mode):* Đếm ngược từng phần, khóa tua phần Nghe hiểu (phát 1 lần duy nhất).
     - *Luyện tập (Practice Mode):* Cho phép tạm dừng, xem đáp án & giải thích ngay, tua lại audio + bật script song ngữ, chỉnh tốc độ `0.75x – 1.25x`.
   - Lưu lịch sử làm bài nhiều lần để so sánh sự tiến bộ trên cùng một đề hoặc giữa các đề.

### 4.2. Các tính năng cá nhân giá trị cao nên bổ sung thêm
- **Từ điển Offline chạm tra từ (Tap-to-Lookup):** Khi đang đọc đoạn văn Dokkai hoặc xem giải thích đề thi, chạm vào bất kỳ từ tiếng Nhật nào để tra nhanh nghĩa từ gói Từ điển Offline và lưu thành thẻ học riêng.
- **Sổ tay cá nhân (Quick Add):** Cho phép bạn tự gõ thêm 1 từ vựng hoặc mẫu ngữ pháp mới bắt gặp ngoài đời ngay trên điện thoại (lưu vào một gói mặc định tên `Personal Notes`) mà không cần mở máy tính.
- **Luyện Nghe & Shadowing:** Lặp đoạn A–B trên file audio của gói bài học/đề thi, ẩn/hiện script Furigana để luyện nghe chép chính tả hoặc nhại lại giọng đọc.
- **Thống kê học tập cá nhân:** Lịch Heatmap (kiểu Anki/GitHub), biểu đồ tỷ lệ nhớ FSRS, biểu đồ điểm thi thử JLPT qua các lần thi.
- **Sao lưu & Khôi phục 1 chạm (Backup & Restore):** Xuất toàn bộ `user_progress.db` + `Personal Notes` ra 1 file `.jpbackup` để lưu sang máy tính hoặc Google Drive/iCloud phòng trường hợp mất/đổi điện thoại.

### 4.3. Những thứ CẮT BỎ hoàn toàn để tiết kiệm thời gian
- ❌ Không làm Backend Server, API đồng bộ phức tạp.
- ❌ Không làm Đăng nhập / Đăng ký / Quên mật khẩu.
- ❌ Không làm Thanh toán (In-App Purchase), Paywall, Quảng cáo.
- ❌ Không làm Mạng xã hội, Bảng xếp hạng, Bạn bè.
- ❌ Không làm Web Admin CMS nặng nề (thay bằng công cụ CLI đơn giản trên PC).

---

## 5. KIẾN TRÚC KỸ THUẬT & CÔNG CỤ TẠO GÓI (PACK BUILDER)

### 5.1. Đề xuất Tech Stack tinh gọn (Tối ưu cho 1 người phát triển)

| Thành phần | Công nghệ đề xuất | Lý do phù hợp nhất cho App cá nhân Offline |
| :--- | :--- | :--- |
| **Mobile Framework** | **Flutter (Dart)** | 1 codebase cho cả Android & iOS; hiệu năng vẽ Canvas (tập viết Kanji) rất mượt; thư viện giải nén ZIP, phát Audio Offline và SQLite cực kỳ ổn định. |
| **Database Cục bộ** | **SQLite (Drift)** | Tách thành **2 file DB riêng biệt**: `content.db` (dữ liệu từ các gói) và `progress.db` (tiến độ FSRS & lịch sử thi). Truy vấn siêu nhanh, backup cực gọn. |
| **Audio Engine** | `just_audio` (Flutter) | Hỗ trợ phát file cục bộ `.opus`/`.mp3`, chỉnh tốc độ đọc, lặp đoạn A–B, và khóa tua khi ở chế độ Thi thật. |
| **Kết nối Google Drive** | `google_sign_in` + `googleapis` (`drive/v3`) + `dio` | Đọc cấu trúc folder trên Google Drive, kiểm tra `md5Checksum` cập nhật gói, tải file `.jpack` lớn theo kiểu streaming (có thanh `%`, hỗ trợ hủy/tải tiếp) và backup `progress.db`. |
| **Giải nén & File** | `archive` + `file_picker` | Giải nén streaming `.jpack` (ZIP) trực tiếp ra đĩa không tràn RAM; hỗ trợ chọn file cục bộ dự phòng khi không có mạng. |
| **Thuật toán SRS** | **FSRS** (Dart package `fsrs`) | Thuật toán lặp lại ngắt quãng hiện đại nhất, chạy hoàn toàn offline không cần internet. |
| **Công cụ tạo gói (PC)** | **Python CLI (`jpack-builder`)** | Chạy trên máy tính để chuyển đổi file Excel/CSV/Markdown hoặc bộ thẻ Anki `.apkg` thành `.jpack`; tự động sinh audio tiếng Nhật miễn phí. |

### 5.2. Thiết kế Database tách đôi (Dual-SQLite Architecture)

```mermaid
erDiagram
    %% === FILE 1: content.db (Nạp từ các gói .jpack) ===
    PACKS ||--o{ VOCABS : contains
    PACKS ||--o{ GRAMMARS : contains
    PACKS ||--o{ KANJIS : contains
    PACKS ||--o{ EXAMS : contains
    EXAMS ||--o{ QUESTIONS : has

    PACKS {
        string pack_id PK
        string name
        string version
        string pack_type
        string jlpt_level
        boolean is_enabled
        int size_bytes
    }
    VOCABS {
        string uid PK
        string pack_id FK
        string word
        string reading
        string han_viet
        string meaning_vi
        string audio_path
    }
    GRAMMARS {
        string uid PK
        string pack_id FK
        string pattern
        string structure
        string meaning_vi
        string compare_notes
    }
    EXAMS {
        string uid PK
        string pack_id FK
        string title
        string jlpt_level
        string sections_json
    }

    %% === FILE 2: progress.db (Sao lưu & giữ nguyên khi cập nhật gói) ===
    USER_SRS_CARDS {
        string item_uid PK
        string item_type
        float stability
        float difficulty
        datetime due_at
        int state
        int lapses
    }
    EXAM_ATTEMPTS {
        int id PK
        string exam_uid
        string answers_json
        string section_scores_json
        int total_score
        boolean is_passed
        datetime taken_at
    }
    MISTAKE_BANK {
        string question_uid PK
        int wrong_count
        boolean is_resolved
        datetime last_wrong_at
    }
```

### 5.3. Quy trình tạo gói nội dung dễ dàng trên máy tính (Personal Authoring Workflow)
Vì bạn tự làm để dùng cá nhân, việc tạo gói nội dung phải **cực nhanh và ít tốn công nhập tay**:
1. **Dùng Excel / CSV / JSON làm file nguồn:** Soạn bảng từ vựng, ngữ pháp, câu hỏi thi ngay trên Excel hoặc Google Sheets rồi xuất CSV.
2. **Tận dụng công cụ chuyển đổi từ dữ liệu sẵn có:**
   - Viết script chuyển đổi bộ thẻ **Anki (`.apkg`)** có sẵn ngoài cộng đồng sang `.jpack` (tự tách audio & nghĩa).
   - Dùng dữ liệu mở **JMdict + KANJIDIC2 + KanjiVG** để tạo sẵn 1 gói Từ điển & Kanji nền tảng.
3. **Tự động tạo Audio tiếng Nhật miễn phí chất lượng cao trên PC:**
   - Dùng **VOICEVOX** (mã nguồn mở, chạy local miễn phí, giọng Nhật cực tự nhiên) hoặc **Edge TTS** để script tự động đọc toàn bộ cột từ vựng/câu ví dụ và nén thẳng thành `.opus` nhét vào gói `.jpack`.
4. **Đóng gói 1 lệnh:** Chạy `python build_pack.py ./source_n5 --out n5_vocab_v1.jpack` → Script tự kiểm tra lỗi thiếu audio/sai định dạng → xuất ra file `.jpack` sẵn sàng nạp vào điện thoại.

---

## 6. KẾ HOẠCH PHÁT TRIỂN CHI TIẾT (LỘ TRÌNH 10 – 12 TUẦN CHO 1 NGƯỜI)

Nhờ loại bỏ toàn bộ tầng Backend, Auth và thanh toán, một cá nhân có thể hoàn thiện ứng dụng đầy đủ tính năng trong **~3 tháng**:

```mermaid
flowchart LR
    G1["Giai đoạn 1<br/>Chuẩn gói .jpack &<br/>PC Pack Builder<br/>(Tuần 1–2)"] --> G2["Giai đoạn 2<br/>App Core &<br/>Pack Manager<br/>(Tuần 3–4)"]
    G2 --> G3["Giai đoạn 3<br/>Học + Ôn FSRS +<br/>Mini-test<br/>(Tuần 5–7)"]
    G3 --> G4["Giai đoạn 4<br/>Phòng thi chuẩn<br/>JLPT Offline<br/>(Tuần 8–10)"]
    G4 --> G5["Giai đoạn 5<br/>Tiện ích mở rộng &<br/>Backup<br/>(Tuần 11–12)"]
```

### Giai đoạn 1: Thiết kế chuẩn `.jpack`, Database & Công cụ tạo gói PC (Tuần 1 – 2)
- **Công việc:**
  - Chốt JSON Schema chính thức cho `manifest.json`, `vocab`, `kanji`, `grammar`, `exams`, `questions`.
  - Viết script Python **`jpack-builder`** trên PC: đọc CSV/JSON → tự sinh audio mẫu (VOICEVOX/Edge TTS) → validate dữ liệu → nén thành file `.jpack`.
  - Tạo sẵn **1 bộ gói mẫu N5** (50 từ vựng, 20 Kanji, 10 mẫu ngữ pháp, 1 đề thi thử N5 thu gọn có audio) để dùng test xuyên suốt quá trình code app.
- **Đầu ra:** Tài liệu `.jpack` Spec v1.0, tool `jpack-builder`, 1 file `sample_n5.jpack` chạy chuẩn.

### Giai đoạn 2: Khởi tạo Flutter App, Kết nối Google Drive & Hệ thống nạp gói (Tuần 3 – 4)
- **Công việc:**
  - Khởi tạo dự án Flutter, thiết kế 2 file SQLite (`content.db`, `progress.db`) với Drift.
  - Cấu hình Google Cloud OAuth (chế độ Testing cho tài khoản cá nhân) và xây dựng **Google Drive Folder Reader**: chọn/nhập thư mục `JP_Study_Packs`, liệt kê cây thư mục & các file `.jpack`, so sánh `md5Checksum` để nhận biết trạng thái *Chưa tải / Đã cài / Có bản mới*.
  - Xây dựng **Pack Downloader & Importer**: tải streaming có thanh `%` → giải nén streaming → kiểm tra schema → ghi dữ liệu vào `content.db` theo transaction (cập nhật đè không mất `progress.db`) → xóa file tạm. Kèm nút nạp từ File Picker cục bộ dự phòng.
- **Đầu ra:** App cài được trên điện thoại, đọc trực tiếp thư mục Google Drive của bạn, tải và nạp gói `sample_n5.jpack` rồi tắt mạng dùng hoàn toàn offline.

### Giai đoạn 3: Module Học Từ vựng, Ngữ pháp, Ôn tập FSRS & Quiz (Tuần 5 – 7)
- **Công việc:**
  - Màn hình **Học Từ vựng** (Flashcard, phát audio cục bộ, bật/tắt Furigana, hiển thị ví dụ).
  - Màn hình **Học Ngữ pháp** (Cấu trúc, so sánh mẫu dễ nhầm, bài tập điền khuyết & **sắp xếp câu dấu sao `★`**).
  - Tích hợp **FSRS Engine**: hàng đợi ôn tập hằng ngày (4 nút *Quên / Khó / Tốt / Dễ*), cài đặt giới hạn thẻ mới/ngày, chế độ Cram Mode.
  - Xây dựng **Quick Quiz & Ngân hàng lỗi sai (Mistake Bank)**.
- **Đầu ra:** Dùng app học từ vựng, ngữ pháp và ôn tập FSRS hằng ngày thực tế được ngay từ tuần thứ 7.

### Giai đoạn 4: Phòng thi thử chuẩn JLPT Offline (Tuần 8 – 10)
- **Công việc:**
  - Xây dựng **JLPT Exam Engine**:
    - Đếm ngược thời gian từng phần theo đúng chuẩn N5–N1.
    - Hỗ trợ đầy đủ giao diện các dạng bài (Mondai): Đọc/Viết Kanji, Dấu sao `★`, Đọc hiểu chia đôi màn hình (đoạn văn bên trên/trái, câu hỏi bên dưới/phải), Nghe hiểu có ảnh minh họa.
    - Chế độ **Thi thật** (khóa tua audio, phát 1 lần) và chế độ **Luyện tập** (tua, đổi tốc độ, xem script).
  - Màn hình **Chấm điểm & Phân tích**: tính điểm thang 180, cảnh báo điểm liệt từng phần, lọc câu sai, nút **đẩy kiến thức sai vào FSRS**.
- **Đầu ra:** Hoàn thiện hoàn chỉnh luồng luyện thi thử JLPT offline với các gói đề rời.

### Giai đoạn 5: Tiện ích cá nhân nâng cao & Hoàn thiện (Tuần 11 – 12)
- **Công việc:**
  - Tích hợp **Từ điển Offline** (nạp từ gói JMdict/Việt-Nhật) + chạm tra từ trực tiếp trong bài đọc/đề thi.
  - Tích hợp **Tập viết Kanji** (SVG từ gói KanjiVG).
  - Tính năng **Sổ tay cá nhân (Quick Add)** tự thêm từ/ngữ pháp ngay trên app.
  - Màn hình **Thống kê (Heatmap + Biểu đồ điểm JLPT)** và tính năng **Backup/Restore** file `progress.db`.
  - Kiểm thử độ ổn định khi nạp gói dung lượng lớn (5.000+ từ vựng, 10+ đề thi, 500MB audio).
- **Đầu ra:** Phiên bản V1.0 hoàn chỉnh để bạn sử dụng lâu dài và liên tục nạp thêm gói N5 → N1.

---

## 7. CÁC RỦI RO KỸ THUẬT CẦN LƯU Ý & CÁCH PHÒNG TRÁNH

| Rủi ro | Nguyên nhân | Cách xử lý ngay từ đầu |
| :--- | :--- | :--- |
| **Gói nặng gây tràn RAM khi giải nén** | File `.jpack` có nhiều audio (100–300MB) nếu đọc toàn bộ vào RAM để unzip sẽ văng app. | Dùng **streaming unzip** (giải nén từng file trực tiếp ra đĩa), hiển thị thanh tiến trình `%`. |
| **Cập nhật gói làm mất tiến độ FSRS** | Gán tiến độ theo `auto_increment id` của SQLite thay vì ID cố định. | Bắt buộc dùng **`uid` bất biến** (do Pack Builder sinh cố định) làm khóa liên kết giữa `content.db` và `progress.db`. |
| **Lỗi cú pháp khi tự tạo gói nội dung** | Tự soạn CSV/JSON dễ bị sai dấu phẩy, thiếu đường dẫn file audio hoặc sai đáp án. | Tích hợp bước **Strict Validator** ngay trong tool `jpack-builder` trên PC để bắt mọi lỗi trước khi xuất file `.jpack`. |
| **Mất dữ liệu khi đổi điện thoại / xóa app** | App 100% offline nên xóa app sẽ mất luôn tiến độ nếu quên sao lưu. | Thêm nhắc nhở định kỳ (VD: mỗi Chủ nhật) bấm **1 nút Backup** lưu file `.jpbackup` ra thư mục Downloads hoặc Google Drive/iCloud. |

---

## 8. BƯỚC TIẾP THEO ĐỂ TRIỂN KHAI NGAY

Với định hướng **Cá nhân + Offline + Gói nội dung rời**, bạn có thể bắt đầu triển khai rất nhanh mà không vướng thủ tục phức tạp. Để đi tiếp ngay, bạn chỉ cần xác nhận 3 điểm ngắn gọn:

1. **Thiết bị sử dụng chính:** Bạn dùng **Android**, **iOS**, hay cả hai? *(Lưu ý: Cài app cá nhân lên Android bằng file `.apk` rất dễ và miễn phí mãi mãi; còn iOS không có tài khoản Apple Developer 99$/năm thì cần gia hạn lại mỗi 7 ngày qua AltStore/SideStore).*
2. **Công nghệ bạn muốn dùng để code:** **Flutter** (khuyến nghị) hay **React Native**?
3. **Bước làm đầu tiên bạn muốn tôi hỗ trợ ngay:**
   - **Lựa chọn A:** Thiết kế chi tiết chuẩn **`manifest.json` + JSON Schema + SQLite Schema** cho định dạng `.jpack`.
   - **Lựa chọn B:** Khởi tạo luôn bộ khung **PC Pack Builder (Python)** + **Flutter App Skeleton** trong thư mục `d:\ai_workspace\JP_study`.
