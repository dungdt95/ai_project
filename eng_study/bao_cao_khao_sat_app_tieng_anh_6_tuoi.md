# Báo Cáo Khảo Sát & Đề Xuất Chức Năng: Mobile App Học Tiếng Anh Cho Trẻ Từ 6 Tuổi (Phiên Bản Cá Nhân)

> **Mục tiêu:** Xây dựng ứng dụng di động học tiếng Anh từ con số 0 dành cho trẻ bắt đầu từ 6 tuổi, phục vụ **mục đích sử dụng cá nhân (phi thương mại)**, không quảng cáo, tối ưu chi phí vận hành (0đ) và cá nhân hóa tối đa cho bé.

---

## 1. Phân Tích Đối Tượng & Bối Cảnh Sử Dụng

### 1.1. Đặc điểm tâm sinh lý & nhận thức của trẻ 6 tuổi
- **Giai đoạn chuyển tiếp (tiền tiểu học / lớp 1):** Trẻ mới bắt đầu làm quen với mặt chữ tiếng Việt, chưa đọc hiểu nhanh bằng văn bản. Do đó, ứng dụng **không thể phụ thuộc vào chữ viết để hướng dẫn** mà phải dùng hình ảnh, biểu tượng trực quan và giọng nói.
- **Thời gian tập trung ngắn:** Trung bình **5–8 phút** cho một hoạt động đơn lẻ và **15–20 phút/ngày** cho toàn bộ buổi học.
- **Học qua đa giác quan (Multi-sensory):** Trẻ ghi nhớ tốt nhất qua vòng lặp **Nhìn (hình ảnh sinh động) – Nghe (âm thanh chuẩn) – Chạm/Kéo (tương tác) – Nói theo (phản xạ)**.
- **Kỹ năng vận động tinh còn đang phát triển:** Khó thao tác các nút nhỏ hoặc cử chỉ phức tạp (nhấn giữ, vuốt nhiều ngón, zoom).
- **Tâm lý nhạy cảm với sai sót:** Phản hồi tiêu cực (dấu X đỏ lớn, tiếng còi báo sai gắt) dễ khiến trẻ nản và sợ học. Cần phản hồi tích cực, an toàn khi thử sai.

### 1.2. Mục tiêu sư phạm giai đoạn khởi đầu (A0 / Pre-Starters)
1. **Làm quen âm thanh & ngữ điệu tự nhiên** (Nghe hiểu phản xạ trước khi ép đọc viết).
2. **Nhận diện bảng chữ cái & Ngữ âm cơ bản (Phonics):** Phân biệt tên chữ cái (*letter name*) và âm chữ cái (*letter sound*), tiến tới ghép vần đơn giản (từ CVC như *c-a-t, d-o-g, s-u-n*).
3. **Xây dựng vốn từ vựng cốt lõi:** 200–400 từ vựng quen thuộc xoay quanh đời sống hằng ngày của trẻ.
4. **Hình thành phản xạ nói câu ngắn:** Các mẫu câu giao tiếp đơn giản (*"Hello!"*, *"It's a red ball"*, *"I like apples"*).
5. **Tạo thói quen & niềm yêu thích học mỗi ngày** thay vì đặt nặng điểm số hay thi cử.

### 1.3. Lợi thế đặc thù của App Cá Nhân (Phi thương mại)
- **An toàn tuyệt đối:** 0 quảng cáo, 0 liên kết ra ngoài, 0 mua hàng trong ứng dụng (IAP), không thu thập dữ liệu giọng nói gửi lên máy chủ bên thứ ba.
- **Hoạt động Offline-First:** Không cần máy chủ (backend), không tốn phí duy trì hàng tháng, bé có thể học mọi lúc (trên ô tô, khi không có Wi-Fi).
- **Cá nhân hóa 100%:** Có thể đưa chính tên bé, sở thích (khủng long, công chúa, ô tô...) hoặc ảnh chụp người thân, đồ vật trong nhà vào bài học.

---

## 2. Khảo Sát Các Ứng Dụng Tiêu Biểu Trên Thị Trường

Khảo sát các ứng dụng học tiếng Anh hàng đầu cho trẻ 5–7 tuổi để chắt lọc điểm mạnh và loại bỏ các phần dư thừa:

| Tiêu chí | Duolingo ABC | Khan Academy Kids | Monkey Junior | Định hướng cho App Cá Nhân |
| :--- | :--- | :--- | :--- | :--- |
| **Trọng tâm sư phạm** | Đọc sớm & Phonics hệ thống (Science of Reading) | Chương trình toàn diện: Phonics, truyện tương tác, bài hát | Từ vựng đa giác quan (Flashcard) + Phonics + 4 kỹ năng | Kết hợp **Từ vựng trực quan + Phonics + Nghe/Nói phản xạ** |
| **Độ dài bài học** | Rất ngắn (2–4 phút/bài) | Ngắn (5–8 phút/hoạt động) | Ngắn (5–10 phút/bài) | **3–5 phút/bài**, chia nhỏ thành mini-game |
| **Luyện nói (Speaking)** | Hạn chế | Trung bình (hát theo, trả lời gợi mở) | Mạnh (chấm phát âm AI theo âm vị) | **Ghi âm phát lại giọng bé** + On-device STT khoan dung |
| **Tập viết (Writing)** | Tập tô chữ cái có mũi tên hướng dẫn | Tập tô chữ và ghép từ | Tập tô & ghép từ cơ bản | **Tập tô chữ cái (Letter Tracing)** đơn giản |
| **Gamification** | Bản đồ tuyến tính, nhân vật vui nhộn | Thư viện mở + nhân vật động vật dẫn dắt + quà tặng | Cấp độ + Sticker + thưởng sao | **Bản đồ chủ đề + Sao + Bộ sưu tập Sticker** |
| **Điểm cần lược bỏ** | — | Nội dung quá rộng (gồm cả Toán/Kỹ năng mềm) | Paywall, gói cước, hệ thống tài khoản/đồng bộ phức tạp | Bỏ đăng nhập, bỏ thanh toán, bỏ bảng xếp hạng, bỏ thông báo làm phiền |

---

## 3. Danh Mục Chức Năng Cần Có (Chi Tiết & Phân Loại)

### 3.1. Nhóm 1: Nội Dung & Lộ Trình Học Cốt Lõi (Core Learning)

1. **Lộ trình học theo chủ đề (Topic-based Learning Path):**
   - Chia thành **15–25 chủ đề** gần gũi, tăng dần độ khó:
     - *Giai đoạn làm quen:* Chào hỏi (Greetings), Màu sắc (Colors), Số đếm 1–20 (Numbers), Hình khối (Shapes).
     - *Thế giới quanh bé:* Gia đình (Family), Động vật (Animals), Hoa quả & Đồ ăn (Food & Fruits), Bộ phận cơ thể (Body Parts), Quần áo (Clothes), Đồ chơi (Toys).
     - *Sinh hoạt hằng ngày:* Trường học (School), Nhà cửa (My Home), Phương tiện giao thông (Vehicles), Thời tiết (Weather), Hành động cơ bản (Actions: *run, jump, eat, sleep*).
   - Mỗi chủ đề chỉ gồm **6–10 từ vựng** + **1–2 mẫu câu ngắn** để bé không bị quá tải.

2. **Bảng chữ cái & Ngữ âm (Alphabet & Phonics):**
   - Học 26 chữ cái: phân biệt rõ **tên chữ** (*A = /eɪ/*) và **âm thanh** (*a = /æ/ trong apple*).
   - Ghép âm đơn giản (Blending): ghép phụ âm – nguyên âm – phụ âm (CVC: *c-a-t → cat*, *p-i-g → pig*) kèm hiệu ứng trượt âm trực quan.

3. **Thẻ học đa giác quan (Interactive Flashcards):**
   - Hình ảnh minh họa rõ nét, nền sạch, đúng nghĩa trực diện (1 hình = 1 nghĩa).
   - Âm thanh giọng đọc chuẩn bản xứ với **2 tốc độ**: Tốc độ chuẩn (1.0x) và Tốc độ chậm (0.75x - biểu tượng chú rùa).
   - Hiệu ứng khi chạm vào hình ảnh (động vật kêu/nhảy, xe chạy...) giúp tăng khả năng ghi nhớ.

4. **Mẫu câu giao tiếp & Hội thoại mini (Mini Phrases):**
   - Thay vì học từ rời rạc, mỗi chủ đề có 1–2 mẫu câu gắn ngữ cảnh:
     - *Màu sắc:* *"It is blue." / "I like yellow."*
     - *Động vật:* *"What is this? — It's a dog."*
   - Có hình minh họa nhân vật nói thoại (bong bóng thoại + âm thanh).

5. **Bài hát & Truyện ngắn đồng bộ chữ (Sing-along & Read-to-me):** *(Giai đoạn 2)*
   - Bài hát thiếu nhi ngắn (30–90 giây) hoặc truyện tranh 5–8 trang/câu chuyện.
   - **Karaoke Highlight:** Tô sáng từng từ khi giọng đọc/bài hát vang lên để trẻ tự nhiên liên kết âm thanh với mặt chữ.

---

### 3.2. Nhóm 2: Bài Tập Tương Tác & Luyện 4 Kỹ Năng (Interactive Practice)

Mỗi bài học nên luân phiên 3–4 dạng trò chơi ngắn (mỗi trò 4–6 câu hỏi) để bé luôn thấy mới mẻ:

1. **Luyện Nghe (Listening):**
   - *Nghe và chạm hình đúng:* Phát âm *"Apple"*, hiển thị 2–4 hình để bé chọn.
   - *Nghe và tìm trong tranh:* Bức tranh lớn (ví dụ: nông trại), giọng đọc yêu cầu *"Tap the cow!"*.
   - *Ghép cặp âm thanh – hình ảnh:* Chạm loa nghe từ và nối với hình tương ứng.

2. **Luyện Nói (Speaking):**
   - *Nghe – Nhắc lại – Nghe lại giọng mình (Listen, Repeat & Playback):* Bé nhấn mic, nói theo, ứng dụng phát lại giọng bé ngay lập tức kèm lời khen. Đây là tính năng **rất dễ làm, miễn phí 100%, trẻ 6 tuổi cực kỳ thích**.
   - *Nhận diện giọng nói cơ bản (On-device Speech Recognition):* Dùng bộ nhận diện giọng nói có sẵn của Android/iOS với **ngưỡng chấm khoan dung** (chấp nhận phát âm gần đúng vì trẻ 6 tuổi có thể nói ngọng hoặc nhỏ). Nếu nhận diện không rõ sau 2 lần, tự động khích lệ và cho qua để bé không bị ức chế.

3. **Luyện Đọc (Early Reading):**
   - *Nhìn chữ – Chọn hình* và *Nhìn hình – Chọn chữ* (áp dụng sau khi bé đã quen âm thanh).
   - *Ghép chữ thành từ (Word Builder):* Cho các ô chữ cái xáo trộn (ví dụ: `C`, `A`, `T`), bé kéo thả vào ô trống có sẵn bóng chữ gợi ý.

4. **Luyện Viết cơ bản (Writing / Letter Tracing):** *(Giai đoạn 2)*
   - Tập tô chữ cái in hoa & in thường bằng ngón tay theo đường nét đứt có mũi tên đánh số thứ tự nét.
   - Không quá khắt khe về độ chính xác từng pixel; miễn đi đúng hướng nét là hoàn thành kèm hiệu ứng pháo hoa.

5. **Ôn tập thông minh (Smart Review / SRS nhẹ):**
   - Tự động lưu lại những từ bé chọn sai nhiều lần để đưa vào mục **"Ôn tập hôm nay"** (3–5 phút) vào ngày hôm sau.

---

### 3.3. Nhóm 3: Gamification & Tạo Động Lực Học (Engagement)

- **Bản đồ hành trình trực quan:** Các chủ đề được trình bày như các hòn đảo / chặng đường phiêu lưu. Hoàn thành bài nào sẽ sáng đèn / mở khóa bài tiếp theo (nhưng **phụ huynh vẫn có thể mở khóa tất cả** trong Cài đặt nếu muốn chọn bài cho bé).
- **Nhân vật đồng hành (Mascot):** Một nhân vật thân thiện (gấu, mèo, khủng long...) xuất hiện để cổ vũ, vỗ tay khi bé làm đúng và động viên khi bé làm sai.
- **Phần thưởng vi mô tức thì (Micro-rewards):**
  - Hoàn thành mỗi câu: âm thanh "ting!" vui tai + ngôi sao bay lên.
  - Hoàn thành mỗi bài: nhận 1–3 sao + mở hộp quà nhận **Sticker**.
  - **Sổ sưu tập Sticker / Góc trang trí:** Bé dùng sticker kiếm được dán vào bức tranh/căn phòng của mình.
- **Nguyên tắc "Thất bại an toàn" (Safe Failure):**
  - **Không** dùng dấu X đỏ lớn, **không** dùng âm thanh báo lỗi khó chịu, **không** trừ sao / mất mạng (hearts).
  - Khi chọn sai: hình chỉ rung nhẹ, nhân vật cười nhẹ nhàng nói *"Try again!"* và làm mờ bớt đáp án sai hoặc phát lại âm thanh gợi ý.

---

### 3.4. Nhóm 4: Thiết Kế UI/UX Chuyên Biệt Cho Trẻ 6 Tuổi

- **Ít chữ nhất có thể (Zero-Text Dependency):** Giao diện điều hướng dùng biểu tượng lớn, màu sắc rõ nghĩa, có giọng nói hướng dẫn tự động.
- **Nút bấm kích thước lớn:** Tối thiểu `48x48 dp` (khuyến nghị `64x64 dp` trở lên cho các thẻ học), khoảng cách giữa các nút đủ rộng để tránh bấm nhầm.
- **Cử chỉ đơn giản:** Chỉ sử dụng **Chạm (Tap)** và **Kéo-thả (Drag & Drop)**. Không dùng nhấn giữ, chạm đúp hay vuốt phức tạp.
- **Bố cục cố định, dễ đoán:** Nút `Trang chủ (Home)`, nút `Quay lại (Back)` và nút `Nghe lại (Replay Audio)` luôn nằm ở cùng một vị trí trên mọi màn hình.
- **Hình ảnh dịu mắt:** Màu sắc tươi sáng nhưng không chói gắt, tránh hiệu ứng nhấp nháy liên tục gây mỏi mắt hoặc quá tải giác quan.
- **Phản hồi đa giác quan tức thì:** Mọi cú chạm đều có hiệu ứng nhún (bounce animation) và âm thanh nhẹ.

---

### 3.5. Nhóm 5: Góc Phụ Huynh & Cá Nhân Hóa (Parent Zone)

- **Cổng phụ huynh (Parental Gate):** Chặn trẻ tự ý vào phần cài đặt bằng phép tính nhân đơn giản (VD: `6 × 7 = ?`) hoặc nhấn giữ biểu tượng bánh răng 3 giây.
- **Hồ sơ học tập đơn giản:** Cho phép tạo 1–2 hồ sơ (nếu nhà có anh/chị/em), lưu tiến độ độc lập trên máy.
- **Thống kê tiến độ gọn gàng:**
  - Số phút học hôm nay & biểu đồ 7 ngày gần nhất.
  - Danh sách từ vựng bé đã thuộc vs. từ hay nhầm để bố mẹ có thể ôn miệng cùng con ngoài đời.
  - Nghe lại các đoạn ghi âm phát âm của bé.
- **Giới hạn thời gian màn hình (Screen Time Limit):** Phụ huynh đặt giới hạn (VD: 15 hoặc 20 phút/ngày). Hết giờ, nhân vật đồng hành vẫy tay tạm biệt và hẹn bé ngày mai học tiếp để bảo vệ mắt.
- **Chức năng "Tự thêm thẻ học cá nhân" (Killer Feature cho App cá nhân):** *(Giai đoạn 3)*
  - Cho phép bố mẹ chụp ảnh đồ vật thật trong nhà hoặc ảnh thành viên gia đình, gõ từ tiếng Anh và tự thu âm (hoặc dùng TTS) để tạo thẻ học riêng. Trẻ 6 tuổi học cực nhanh khi thấy chính chú chó, chiếc xe đạp hay ảnh bố mẹ mình trong app.

---

## 4. Những Chức Năng NÊN LƯỢC BỎ (Vì Là App Cá Nhân)

Để tiết kiệm 50–70% công sức phát triển và giữ app gọn nhẹ, nên **bỏ hoàn toàn** các thành phần sau:

- ❌ Hệ thống đăng ký / đăng nhập tài khoản (Email, OTP, Google/Apple Login).
- ❌ Máy chủ Cloud, cơ sở dữ liệu trực tuyến, đồng bộ đa thiết bị thời gian thực.
- ❌ Cổng thanh toán, gói cước, quảng cáo, mã giới thiệu.
- ❌ Bảng xếp hạng (Leaderboard), kết bạn, tính năng mạng xã hội.
- ❌ Thông báo đẩy (Push Notification) từ server (nếu cần chỉ dùng nhắc nhở local đơn giản).
- ❌ Hệ thống "mất tim / hết lượt chơi" gây áp lực và gián đoạn việc học.

---

## 5. Đề Xuất Công Nghệ & Kiến Trúc (Chi Phí 0đ — Offline-First)

| Thành phần | Công nghệ gợi ý | Lý do phù hợp cho App cá nhân |
| :--- | :--- | :--- |
| **Framework Mobile** | **Flutter** hoặc **React Native (Expo)** | Viết 1 lần chạy cả Android & iOS (đặc biệt mượt trên máy tính bảng), nhiều thư viện hoạt ảnh & âm thanh sẵn có. |
| **Lưu trữ dữ liệu** | **JSON nội bộ + SQLite / Hive / SharedPreferences** | 100% Offline, không cần backend, tốc độ phản hồi tức thì, không tốn phí hosting. |
| **Giọng đọc chuẩn (Audio)** | Tạo sẵn file `.mp3` bằng **Edge-TTS** / Google Cloud TTS (free tier) hoặc tải audio bản xứ | Chất lượng phát âm tự nhiên hơn TTS mặc định trên máy, chạy offline hoàn toàn và ổn định. |
| **Nhận diện giọng nói** | Thư viện On-device (`speech_to_text`) | Miễn phí, xử lý trực tiếp trên điện thoại, đảm bảo quyền riêng tư giọng nói của trẻ. |
| **Hình ảnh & Hiệu ứng** | Ảnh vector SVG / PNG minh họa tạo sẵn + Lottie animations + SFX miễn phí (Kenney, Freesound) | Dung lượng nhẹ, sắc nét trên mọi kích thước màn hình. |
| **Cấu trúc nội dung** | Thiết kế theo **Data-driven (JSON/YAML)** | Muốn thêm chủ đề mới chỉ cần thêm dữ liệu JSON + ảnh + audio mà không cần sửa code giao diện. |

---

## 6. Lộ Trình Phát Triển Đề Xuất (3 Giai Đoạn)

```mermaid
flowchart LR
    P1["Giai đoạn 1: MVP\n(2-3 tuần)\n- 5-10 chủ đề cơ bản\n- Flashcard Nghe/Nhìn\n- 3 Mini-games\n- Sao & Sticker\n- 100% Offline"] --> P2["Giai đoạn 2: Hoàn thiện\n(2-4 tuần)\n- Phonics & Ghép âm CVC\n- Tập tô chữ (Tracing)\n- Ôn tập từ sai (SRS)\n- Bài hát/Truyện ngắn\n- Góc Phụ huynh & Hẹn giờ"]
    P2 --> P3["Giai đoạn 3: Cá nhân hóa\n(Tùy chọn mở rộng)\n- Tự chụp ảnh tạo thẻ học\n- Mở rộng 20-25 chủ đề\n- Hội thoại mini theo ngữ cảnh\n- Chấm phát âm nâng cao"]
```

### Chi tiết từng giai đoạn:
- **Giai đoạn 1 (MVP — Cho bé dùng thử sớm nhất):**
  - Màn hình chính dạng bản đồ với 5–10 chủ đề đầu tiên (Màu sắc, Số đếm, Động vật, Gia đình, Hoa quả...).
  - Học Flashcard (nghe tốc độ thường & chậm).
  - 3 dạng trò chơi: *Nghe chọn hình*, *Ghép cặp*, *Nghe & Thu âm phát lại giọng bé*.
  - Thưởng sao + mở khóa Sticker đơn giản.
- **Giai đoạn 2 (Củng cố nền tảng đọc-viết & kiểm soát):**
  - Bổ sung module **Alphabet & Phonics** + trò chơi **Tập tô chữ cái** + **Ghép chữ thành từ**.
  - Bổ sung **Bài hát Karaoke / Truyện tranh ngắn** có chữ tô sáng theo giọng đọc.
  - Thêm cơ chế **Ôn tập từ hay sai** và **Góc Phụ huynh** (xem tiến độ, giới hạn thời gian chơi).
- **Giai đoạn 3 (Cá nhân hóa sâu):**
  - Tính năng phụ huynh tự tạo bộ thẻ học bằng ảnh thật trong nhà.
  - Mở rộng lên 20–25 chủ đề + mẫu câu giao tiếp ngắn.
  - Tích hợp nhận diện giọng nói (STT) đánh giá phản xạ nói câu ngắn.

---

## 7. Checklist Tóm Tắt Trước Khi Bắt Đầu Code

- [ ] Chốt nền tảng ưu tiên (Android / iOS / Máy tính bảng) và công nghệ (Flutter hay React Native).
- [ ] Chốt danh sách **5–8 chủ đề đầu tiên** cho bản MVP (mỗi chủ đề 6–8 từ).
- [ ] Chọn phong cách đồ họa thống nhất (hoạt hình 2D dễ thương, nét to, nền sáng) và 1 nhân vật đồng hành (Mascot).
- [ ] Chuẩn bị quy trình sinh audio giọng bản xứ (Anh-Mỹ hoặc Anh-Anh thống nhất từ đầu).
- [ ] Thiết kế cấu trúc file dữ liệu JSON chuẩn để dễ bổ sung bài học mới theo tốc độ học thực tế của bé.
