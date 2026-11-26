# BÁO CÁO KHẢO SÁT & KẾ HOẠCH PHÁT TRIỂN ỨNG DỤNG HỌC TIẾNG NHẬT CHUẨN JLPT

**Ngày lập báo cáo:** 26/11/2026  
**Phạm vi:** Khảo sát thị trường, phân tích chuẩn JLPT, đề xuất hệ thống tính năng, kiến trúc kỹ thuật và lộ trình phát triển chi tiết (MVP → Scale).

---

## 1. TỔNG QUAN DỰ ÁN & TẦM NHÌN SẢN PHẨM

### 1.1. Bối cảnh & Bài toán cần giải quyết
Thị trường học tiếng Nhật (đặc biệt tại Việt Nam và Đông Nam Á) có nhu cầu rất lớn từ sinh viên, kỹ sư CNTT, thực tập sinh và người đi làm muốn đạt chứng chỉ **JLPT (N5 – N1)**. Tuy nhiên, thực tế hiện nay người học thường bị phân mảnh công cụ:
- Phải dùng **Mazii** để tra từ điển.
- Phải dùng **Anki / WaniKani** để ôn từ vựng và Kanji bằng lặp lại ngắt quãng (SRS).
- Phải dùng **Bunpro / Sách giấy** để học ngữ pháp.
- Phải dùng **Migii** để luyện đề thi thử JLPT.

**Tầm nhìn sản phẩm:** Xây dựng một ứng dụng di động học tiếng Nhật **tất cả trong một (All-in-One)** theo chu trình học tập khép kín:

```mermaid
flowchart LR
    A["1. Đánh giá đầu vào<br/>& Lộ trình cá nhân"] --> B["2. Học kiến thức mới<br/>(Từ vựng, Kanji, Ngữ pháp)"]
    B --> C["3. Ôn tập thông minh<br/>(FSRS & Ngân hàng lỗi sai)"]
    C --> D["4. Luyện kỹ năng<br/>(Nghe, Đọc, Mini-test)"]
    D --> E["5. Thi thử chuẩn JLPT<br/>(Phân tích điểm yếu)"]
    E -->|Tự động đưa điểm yếu về ôn tập| C
```

### 1.2. Chân dung người dùng mục tiêu (Target Personas)
1. **Người mới bắt đầu (Zero → N5/N4):** Cần lộ trình rõ ràng từ bảng chữ cái Hiragana/Katakana, giao diện thân thiện, bài học ngắn 10–15 phút/ngày, có yếu tố trò chơi (gamification) để không bỏ cuộc.
2. **Người ôn thi JLPT mục tiêu (N4 → N1):** Đang chuẩn bị cho kỳ thi tháng 7 hoặc tháng 12; cần hệ thống ôn tập năng suất cao (SRS), luyện dạng bài sát đề thật (Mondai), quản lý thời gian và tránh điểm liệt.
3. **Người đi làm / Thực tập sinh bận rộn:** Học tranh thủ trên xe buýt/tàu điện; cần chế độ **Offline**, ôn tập nhanh 5 phút, luyện nghe thụ động và giao tiếp thực tế.

---

## 2. KHẢO SÁT THỊ TRƯỜNG & PHÂN TÍCH ĐỐI THỦ

### 2.1. So sánh các ứng dụng tiêu biểu (Việt Nam & Quốc tế)

| Ứng dụng | Thế mạnh cốt lõi | Điểm hạn chế | Phù hợp với |
| :--- | :--- | :--- | :--- |
| **Migii JLPT** | Kho đề thi thử sát chuẩn JLPT (N5–N1), chấm điểm & phân tích lỗi sai, lộ trình theo ngày thi. | Không mạnh về học nền tảng từ đầu; thuật toán SRS chưa chuyên sâu; bản miễn phí nhiều quảng cáo. | Người ôn thi cấp tốc 2–3 tháng trước kỳ thi. |
| **Mazii** | Từ điển Nhật–Việt quốc dân, tra Kanji bằng vẽ tay/bộ thủ, âm Hán-Việt rõ ràng, có cộng đồng dịch nghĩa. | Thiên về công cụ tra cứu hơn là lộ trình học bài bản; flashcard còn cơ bản. | Công cụ tra cứu hằng ngày cho mọi trình độ. |
| **HeyJapan** | Giao diện vui nhộn, gamification tốt, dạy bảng chữ cái và giao tiếp cơ bản dễ tiếp cận. | Chưa đủ chiều sâu cho luyện thi N3–N1 và ngữ pháp chuyên sâu. | Người mới bắt đầu (Beginner). |
| **Todaii (Easy Japanese)** | Đọc báo NHK/tin tức thực tế theo cấp độ, bật/tắt Furigana, chạm tra từ trực tiếp, luyện nghe podcast. | Thiếu hệ thống bài học ngữ pháp/từ vựng bài bản và phòng thi thử chuẩn JLPT. | Người từ N4/N3 trở lên muốn luyện Đọc – Nghe thực tế. |
| **Dekiru** | Bám sát giáo trình chuẩn (*Minna no Nihongo*, *Soumatome*, *Shin Kanzen Master*). | Trải nghiệm mobile đôi lúc còn nặng tính "sách giáo khoa số hóa", ít cá nhân hóa bằng SRS. | Người tự học thích đi theo giáo trình truyền thống. |
| **Bunpro** (Quốc tế) | "Vua ngữ pháp JLPT", giải thích cực gọn, SRS điền khuyết ngữ cảnh xuất sắc. | Giao diện tiếng Anh, chưa hỗ trợ tiếng Việt tốt; không có thi thử full JLPT. | Người học quốc tế giỏi tiếng Anh. |
| **WaniKani** (Quốc tế) | Học Kanji qua bộ thủ & câu chuyện (Mnemonics) kết hợp SRS chặt chẽ (~2.000 Kanji, 6.000 từ). | Chỉ tiếng Anh, lộ trình cứng nhắc, không dạy ngữ pháp/nghe hiểu. | Người muốn cày Kanji dài hạn. |
| **Renshuu** (Quốc tế) | Hệ sinh thái SRS toàn diện, miễn phí hào phóng, không quảng cáo, nhiều mini-game. | Giao diện nhiều tùy chỉnh dễ rối với người mới; thiếu hỗ trợ tiếng Việt & đề thi JLPT chuẩn. | Người thích tự tùy biến lịch học. |

### 2.2. Khoảng trống thị trường & Cơ hội khác biệt hóa (USP)
1. **Thiếu sự liên thông giữa "Luyện đề" và "Ôn tập SRS":** Ở hầu hết các app luyện thi hiện tại, làm sai câu nào chỉ xem giải thích rồi bỏ qua. **Cơ hội:** Mọi từ vựng/ngữ pháp làm sai trong bài kiểm tra hoặc đề thi thử sẽ **tự động đưa vào hàng đợi ôn tập FSRS** của người dùng.
2. **SRS thế hệ cũ hoặc thiếu vắng:** Đa số app Việt Nam chỉ dùng flashcard lật mặt cơ bản hoặc SM-2 cũ. **Cơ hội:** Áp dụng thuật toán **FSRS (Free Spaced Repetition Scheduler)** giúp giảm 20–30% khối lượng ôn tập mà vẫn giữ tỷ lệ nhớ trên 90%.
3. **Học Kanji tối ưu riêng cho người Việt:** Tận dụng lợi thế **âm Hán-Việt** kết hợp phân tích bộ thủ và hình ảnh gợi nhớ (Mnemonics) — điều các app quốc tế không làm được.
4. **Ngữ pháp dễ nhầm lẫn (So sánh sắc thái):** Người học N3–N1 rất hay nhầm các cặp ngữ pháp tương đồng (VD: うちに vs 間に, わけだ vs はずだ). Bổ sung mục **So sánh & Phân biệt trực tiếp** sẽ tạo giá trị thực tế rất lớn.

---

## 3. PHÂN TÍCH CHUẨN KỲ THI JLPT (N5 – N1)

Để tính năng **Thi thử chuẩn JLPT** đáng tin cậy và sát thực tế, ứng dụng cần mô phỏng chính xác cấu trúc thời gian, các phần thi và cơ chế tính điểm của kỳ thi JLPT chính thức.

### 3.1. Cấu trúc thời gian & Phần thi theo cấp độ

| Cấp độ | Phần 1: Kiến thức ngôn ngữ (Từ vựng) | Phần 2: Ngữ pháp & Đọc hiểu | Phần 3: Nghe hiểu | Tổng thời gian |
| :--- | :---: | :---: | :---: | :---: |
| **N5** | 20 phút | 40 phút | 30 phút | **~90 phút** |
| **N4** | 25 phút | 55 phút | 35 phút | **~105 phút** |
| **N3** | 30 phút | 70 phút | 40 phút | **~140 phút** |
| **N2** | Gộp chung **Từ vựng – Ngữ pháp – Đọc hiểu**: 105 phút | *(Gộp cùng Phần 1)* | 50 phút | **~155 phút** |
| **N1** | Gộp chung **Từ vựng – Ngữ pháp – Đọc hiểu**: 110 phút | *(Gộp cùng Phần 1)* | 55 phút | **~165 phút** |

### 3.2. Cơ chế chấm điểm, Điểm đỗ & Điểm liệt (Sectional Cutoff)
Kỳ thi JLPT tính trên thang điểm **180** (áp dụng lý thuyết ứng đáp câu hỏi **IRT – Item Response Theory** để chuẩn hóa độ khó). Để đỗ, thí sinh phải thỏa mãn **đồng thời 2 điều kiện**:
1. Tổng điểm $\ge$ Điểm chuẩn đỗ của cấp độ.
2. Điểm từng phần thi $\ge$ Điểm liệt (Sectional Pass Mark). *Nếu bất kỳ phần nào dưới điểm liệt, thí sinh trượt toàn bộ kỳ thi dù tổng điểm rất cao.*

| Cấp độ | Điểm đỗ (Tổng / 180) | Cơ cấu phần tính điểm | Điểm tối đa từng phần | Điểm liệt từng phần |
| :--- | :---: | :--- | :---: | :---: |
| **N5** | **80 / 180** | • Kiến thức ngôn ngữ + Đọc hiểu<br>• Nghe hiểu | 120<br>60 | **38**<br>**19** |
| **N4** | **90 / 180** | • Kiến thức ngôn ngữ + Đọc hiểu<br>• Nghe hiểu | 120<br>60 | **38**<br>**19** |
| **N3** | **95 / 180** | • Kiến thức ngôn ngữ (Từ vựng + Ngữ pháp)<br>• Đọc hiểu<br>• Nghe hiểu | 60<br>60<br>60 | **19**<br>**19**<br>**19** |
| **N2** | **90 / 180** | • Kiến thức ngôn ngữ (Từ vựng + Ngữ pháp)<br>• Đọc hiểu<br>• Nghe hiểu | 60<br>60<br>60 | **19**<br>**19**<br>**19** |
| **N1** | **100 / 180** | • Kiến thức ngôn ngữ (Từ vựng + Ngữ pháp)<br>• Đọc hiểu<br>• Nghe hiểu | 60<br>60<br>60 | **19**<br>**19**<br>**19** |

### 3.3. Các dạng bài (Mondai) bắt buộc cần hỗ trợ trong Engine thi
- **Từ vựng / Kanji:** Đọc Kanji (Cách đọc Hiragana), Viết Kanji (Chọn chữ Hán đúng), Cấu tạo từ (N2–N1), Nghĩa theo ngữ cảnh, Từ đồng nghĩa, Cách dùng từ trong câu.
- **Ngữ pháp:** Chọn mẫu ngữ pháp phù hợp, **Bài tập dấu sao (`★`)** (sắp xếp 4 mảnh ghép vào câu), Đọc điền vào đoạn văn (Cloze text).
- **Đọc hiểu (Dokkai):** Đoạn ngắn, đoạn trung bình, đoạn dài, so sánh 2 đoạn văn (N2–N1), tìm kiếm thông tin (bảng biểu, thông báo).
- **Nghe hiểu (Choukai):** Hiểu chủ đề (có tranh minh họa), hiểu điểm chính, hiểu khái quát, phản xạ nhanh (không có câu hỏi in sẵn), hiểu tổng hợp.

---

## 4. HỆ THỐNG TÍNH NĂNG ĐỀ XUẤT (FEATURE SPECIFICATION)

### 4.1. Nhóm tính năng cốt lõi (Phát triển sâu từ yêu cầu ban đầu)

#### 1. Học Từ vựng (Vocabulary)
- Phân loại đa chiều: Theo cấp độ **JLPT (N5–N1)**, theo **giáo trình phổ biến** (*Minna no Nihongo*, *Soumatome*, *Mimikara Oboeru*), và theo **chủ đề giao tiếp**.
- Thẻ học đa phương tiện: Chữ Hán + Furigana, âm Hán-Việt, nghĩa tiếng Việt, **trọng âm (Pitch Accent)**, file nghe giọng bản xứ (nam/nữ), câu ví dụ thực tế (có âm thanh).
- Chế độ học tương tác: Nhận diện nghĩa, nghe chọn từ, điền cách đọc Hiragana, ghép cặp.

#### 2. Học Ngữ pháp (Grammar)
- Trình bày cấu trúc rõ ràng: Công thức chia thể, ý nghĩa, sắc thái trang trọng/suồng sã (Keigo/Casual), lưu ý lỗi sai thường gặp.
- **Bảng so sánh ngữ pháp dễ nhầm:** Liên kết chéo các mẫu câu gần nghĩa (kèm ví dụ đối chiếu).
- Bài tập thực hành ngay sau lý thuyết: Điền trợ từ/chia thể động từ, bài tập sắp xếp câu dấu sao (`★`), dịch câu ngắn.

#### 3. Ôn tập thông minh (Smart Review – FSRS)
- Tích hợp thuật toán **FSRS** tự động tính toán thời điểm "sắp quên" để nhắc ôn đúng lúc (4 mức đánh giá: *Quên / Khó / Tốt / Dễ*).
- **Ngân hàng lỗi sai (Mistake Bank):** Tự động thu thập mọi câu hỏi làm sai từ Mini-test và Đề thi thử để tạo phiên ôn tập khắc phục điểm yếu.
- Tùy chọn bộ lọc ôn tập: Ôn hỗn hợp, chỉ ôn Từ vựng, chỉ ôn Kanji, chỉ ôn Ngữ pháp, hoặc chế độ **Cram Mode** (ôn cấp tốc trước ngày thi).

#### 4. Hệ thống bài kiểm tra (Quizzes & Mini-Tests)
- **Quick Quiz 5 phút:** Kiểm tra nhanh 10 câu hỏi theo chủ đề hoặc kỹ năng.
- **Kiểm tra cuối bài / cuối chương:** Mở khóa bài tiếp theo, đảm bảo nắm chắc kiến thức trước khi đi tiếp.
- **Luyện chuyên sâu từng dạng bài (Mondai Drill):** Ví dụ luyện riêng 20 câu dấu sao (`★`) hoặc 20 câu cách dùng từ.

#### 5. Phòng thi thử chuẩn JLPT (JLPT Exam Simulator)
- **Chế độ Thi thật (Real Exam Mode):** Đếm ngược đúng thời gian từng phần; không hiển thị đáp án ngay; phần Nghe hiểu chỉ phát **1 lần duy nhất** (không tua lại) giống phòng thi thật.
- **Chế độ Luyện tập (Practice Mode):** Cho phép tạm dừng, xem giải thích từng câu, tua lại audio nghe hiểu kèm script.
- **Báo cáo kết quả chuyên sâu:**
  - Chấm điểm quy đổi thang 180 + đánh giá Đỗ/Trượt + **Cảnh báo điểm liệt**.
  - Biểu đồ Radar phân tích 4 kỹ năng & tỷ lệ đúng theo từng dạng bài (Mondai).
  - Nút **"Đưa các kiến thức sai vào ôn tập FSRS"** chỉ bằng 1 chạm.

---

### 4.2. Nhóm tính năng mở rộng được đề xuất thêm (Từ khảo sát thị trường)

| # | Nhóm tính năng | Mô tả chi tiết | Giá trị mang lại |
| :---: | :--- | :--- | :--- |
| **1** | **Bảng chữ cái & Kanji chuyên sâu** | Học Hiragana/Katakana + 2.136 Joyo Kanji. Hiển thị thứ tự nét viết (SVG động từ KanjiVG), phân tích **Bộ thủ**, **Âm Hán-Việt**, câu chuyện ghi nhớ (Mnemonics), và **tập viết trên màn hình cảm ứng** có chấm nét. | Giữ chân người mới từ ngày đầu; giải quyết nỗi sợ lớn nhất của người học tiếng Nhật là Kanji. |
| **2** | **Luyện Nghe & Shadowing** | Kho bài nghe phân cấp N5–N1, tùy chỉnh tốc độ (`0.75x`, `1.0x`, `1.25x`), lặp đoạn A–B, bật/tắt phụ đề Nhật–Việt, ghi âm giọng người học để so sánh với giọng mẫu. | Khắc phục điểm yếu phổ biến nhất (rất nhiều thí sinh trượt vì điểm liệt Nghe hiểu). |
| **3** | **Luyện Đọc hiểu (Dokkai) & Đọc báo** | Các bài đọc ngắn/tin tức hằng ngày phân cấp N5–N1; nút bật/tắt Furigana; **chạm trực tiếp vào bất kỳ từ nào** để bật pop-up tra nghĩa và lưu vào bộ ôn tập. | Tăng tốc độ đọc hiểu thực tế, giúp ứng dụng được mở hằng ngày ngay cả khi không ôn thi. |
| **4** | **Từ điển tích hợp (Instant Lookup)** | Thanh tra cứu Nhật–Việt / Kanji / Ngữ pháp tích hợp sẵn trong app, hỗ trợ tra bằng giọng nói và vẽ tay Kanji. | Giảm lý do người dùng phải thoát app sang Mazii. |
| **5** | **Kiểm tra đầu vào & Lộ trình cá nhân** | Bài Placement Test 10 phút xác định trình độ hiện tại. Người dùng nhập mục tiêu (VD: *Đỗ N3 kỳ thi 07/2027, học 30 phút/ngày*), app tự tạo lịch học từng ngày. | Tạo định hướng rõ ràng, tránh cảm giác "ngợp" kiến thức. |
| **6** | **Gamification & Duy trì thói quen** | Chuỗi ngày học (Streak + Streak Freeze), điểm kinh nghiệm (XP), huy hiệu cột mốc, mục tiêu hằng ngày, thông báo nhắc học thông minh theo khung giờ người dùng hay mở app. | Tăng mạnh tỷ lệ quay lại (D7/D30 Retention). |
| **7** | **Trợ lý AI (Phase nâng cao)** | • **AI giải thích câu sai:** Hỏi đáp sâu tại sao đáp án A đúng, B sai.<br>• **AI chấm câu ví dụ:** Người dùng tự đặt câu với ngữ pháp vừa học, AI sửa lỗi tự nhiên như người bản xứ.<br>• **AI luyện hội thoại (Kaiwa):** Đóng vai tình huống đời sống/phỏng vấn. | Tạo lợi thế cạnh tranh hiện đại, là tính năng bán gói Pro/VIP rất hiệu quả. |
| **8** | **Học Offline (Offline-first)** | Cho phép tải trọn bộ gói dữ liệu N5–N1 (văn bản + audio) về máy để học và ôn tập không cần Internet, tự đồng bộ tiến độ khi có mạng. | Cực kỳ thiết thực với sinh viên và người đi làm di chuyển nhiều. |

---

### 4.3. Ma trận ưu tiên tính năng (MoSCoW) cho phiên bản đầu tiên (MVP)

- **Must-Have (Bắt buộc có ở MVP):** Đăng nhập/Đồng bộ tài khoản, Bảng chữ cái (Hira/Kata), Học Từ vựng + Kanji cơ bản + Ngữ pháp (N5–N4), Ôn tập SRS (FSRS), Mini-test, Phòng thi thử chuẩn JLPT (ít nhất 3–5 đề/cấp độ cho N5–N4), Biểu đồ tiến độ & Streak cơ bản, Offline cho dữ liệu học đã tải.
- **Should-Have (Phiên bản V1.1 – V1.2):** Mở rộng đầy đủ dữ liệu N3–N2–N1, Lộ trình cá nhân hóa + Placement Test, Từ điển tra cứu nhanh (chạm tra từ), Tập viết Kanji có chấm nét, Luyện đọc hiểu (Dokkai) & Nghe hiểu chuyên sâu (tốc độ, lặp đoạn).
- **Could-Have (Phiên bản V2.0):** Đọc báo tin tức hằng ngày, Trợ lý AI (giải thích câu sai, chấm câu, luyện nói Kaiwa), Bảng xếp hạng cộng đồng & Kỳ thi thử online định kỳ toàn hệ thống.
- **Won't-Have sớm (Chưa làm ở năm đầu):** Mạng xã hội phức tạp (feed đăng bài), lớp học livestream 1-1 với giáo viên thật (tốn chi phí vận hành lớn).

---

## 5. KIẾN TRÚC KỸ THUẬT & CHIẾN LƯỢC DỮ LIỆU

### 5.1. Đề xuất Tech Stack

| Thành phần | Công nghệ đề xuất | Lý do lựa chọn |
| :--- | :--- | :--- |
| **Mobile App** | **Flutter** *(Khuyến nghị số 1)*<br>*(Hoặc React Native + Expo)* | **Flutter:** Hiệu năng render 60/120fps mượt mà cho tập viết Kanji (Canvas/SVG), giao diện đồng nhất iOS & Android, hệ sinh thái SQLite/Audio ổn định, 1 codebase tiết kiệm 40% chi phí. *(Chọn React Native nếu đội ngũ đã mạnh sẵn TypeScript/React).* |
| **Local Storage (Offline-first)** | **SQLite (Drift / Floor)** | Truy vấn từ điển, thẻ SRS và dữ liệu bài học cực nhanh hoàn toàn offline, không phụ thuộc mạng. |
| **Backend API** | **Node.js (NestJS)** hoặc **Go (Fiber/Gin)** | NestJS (TypeScript) dễ tuyển nhân sự, phát triển nhanh, kiến trúc module sạch; Go nếu ưu tiên chịu tải cực cao với chi phí server thấp. |
| **Database & Cache** | **PostgreSQL** + **Redis** | PostgreSQL lưu dữ liệu quan hệ (người dùng, tiến độ, bài thi, nội dung) bền vững; Redis làm cache bảng xếp hạng, session và rate-limit. |
| **Media & Audio Storage** | **Cloudflare R2** (hoặc AWS S3 + CloudFront) | Lưu hàng chục nghìn file audio phát âm & đề nghe hiểu với **chi phí băng thông gần như bằng 0** (Cloudflare R2 miễn phí egress). |
| **Auth & Push Notification** | **Firebase Auth** (Google/Apple Sign-in) + **FCM** | Triển khai nhanh, đáp ứng bắt buộc Sign in with Apple trên App Store, hỗ trợ gửi nhắc lịch ôn tập SRS. |
| **Thuật toán SRS** | **FSRS** (`fsrs` / `ts-fsrs` / port Dart) | Mã nguồn mở (MIT/BSD), tối ưu trí nhớ vượt trội so với SM-2. |
| **AI Services (Phase 3+)** | **Gemini API** (Flash cho giải thích nhanh/rẻ, Pro cho chấm văn) + **TTS/STT** | Chi phí thấp, hỗ trợ tiếng Nhật và tiếng Việt tự nhiên. |

### 5.2. Sơ đồ kiến trúc hệ thống tổng quan

```mermaid
flowchart TB
    subgraph Client ["Mobile App (iOS & Android - Flutter)"]
        UI["UI / UX Layer<br/>(Học, Ôn FSRS, Phòng thi JLPT)"]
        Engine["Local Engines<br/>(FSRS Scheduler, Kanji Canvas, Exam Timer)"]
        LocalDB[("SQLite Local DB<br/>(Offline Packs & Review Queue)")]
        UI --> Engine
        Engine <--> LocalDB
    end

    subgraph Cloud ["Backend & Cloud Infrastructure"]
        API["API Gateway / NestJS Backend"]
        PG[("PostgreSQL<br/>(Users, Content, Exam Results)")]
        Redis[("Redis<br/>(Cache, Streaks, Leaderboard)")]
        R2[("Cloudflare R2 + CDN<br/>(Audio, Images, Offline Bundles)")]
        CMS["Admin CMS Web<br/>(Quản lý Từ vựng, Ngữ pháp, Đề thi)"]
        AI["AI Service<br/>(Giải thích câu sai, Kaiwa)"]
    end

    UI <-->|REST / Sync API| API
    UI -->|Download Audio / Packs| R2
    API <--> PG
    API <--> Redis
    API <--> AI
    CMS --> API
```

### 5.3. Thiết kế dữ liệu cốt lõi (Core Data Entities)
1. **Nhóm Nội dung (Content):**
   - `jlpt_levels` (N5 → N1)
   - `vocabularies` (kanji, kana, pitch_accent, han_viet, meaning_vi, audio_url, level_id, examples_json)
   - `kanjis` (character, han_viet, onyomi, kunyomi, strokes, radicals, mnemonic_vi, svg_data, level_id)
   - `grammars` (pattern, structure, meaning_vi, usage_notes, similar_grammar_ids, examples_json, level_id)
2. **Nhóm Luyện thi (Assessment):**
   - `exams` (title, level_id, total_duration, sections_config_json, is_official_format)
   - `questions` (exam_id, section_type, mondai_type, content_json, audio_url, options_json, correct_answer, explanation_vi, linked_vocab_ids, linked_grammar_ids)
   - `exam_attempts` (user_id, exam_id, answers_json, section_scores_json, total_score, passed_flag, completed_at)
3. **Nhóm Học tập cá nhân (Learning & SRS):**
   - `user_srs_cards` (user_id, item_type, item_id, stability, difficulty, due_date, state, reps, lapses)
   - `user_mistakes` (user_id, question_id, wrong_count, last_wrong_at, resolved)
   - `study_plans` (user_id, target_level, target_date, daily_minutes, progress_json)

### 5.4. Chiến lược nguồn dữ liệu & Bản quyền (Rất quan trọng)
Xây dựng nội dung học tiếng Nhật tốn nhiều công sức nhất. Cần kết hợp **dữ liệu mở hợp pháp** và **biên soạn tiếng Việt có kiểm duyệt**:
- **Từ điển & Từ vựng nền:** Sử dụng **JMdict** (giấy phép CC BY-SA 4.0) làm xương sống chuẩn hóa từ vựng, cách đọc và phân loại từ loại; kết hợp biên dịch/biên tập nghĩa tiếng Việt và âm Hán-Việt chuẩn xác.
- **Dữ liệu Kanji & Nét viết:** Sử dụng **KANJIDIC2** (CC BY-SA 4.0) cho thông tin âm On/Kun, số nét, cấp độ và **KanjiVG** (CC BY-SA 3.0) cho đường dẫn vector SVG tập viết nét.
- **Câu ví dụ:** Tham khảo kho **Tatoeba** (CC BY 2.0 / CC0) và tinh chỉnh lại bằng đội ngũ chuyên môn N1/N2.
- **Đề thi JLPT:** **Tuyệt đối không sao chép nguyên văn đề thi bản quyền** từ các nhà xuất bản hoặc đề thật bị rò rỉ (dễ bị gỡ app khỏi App Store/Google Play). Thay vào đó, xây dựng ngân hàng câu hỏi **mô phỏng sát cấu trúc Mondai và độ khó JLPT** do giáo viên tiếng Nhật biên soạn (có thể dùng AI hỗ trợ tạo bản nháp, nhưng **bắt buộc giáo viên N1/người bản xứ kiểm duyệt 100%**).
- **Âm thanh (Audio):** Dùng giọng đọc chất lượng cao (Azure Neural TTS / ElevenLabs / VOICEVOX) cho từ vựng đơn lẻ để tiết kiệm chi phí ở giai đoạn đầu, và ưu tiên **thu âm giọng người bản xứ** cho các đề thi Nghe hiểu chuẩn JLPT.

---

## 6. KẾ HOẠCH PHÁT TRIỂN CHI TIẾT (ROADMAP 7–8 THÁNG)

```mermaid
flowchart LR
    P1["Giai đoạn 1<br/>Khảo sát & Thiết kế<br/>(Tuần 1–4)"] --> P2["Giai đoạn 2<br/>Phát triển MVP (N5–N4)<br/>(Tuần 5–14)"]
    P2 --> P3["Giai đoạn 3<br/>Mở rộng Full JLPT (N3–N1)<br/>(Tuần 15–22)"]
    P3 --> P4["Giai đoạn 4<br/>AI, Tối ưu & Scale<br/>(Tuần 23–30)"]
```

### Giai đoạn 1: Khảo sát, Thiết kế UX/UI & Kiến trúc (Tuần 1 – Tuần 4)
- **Mục tiêu:** Chốt đặc tả sản phẩm (PRD), thiết kế giao diện hoàn chỉnh, dựng nền tảng kỹ thuật và bắt đầu biên soạn dữ liệu N5–N4.
- **Công việc chính:**
  - Viết PRD chi tiết và User Flow cho 5 luồng chính: Onboarding, Học bài mới, Ôn tập FSRS, Mini-test, Thi thử JLPT.
  - Thiết kế Design System & Prototype tương tác trên Figma (tối ưu trải nghiệm đọc chữ Nhật, cỡ chữ Furigana rõ ràng, hỗ trợ Dark Mode).
  - Khởi tạo dự án Flutter, Backend NestJS, PostgreSQL, Cloudflare R2, CI/CD.
  - Xây dựng **Admin CMS tối giản** để đội nội dung bắt đầu nhập liệu Từ vựng, Kanji, Ngữ pháp và Đề thi N5–N4.
- **Sản phẩm bàn giao:** Tài liệu PRD, Figma UI Kit + Prototype, Kiến trúc DB, Admin CMS v1 hoạt động.

### Giai đoạn 2: Phát triển bản MVP – Tập trung N5 & N4 (Tuần 5 – Tuần 14)
- **Mục tiêu:** Ra mắt sản phẩm tối thiểu (MVP) hoàn chỉnh vòng lặp Học → Ôn tập FSRS → Thi thử JLPT cho cấp độ N5 & N4, phát hành Beta/Soft Launch.
- **Chia nhỏ theo Sprint (2 tuần/Sprint):**
  - **Sprint 1 (Tuần 5–6):** Xác thực tài khoản (Google/Apple/Email), Onboarding chọn mục tiêu, Học bảng chữ cái Hiragana & Katakana, khung tải dữ liệu Offline SQLite.
  - **Sprint 2 (Tuần 7–8):** Module Học Từ vựng (Flashcard, Audio, Ví dụ) và Module Học Ngữ pháp (Cấu trúc, Ví dụ, Bài tập điền từ & dấu sao `★`).
  - **Sprint 3 (Tuần 9–10):** Tích hợp **Engine Ôn tập FSRS**, Hàng đợi ôn tập hằng ngày, Ngân hàng lỗi sai (Mistake Bank), Streak & Thông báo nhắc học.
  - **Sprint 4 (Tuần 11–12):** Xây dựng **Phòng thi thử chuẩn JLPT** (Timer theo phần, Trình phát audio khóa tua, Chấm điểm + Cảnh báo điểm liệt, Màn hình giải thích chi tiết) + Mini-test.
  - **Sprint 5 (Tuần 13–14):** Kiểm thử toàn diện (QA, test offline/sync, kiểm tra độ chính xác nội dung N5–N4), tối ưu hiệu năng, đóng gói và đưa lên **TestFlight / Google Play Closed Beta** với 100–300 người dùng thật.
- **Sản phẩm bàn giao:** Bản MVP ổn định trên iOS & Android với đầy đủ dữ liệu N5–N4 (~1.500 từ vựng, ~300 Kanji, ~200 mẫu ngữ pháp, 6–10 đề thi thử chuẩn JLPT).

### Giai đoạn 3: Mở rộng Full JLPT (N3 – N1) & Tính năng tăng giữ chân (Tuần 15 – Tuần 22)
- **Mục tiêu:** Hoàn thiện nội dung toàn diện N5–N1, bổ sung các tính năng giữ chân mạnh (Kanji, Nghe/Đọc, Từ điển) và tích hợp thanh toán (Monetization).
- **Công việc chính:**
  - Mở rộng dữ liệu chuẩn cho **N3, N2, N1** (từ vựng, ngữ pháp so sánh sắc thái, kho đề thi thử).
  - Ra mắt **Module Kanji chuyên sâu**: Bộ thủ, Âm Hán-Việt, Mnemonics, Tập viết nét SVG (KanjiVG).
  - Ra mắt **Luyện Nghe hiểu & Đọc hiểu (Dokkai)** chuyên sâu (chạm tra từ pop-up, bật/tắt Furigana, lặp đoạn audio A–B).
  - Ra mắt **Từ điển tích hợp nhanh** & **Kiểm tra đầu vào (Placement Test) + Lộ trình học theo ngày thi**.
  - Tích hợp **In-App Purchase (RevenueCat)** cho iOS & Android, hệ thống Analytics (PostHog/Firebase Analytics).
  - **Official Launch (Ra mắt chính thức)** trên App Store & Google Play.

### Giai đoạn 4: Tích hợp AI, Cộng đồng & Tối ưu tăng trưởng (Tuần 23 – Tuần 30)
- **Mục tiêu:** Tạo lợi thế cạnh tranh vượt trội bằng AI, mở rộng nội dung thực tế và tối ưu tỷ lệ chuyển đổi trả phí.
- **Công việc chính:**
  - Tích hợp **Trợ lý AI**: Giải thích câu sai theo ngữ cảnh, chấm sửa câu ví dụ người dùng tự đặt, luyện hội thoại Kaiwa theo chủ đề.
  - Ra mắt mục **Đọc báo/Tin tức ngắn hằng ngày** phân cấp N5–N1.
  - Tổ chức **Kỳ thi thử JLPT Online định kỳ** (trước kỳ thi tháng 7 và tháng 12) có bảng xếp hạng và chứng nhận điện tử giả lập.
  - A/B Testing màn hình Paywall, luồng Onboarding, tối ưu ASO (App Store Optimization).

---

## 7. ĐỘI NGŨ, MÔ HÌNH KINH DOANH & QUẢN TRỊ RỦI RO

### 7.1. Đề xuất cơ cấu đội ngũ

| Mô hình | Quy mô | Vai trò cụ thể | Phù hợp khi |
| :--- | :---: | :--- | :--- |
| **Tinh gọn (Indie / Lean Startup)** | **3 – 4 người** | • 1 Full-stack / Mobile Dev (Flutter + Backend)<br>• 1 UI/UX Designer (part-time/freelance)<br>• 1–2 Chuyên viên nội dung tiếng Nhật (N1/N2) | Tự khởi nghiệp, ngân sách hạn chế, ưu tiên ra MVP nhanh để kiểm chứng thị trường. |
| **Tiêu chuẩn (Product Team)** | **6 – 7 người** | • 1 Product Manager / BA<br>• 1 UI/UX Designer<br>• 2 Mobile Developers (Flutter)<br>• 1 Backend Developer<br>• 1 QA Tester<br>• 2 Chuyên viên nội dung tiếng Nhật (N1/Giáo viên) | Muốn phát triển nhanh song song nhiều module, chất lượng kiểm thử và nội dung cao ngay từ đầu. |

### 7.2. Mô hình kinh doanh (Monetization)
Mô hình **Freemium + Subscription** phù hợp nhất với ứng dụng giáo dục tại Việt Nam:
- **Gói Miễn phí (Free):**
  - Học trọn bộ bảng chữ cái, toàn bộ kiến thức N5 cơ bản.
  - Giới hạn số thẻ ôn FSRS/ngày hoặc giới hạn 1–2 đề thi thử/cấp độ.
  - Không chèn quảng cáo gây ức chế giữa bài làm đề thi (tránh mất thiện cảm người dùng).
- **Gói Pro (Trả phí):**
  - Mở khóa toàn bộ N5–N1, không giới hạn ôn tập FSRS, toàn bộ kho đề thi thử JLPT, chế độ Offline, tập viết Kanji, giải thích chi tiết & Trợ lý AI.
  - Gợi ý khung giá tham khảo thị trường Việt Nam: **Theo tháng** (~79.000 – 99.000 VNĐ), **Theo năm** (~499.000 – 699.000 VNĐ – gói chủ lực), **Gói cấp tốc 3 tháng mùa thi** (~199.000 VNĐ), và **Trọn đời (Lifetime)** cho nhóm Early Adopters.

### 7.3. Quản trị rủi ro & Giải pháp

| Rủi ro | Mức độ | Giải pháp giảm thiểu |
| :--- | :---: | :--- |
| **Sai sót nội dung tiếng Nhật / Đáp án đề thi** | Cao | Thiết lập quy trình 2 lớp: Biên soạn → Giáo viên N1/người bản xứ duyệt; thêm nút **"Báo lỗi câu hỏi"** ngay trên app để cộng đồng hỗ trợ sửa nhanh. |
| **Bản quyền dữ liệu & đề thi** | Cao | Chỉ dùng nguồn mở tuân thủ giấy phép (JMdict, KANJIDIC2, KanjiVG kèm ghi nguồn đầy đủ); tự biên soạn đề mô phỏng JLPT, không sao chép sách/đề thi gốc. |
| **Người dùng bỏ cuộc sớm (Churn cao)** | Cao | Thiết kế bài học ngắn 5–10 phút, Placement Test xếp đúng trình độ, FSRS giảm tải ôn tập, nhắc nhở thông minh đúng giờ. |
| **Chi phí AI & Audio tăng cao khi nhiều user** | Trung bình | Cache các câu giải thích AI phổ biến vào DB dùng chung; lưu toàn bộ audio trên Cloudflare R2 (miễn phí băng thông); giới hạn lượt hỏi AI theo gói Pro. |

### 7.4. Chỉ số đo lường thành công (KPIs cốt lõi)
- **Tỷ lệ giữ chân (Retention):** D1 $\ge$ 40%, D7 $\ge$ 20%, D30 $\ge$ 10%.
- **Mức độ gắn kết (Engagement):** Tỷ lệ hoàn thành phiên ôn tập FSRS hằng ngày $\ge$ 60%; Thời gian học trung bình $\ge$ 15 phút/ngày.
- **Kinh doanh (Business):** Tỷ lệ chuyển đổi Free → Paid (Conversion Rate) đạt 3% – 6% (tăng đột biến vào tháng 5–6 và tháng 10–11 trước kỳ thi JLPT).

---

## 8. CÁC QUYẾT ĐỊNH CẦN THỐNG NHẤT ĐỂ BẮT ĐẦU

Để chuyển từ giai đoạn kế hoạch sang triển khai thực tế, bạn nên chốt trước **4 quyết định** sau:

1. **Đối tượng & Phạm vi MVP:** Bạn muốn bắt đầu từ **N5–N4** (ra mắt nhanh trong 3 tháng) hay làm ngay **N5–N3**?
2. **Nền tảng & Công nghệ:** Bạn ưu tiên **Flutter** hay **React Native** (tùy vào thế mạnh kỹ thuật hiện có của bạn/team)?
3. **Nguồn lực & Ngân sách:** Dự án do **cá nhân bạn tự phát triển (Solo/Indie)** hay có **đội ngũ (Dev + Nội dung)** cùng làm?
4. **Ngôn ngữ giao diện:** Tập trung hoàn toàn vào **thị trường Việt Nam (Tiếng Việt)** trước, hay thiết kế đa ngôn ngữ (Việt + Anh) ngay từ đầu để mở rộng quốc tế?

---
*Báo cáo này là tài liệu nền tảng. Sau khi bạn chốt 4 câu hỏi trên, bước tiếp theo có thể triển khai ngay: viết **Tài liệu đặc tả chi tiết (PRD)**, thiết kế **Database Schema SQL**, và khởi tạo **bộ khung mã nguồn (Project Boilerplate)** cho ứng dụng.*
