# KHẢO SÁT & ĐỀ XUẤT CẢI THIỆN CHỨC NĂNG HỌC TẬP ĐỂ TĂNG HỨNG THÚ (ANDROID OFFLINE)

**Ngày lập:** 27/11/2026  
**Căn cứ:** [KE_HOACH_TRIEN_KHAI_CHI_TIET.md](file:///d:/ai_workspace/JP_study/KE_HOACH_TRIEN_KHAI_CHI_TIET.md) & Hệ thống gói `.jpack` N5–N4 hiện có.  
**Nguyên tắc thiết kế:**
1. **100% Offline** (không dùng bảng xếp hạng ảo hay mạng xã hội phụ thuộc server).
2. **Tận dụng tối đa dữ liệu `.jpack` đã đóng gói** (`vocab`, `kanji`, `grammar`, `examples`, `audio`, `questions`) — **KHÔNG phải sửa lại cấu trúc gói `.jpack`**.
3. **Cân bằng giữa Hứng thú (Gamification) và Ghi nhớ sâu (Active Recall + FSRS)** — học theo kiểu Duolingo về thói quen, nhưng giữ chiều sâu của WaniKani & Renshuu.

---

## 1. CHẨN ĐOÁN 5 "ĐIỂM GÂY CHÁN" CỦA NGƯỜI TỰ HỌC OFFLINE

Trong kế hoạch hiện tại (`KE_HOACH_TRIEN_KHAI_CHI_TIET.md`), phần lõi học tập đã rất đầy đủ về mặt kiến thức, nhưng người tự học một mình thường bỏ cuộc sau 2–3 tuần vì 5 nguyên nhân tâm lý sau:

| # | Nỗi đau khi tự học một mình | Hệ quả | Hướng giải quyết trong App |
| :-: | :--- | :--- | :--- |
| **1** | **Lật thẻ lặp đi lặp lại quá đơn điệu** | Não chuyển sang chế độ "bấm máy móc", buồn ngủ sau 15 thẻ. | Luân phiên **4 kiểu tương tác** (Nghe đoán nghĩa, Điền khuyết câu ví dụ, Gõ Kana, Lật thẻ) ngay trong cùng 1 phiên FSRS. |
| **2** | **Hội chứng "Núi thẻ ôn tập" (Review Avalanche)** | Bận 3–4 ngày quay lại thấy 250 thẻ đến hạn → hoảng, đóng app luôn. | Thêm nút **"Gỡ dần nhẹ nhàng"** (chỉ hiện 20 thẻ ưu tiên nhất mỗi lượt) & chế độ **Học nhanh 3 phút**. |
| **3** | **Không thấy mình đang tiến bộ rõ ràng** | Học 200 từ nhưng vẫn cảm giác mông lung, chưa biết mình mạnh/yếu chỗ nào. | **Bức tường Kanji đổi màu**, **Thanh tiến độ N5/N4 trực quan**, và so sánh **Personal Best** khi làm lại đề. |
| **4** | **Trả lời đúng/sai quá khô khan** | Thiếu dopamine tích cực sau mỗi nỗ lực nhỏ. | Thêm **Combo chuỗi đúng**, **âm thanh phản hồi dịu + rung Haptic**, huy hiệu mở khóa tự động. |
| **5** | **Khó học lúc di chuyển / mệt mắt** | Cuối ngày mỏi mắt không muốn nhìn màn hình đọc chữ. | Thêm chế độ **Nghe rảnh tay (Audio Commute Mode)** tận dụng toàn bộ file MP3 có sẵn trong `.jpack`. |

---

## 2. ĐỀ XUẤT CẢI THIỆN CỤ THỂ CHO TỪNG MODULE HỌC TẬP

### 2.1. Module Từ vựng & Ôn tập FSRS (Nâng cấp trải nghiệm quan trọng nhất)

#### A. Đa dạng hóa 4 chế độ hỏi tự động trong phiên FSRS (Active Recall)
Thay vì 100% thẻ đều hiện *Mặt trước (Chữ) → Lật (Nghĩa)*, app tự động xoay vòng theo độ thành thạo (`reps` / `stability`) của thẻ:
1. **Thẻ mới (`reps = 0–1`):** Flashcard lật mặt + tự phát audio + hiện câu chuyện Hán-Việt.
2. **Đang ghi nhớ (`reps = 2–3`):** **Điền khuyết ngữ cảnh (Cloze Context)** — App tự lấy `examples[0].jp` có sẵn, tự động che đi từ mục tiêu thành `[ _____ ]` và phát audio câu ví dụ để bạn đoán từ trong ngữ cảnh thật! *(Không cần thêm bất kỳ dữ liệu nào trong `.jpack`!)*
3. **Luyện tai (`reps = 4+`):** **Thẻ Nghe thuần túy (Audio-First Card)** — Ẩn hoàn toàn chữ Kanji/Kana, chỉ phát `audio_ref`; bạn phải tự nhớ ra từ và nghĩa rồi mới lật kiểm tra.
4. **Chế độ Gõ phản xạ (Typing Mode – tùy chọn bật):** Nhập cách đọc Hiragana hoặc Romaji (tự chuyển sang Hiragana ngay trên bàn phím) giống WaniKani để ép não **chủ động tái tạo** thay vì chỉ nhận diện thụ động.

#### B. Chế độ "Nghe rảnh tay" (Audio Commute / Podcast Mode)
- Tận dụng kho hơn **1.400 file MP3** đã đóng gói trong bộ N5–N4.
- Khi đi xe, rửa bát hoặc trước khi ngủ, bấm 1 nút **"Nghe ôn bài"** (chọn Bài học hoặc Danh sách từ hay quên):
  - App chạy nền (tắt màn hình vẫn nghe được) theo vòng lặp: **Phát MP3 từ tiếng Nhật → Nghỉ 1.5 giây để tự nhẩm nghĩa → Đọc nghĩa tiếng Việt (dùng Android TTS có sẵn) → Phát MP3 câu ví dụ**.
- Giúp bạn "nhúng" thêm 20–30 phút tiếng Nhật mỗi ngày mà không hề thấy áp lực phải ngồi vào bàn học.

---

### 2.2. Module Kanji (Biến nỗi sợ Kanji thành trò chơi chinh phục)

1. **Bức tường Kanji đổi màu (Kanji Mastery Wall):**
   - Hiển thị toàn bộ Kanji của gói (VD: 157 chữ N5, 150 chữ N4) dưới dạng lưới ô vuông gọn đẹp.
   - Mỗi chữ tự đổi màu theo trạng thái FSRS trong `progress.db`:
     - ⬜ **Xám:** Chưa học
     - 🟨 **Vàng nhạt:** Đang học (Learning)
     - 🟦 **Xanh dương:** Đã nhớ ổn (Review, stability > 7 ngày)
     - 🟩 **Xanh ngọc / Vàng kim:** Thành thạo (Mastered, stability > 30 ngày)
   - *Hiệu ứng tâm lý:* Nhìn bức tường Kanji mỗi ngày phủ thêm vài ô xanh mang lại cảm giác thành tựu cực lớn cho người tự học!
2. **Mini-game "Ghép cặp tốc độ 60 giây" (Kanji Speed Match):**
   - Hiện bảng 4×3 gồm 6 thẻ Kanji và 6 thẻ Nghĩa/Âm Hán-Việt (trộn ngẫu nhiên từ các bài đã học).
   - Chạm nhanh ghép từng cặp đúng để phá kỷ lục thời gian của chính mình. Cực kỳ hợp để xả stress hoặc ôn nhanh trong 1 phút.
3. **Gợi ý 2 lớp bằng Bộ thủ & Mnemonics:**
   - Khi quên 1 chữ Kanji lúc ôn FSRS, thay vì bấm "Quên" ngay, có nút **"Gợi ý"** nhỏ: chạm lần 1 hiện **Bộ thủ (`radicals`) + Âm Hán-Việt**, chạm lần 2 hiện **Câu chuyện gợi nhớ (`mnemonic_vi`)**.

---

### 2.3. Module Ngữ pháp (Tương tác chủ động & Phản xạ nhanh)

1. **Đấu trường Chia thể Động từ / Tính từ (Conjugation Blitz 60s):**
   - Điểm khó nhất của N5–N4 là chia thể (`ます ↔ て / ない / từ điển / た / khả năng / ý chí / điều kiện ば / bị động / sai khiến`).
   - Chỉ cần viết 1 hàm chia thể chuẩn tiếng Nhật trong Dart (~150 dòng code), app có thể tự sinh **hàng nghìn câu hỏi phản xạ chia thể** từ chính danh sách động từ & tính từ trong `vocab.json` (dựa vào trường `pos`: *Động từ nhóm I / II / III, Tính từ い / な*)!
   - Giao diện kiểu thử thách 60 giây: Hiện `書きます → Thể て ?` → Gõ hoặc chọn nhanh trong 4 đáp án nhiễu thông minh (`書いて / 書って / 書んで / 書いて`).
2. **Nâng cấp bài tập Dấu sao `★` (Interactive Tile Builder):**
   - Chạm/kéo 4 mảnh ghép bay mượt vào 4 ô trống, có rung nhẹ (Haptic) khi khớp.
   - Khi xếp đúng, tự động hiện câu hoàn chỉnh có Furigana + dịch nghĩa tiếng Việt ngay bên dưới.

---

### 2.4. Module Kiểm tra & Phòng thi thử JLPT

1. **Thử thách "Đấu Boss cuối Phần" (Section Boss Quiz):**
   - Khi học xong 1 cụm bài (VD: Bài 1–8 của `n5_part1`), mở khóa bài kiểm tra tổng hợp 15 câu (trộn Từ vựng + Kanji + Ngữ pháp + Dấu sao).
   - Đạt $\ge$ 80% → Đánh dấu **Đã chinh phục Phần 1** kèm hiệu ứng pháo giấy nhẹ (Confetti).
2. **So sánh với "Bóng ma" bản thân (Personal Best Comparison):**
   - Vì học một mình không có bạn đua điểm, đối thủ tốt nhất chính là **bản thân mình ở lần thi trước**.
   - Khi làm lại một đề thi thử JLPT lần 2/3, màn hình kết quả hiển thị mũi tên so sánh trực tiếp:
     - Tổng điểm: `82 → 108 (+26 điểm)`
     - Đọc hiểu: `45% → 75%`
     - Thời gian làm bài: `Nhanh hơn 6 phút`

---

## 3. HỆ THỐNG TẠO THÓI QUEN & GAMIFICATION TINH GỌN (100% OFFLINE)

### 3.1. Chống nản & Giảm ma sát khi mở app
- **Mục tiêu hằng ngày linh hoạt (Daily Goal Ring):** Chọn mức nhẹ (*10 phút / 15 thẻ*), vừa (*20 phút / 30 thẻ*), hoặc cày thi (*40 phút / 60 thẻ*). Hoàn thành vòng tròn mục tiêu ngày là giữ được **Streak**.
- **Streak Freeze (Băng bảo vệ chuỗi):** Tự động tặng 1 "Băng bảo vệ" mỗi khi đạt chuỗi 7 ngày liên tiếp (tối đa tích trữ 3 băng). Lỡ 1 ngày quá bận không kịp học cũng không bị mất chuỗi 30 ngày gây tụt hứng.
- **Nút "Gỡ thẻ quá tải" (Overload Rescue):** Khi số thẻ FSRS đến hạn > 60 thẻ, thay vì hiện con số đáng sợ `240 thẻ đến hạn`, app tách thành các gói nhỏ: **"Phiên 1/12 (20 thẻ ưu tiên)"** để bạn thấy nhẹ nhàng và bắt tay vào làm ngay.

### 3.2. Micro-Feedback (Cảm giác "đã tay" khi học)
- **Combo Counter:** Trả lời đúng liên tiếp 5, 10, 15 câu sẽ hiện badge lửa `🔥 x10 Combo` nhỏ ở góc trên.
- **Âm thanh & Rung Haptic tinh tế:** Tiếng "ting" nhẹ khi đúng, tiếng "bụp" trầm khi sai, tiếng "fanfare" ngắn khi xong phiên ôn (có nút bật/tắt trong Settings để dùng nơi công cộng).
- **Hệ thống Cấp bậc & Huy hiệu cá nhân (Solo Achievements):**
  - Tự tính 100% từ `progress.db` (`review_logs`, `srs_cards`, `exam_attempts`):
    - 🥉 *Khởi đầu vững chắc:* Hoàn thành chuỗi 7 ngày liên tiếp.
    - 🧠 *Trí nhớ thép:* Có 100 thẻ đạt độ bền FSRS > 30 ngày.
    - ⚔️ *Chinh phục Kanji N5:* Phủ xanh 100% Bức tường Kanji N5.
    - 🎯 *Không điểm liệt:* Đỗ 1 đề thi thử JLPT ở chế độ Thi thật.
    - 🎧 *Đôi tai nhạy bén:* Đạt $\ge$ 80% phần Nghe hiểu trong 1 đề thi thử.

### 3.3. Android Home Screen Widget (Lợi thế riêng của Android)
- Tạo 1 **Widget nhỏ 4×2** đặt ngay màn hình chính điện thoại Android:
  - Hiển thị **1 từ vựng ngẫu nhiên trong danh sách bạn hay quên** (Kanji + Furigana + Nghĩa) + nút phát loa nhỏ.
  - Hiển thị chuỗi **Streak 🔥** và số thẻ đến hạn hôm nay.
  - Bấm vào Widget mở thẳng màn hình **Học nhanh 3 phút** — tăng tần suất mở app tự nhiên mà không cần thông báo làm phiền!

---

## 4. CẢI THIỆN BỐ CỤC MÀN HÌNH HOME ("MỞ APP LÀ HỌC TRONG 1 CHẠM")

```text
┌─────────────────────────────────────────────┐
│  Chào buổi sáng!          🔥 12 ngày  ❄️ x2 │
│  [Vòng tròn mục tiêu hôm nay: 18 / 30 thẻ]  │
├─────────────────────────────────────────────┤
│  ▶ TIẾP TỤC PHIÊN ÔN FSRS (12 thẻ còn lại)  │  <-- 1 nút CTA chính nổi bật nhất
│     ⏱️ Ước tính ~3 phút                     │
├─────────────────────────────────────────────┤
│  Tiện ích học nhanh (Chơi & Đổi gió):       │
│  [🎧 Nghe rảnh tay]  [⚡ Chia thể 60s]       │
│  [🧩 Ghép Kanji 60s] [🔧 Sửa 8 lỗi sai]     │
├─────────────────────────────────────────────┤
│  Tiến độ lộ trình hiện tại (N5 / N4):       │
│  • N5 Phần 1: ████████░░ 82%   [Học tiếp]   │
│  • Bức tường Kanji N5: 94/157 chữ đã nhớ    │
└─────────────────────────────────────────────┘
```

---

## 5. LỘ TRÌNH ƯU TIÊN TRIỂN KHAI (IMPACT vs. EFFORT)

Tất cả các cải tiến trên đều **KHÔNG cần sửa bất kỳ file `.jpack` nào**, chỉ bổ sung nhẹ vào UI Flutter và thêm 2 bảng nhỏ (`user_stats`, `achievements`) trong `progress.db`:

| Ưu tiên | Tính năng cải tiến | Độ khó (Effort) | Mức tăng hứng thú (Impact) | Dữ liệu `.jpack` tận dụng |
| :---: | :--- | :---: | :---: | :--- |
| **P0** *(Làm ngay)* | **Combo Counter + Âm thanh + Rung Haptic + Màn hình chúc mừng cuối phiên** | Rất thấp (1–2 ngày) | ⭐⭐⭐⭐⭐ | Không cần thêm |
| **P0** *(Làm ngay)* | **Chia nhỏ phiên ôn FSRS (20 thẻ/lượt) + Nút Học nhanh 3 phút + Streak Freeze** | Thấp (2 ngày) | ⭐⭐⭐⭐⭐ | `srs_cards`, `review_logs` |
| **P0** *(Làm ngay)* | **4 chế độ hỏi xoay vòng trong FSRS** (Lật thẻ + Cloze ví dụ + Nghe ẩn chữ + Gõ Kana) | Trung bình (3–4 ngày) | ⭐⭐⭐⭐⭐ | `vocab.json` (`examples`, `audio_ref`) |
| **P1** *(Tuần kế)* | **Bức tường Kanji đổi màu (Kanji Wall)** + **Mini-game Ghép cặp 60s** | Thấp (2–3 ngày) | ⭐⭐⭐⭐⭐ | `kanji.json` + `srs_cards` |
| **P1** *(Tuần kế)* | **Đấu trường Chia thể Động từ 60s (Conjugation Blitz)** | Trung bình (3 ngày) | ⭐⭐⭐⭐ | `vocab.json` (lọc theo `pos`) |
| **P1** *(Tuần kế)* | **Chế độ Nghe rảnh tay (Audio Commute Mode)** chạy nền | Trung bình (3 ngày) | ⭐⭐⭐⭐ | `media/audio/*.mp3` + Android TTS |
| **P2** *(Mở rộng)* | **Android Home Screen Widget** (`home_widget` package) + **Huy hiệu & Personal Best** | Trung bình (3–4 ngày) | ⭐⭐⭐⭐ | `progress.db` + `exam_attempts` |

---

## 6. THAY ĐỔI TỐI THIỂU TRONG `progress.db` (DRIFT)

Chỉ cần thêm 2 bảng siêu nhẹ (không ảnh hưởng dữ liệu cũ):
1. `daily_progress`: `date (PK)`, `cards_reviewed`, `minutes_studied`, `xp_earned`, `goal_met (bool)`.
2. `achievements`: `achievement_id (PK)`, `unlocked_at`, `progress_value`.
*(Cùng 2 khóa mới trong `app_settings`: `streak_freezes_count`, `daily_card_goal`.)*
