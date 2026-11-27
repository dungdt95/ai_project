# KHẢO SÁT & KẾ HOẠCH TRIỂN KHAI BOT CHAT TRỢ GIÚP ÔN TẬP TIẾNG NHẬT (FLUTTER ANDROID)

**Ngày lập:** 27/11/2026  
**Bối cảnh hệ thống:** App học tiếng Nhật cá nhân trên Android (Flutter + Dual SQLite `content.db` / `progress.db` + `.jpack` trên Google Drive, không có Backend Server riêng).

---

## 1. BOT CHAT ÔN TẬP NÊN LÀM ĐƯỢC GÌ? (5 KỊCH BẢN THỰC CHIẾN NHẤT)

Thay vì làm một ô chat chung chung như ChatGPT rời rạc, sức mạnh lớn nhất của Bot trong app của bạn là **biết rõ bạn đang học bài nào, hay sai câu nào trong `progress.db`**:

| # | Chế độ Bot | Cách hoạt động thực tế trong App | Giá trị học tập |
| :-: | :--- | :--- | :--- |
| **1** | **Hỏi Sensei theo ngữ cảnh** *(1 chạm từ bài học/đề thi)* | Đang xem 1 mẫu ngữ pháp khó hiểu hoặc vừa làm sai 1 câu đề thi → bấm nút **"Hỏi Sensei"**. App tự đính kèm câu hỏi, đáp án đúng & giải thích gốc gửi cho Bot để bạn hỏi tiếp *"Tại sao không dùng に ở đây?"*. | Giải tỏa ngay điểm tắc, không bao giờ bị "đứng hình" khi tự học một mình. |
| **2** | **Luyện đặt câu & Chấm sửa (Sentence Coach)** | Bot bốc 1 từ vựng hoặc mẫu ngữ pháp bạn đang đến hạn FSRS → yêu cầu bạn tự đặt 1 câu tiếng Nhật → Bot chấm đúng/sai, sửa lỗi trợ từ/chia thể và gợi ý cách nói tự nhiên hơn. | Nâng từ *nhận diện thụ động* lên *sử dụng chủ động* (nhớ lâu gấp 3 lần). |
| **3** | **Hội thoại nhập vai (Kaiwa Roleplay)** | Chọn tình huống (*Gọi món quán ăn N5, Xin nghỉ phép công ty N4, Hỏi đường*) → Bot đóng vai người Nhật, **khóa từ vựng/ngữ pháp trong phạm vi N5–N4**, phản hồi kèm Furigana `{Kanji|kana}` và sửa nhẹ câu của bạn. | Luyện phản xạ giao tiếp thực tế cực kỳ hứng thú, đỡ nhàm chán. |
| **4** | **Đố nhanh theo Ngân hàng lỗi sai** | Bot đọc trực tiếp bảng `mistake_bank` và các thẻ `lapses >= 2` trong `progress.db` để hỏi đố qua lại từng câu ngắn kiểu trò chuyện. | Ôn tập lại đúng điểm yếu mà cảm giác nhẹ nhàng như đang chat. |
| **5** | **Phân biệt nhanh sắc thái** | Gõ tự do: *"Phân biệt giúp mình ように và ために"* → Bot lập bảng so sánh ngắn gọn kèm ví dụ dùng đúng từ vựng N4 bạn đã học. | Tiện lợi hơn hẳn việc thoát app lên Google tìm kiếm. |

---

## 2. SO SÁNH 3 KIẾN TRÚC TRIỂN KHAI & ĐIỀU KIỆN BẮT BUỘC

Vì app của bạn là **app cá nhân không dùng Backend Server**, có 3 phương án triển khai thực tế trên Android:

| Tiêu chí | Phương án 1: Cloud LLM API trực tiếp (BYOK) *(Khuyến nghị #1)* | Phương án 2: On-Device LLM (Chạy 100% Offline trên Android) | Phương án 3: Hybrid (Offline Drill + Online AI BYOK) *(Tối ưu nhất)* |
| :--- | :--- | :--- | :--- |
| **Công nghệ lõi** | Gọi **Gemini API** (`gemini-2.5-flash`) trực tiếp từ Flutter qua REST/Dio. Người dùng tự nhập API Key cá nhân (BYOK). | **MediaPipe LLM Inference / LiteRT-LM** (`flutter_gemma`) chạy model lượng tử hóa **Gemma 3 (1B–2B int4)** hoặc **Qwen (0.5B–1.5B)** cục bộ. | Khi **Offline**: Bot kịch bản lấy câu hỏi từ `content.db` / `mistake_bank`.<br>Khi **Online**: Tự bật **AI Sensei (Gemini BYOK)**. |
| **Điều kiện mạng** | Cần Internet **chỉ lúc chat** (học/ôn/thi bình thường vẫn 100% offline). | **100% Offline** (chỉ cần mạng 1 lần tải model). | Học & đố nhanh **Offline**, giải thích sâu & Kaiwa **Online**. |
| **Điều kiện thiết bị Android** | **Mọi máy Android** (RAM 3–4GB chạy mượt, không nóng máy, không tốn pin). | Yêu cầu máy khá mạnh: **ARM64, RAM $\ge$ 8GB** (khuyến nghị 12GB), bộ nhớ trống **1.5 – 3 GB** cho file model `.task`. | Mọi máy Android (chỉ tải thêm model offline nếu máy đủ mạnh). |
| **Chất lượng Nhật – Việt** | **Xuất sắc (9.5/10).** Giải thích ngữ pháp tinh tế, tiếng Việt tự nhiên, chấm câu chuẩn xác, rất ít ảo giác. | **Trung bình (6/10).** Model 1B–2B hay bị nhầm sắc thái ngữ pháp sâu hoặc dịch Việt–Nhật hơi gượng. | **Xuất sắc (9.5/10)** khi online + luôn dùng được khi offline. |
| **Chi phí vận hành** | **0đ** (Free Tier của Google AI Studio rất rộng rãi cho 1 cá nhân dùng hằng ngày). | **0đ trọn đời.** | **0đ.** |
| **Độ khó & Thời gian code** | **Dễ (3 – 5 ngày).** | **Trung bình – Khó (1 – 2 tuần)** do phải quản lý RAM/OOM, GPU delegate và tải file model lớn. | **Vừa phải (5 – 7 ngày).** |

### Khuyến nghị thực tế cho bạn
- **Bắt đầu ngay với Phương án 1 (hoặc Phương án 3 Hybrid):** Dùng **Gemini API Free Tier (BYOK)** gọi thẳng từ Flutter. Đây là lựa chọn duy nhất đạt chất lượng giáo viên tiếng Nhật thực thụ mà **0đ chi phí, không cần dựng Server, và chạy mượt trên mọi máy Android**.
- *(Chỉ cân nhắc thêm Phương án 2 On-Device LLM về sau nếu điện thoại Android của bạn có RAM 12GB+ và bạn thực sự cần chat AI trên máy bay/nơi không có 4G).*

---

## 3. ĐIỀU KIỆN CẦN CHUẨN BỊ TRƯỚC KHI TRIỂN KHAI

### 3.1. Điều kiện cho Phương án Cloud LLM BYOK (Khuyến nghị)
1. **API Key cá nhân miễn phí:** Lấy tại [Google AI Studio](https://aistudio.google.com/) (chỉ cần tài khoản Google cá nhân, không cần thẻ tín dụng cho Free Tier).
2. **Lưu trữ Key an toàn trên máy:** Dùng package `flutter_secure_storage` (mã hóa bằng Android Keystore) để bạn dán API Key 1 lần trong mục **Cài đặt** của app — **tuyệt đối không hardcode API Key trong mã nguồn**.
3. **Thư viện Flutter bổ sung:**
   - `dio` (đã có trong kế hoạch, dùng gọi Streaming SSE của Gemini API để chữ chạy mượt từng từ).
   - `flutter_secure_storage` (lưu API Key an toàn).
   - `flutter_markdown` (hiển thị bảng so sánh, in đậm, danh sách đẹp mắt trong bong bóng chat).
   - *(Tùy chọn)* `speech_to_text` + `flutter_tts` nếu muốn nói tiếng Nhật bằng micro và nghe Bot đọc lại trong chế độ Kaiwa!

### 3.2. Điều kiện nếu bạn muốn thử thêm On-Device LLM (Offline 100%)
1. Điện thoại Android 64-bit (`arm64-v8a`), **RAM tối thiểu 8GB**, trống tối thiểu **2GB bộ nhớ**.
2. File model định dạng `.task` (VD: `gemma3-1b-it-int4.task` nặng ~600MB–1.2GB) **không đóng vào file `.apk`** mà tải từ Google Drive/Hugging Face vào thư mục `app_documents/models/` (tận dụng lại luôn bộ tải streaming của app!).
3. Tích hợp package `flutter_gemma` (bọc MediaPipe `com.google.mediapipe:tasks-genai`).

---

## 4. KIẾN TRÚC KỸ THUẬT: LÀM SAO ĐỂ BOT "HIỂU BÀI HỌC CỦA BẠN"?

### 4.1. Sơ đồ luồng Local Context Injection (Mini-RAG cục bộ)
Thay vì gửi câu hỏi trống rỗng lên AI, app sẽ **tự động bơm ngữ cảnh ngắn gọn (~300 tokens)** từ `content.db` và `progress.db` vào `System Prompt`:

```mermaid
flowchart LR
    U["Người dùng bấm 'Hỏi Sensei'<br/>hoặc mở Chat Ôn tập"] --> CTX["Context Builder (Dart)<br/>Đọc nhanh SQLite cục bộ"]
    CDB[("content.db<br/>(Bài đang học, Ngữ pháp, Câu sai)")] --> CTX
    PDB[("progress.db<br/>(Trình độ N5/N4, Top 10 từ hay quên)")] --> CTX
    CTX -->|"System Prompt + 10 tin nhắn gần nhất"| API["Gemini API (Streaming SSE)<br/>(Hoặc Offline Drill Engine khi mất mạng)"]
    API -->|"Token Stream + Cú pháp {Kanji|kana}"| UI["Chat UI (Flutter)<br/>Render Furigana + Nút Loa + Lưu sổ tay"]
    UI --> PDB
```

### 4.2. Mẫu `System Prompt` chuẩn cho AI Sensei
```text
Bạn là gia sư tiếng Nhật thân thiện (AI Sensei) cho người học Việt Nam.
- Trình độ hiện tại của học viên: {{jlpt_level}} (chỉ dùng từ vựng và ngữ pháp trong phạm vi {{jlpt_level}} trở xuống khi đặt ví dụ hoặc hội thoại).
- Giải thích ngắn gọn, dễ hiểu bằng tiếng Việt, luôn có so sánh ❌ Sai / ✅ Đúng khi sửa lỗi.
- QUAN TRỌNG: Mọi từ có chữ Hán trong câu tiếng Nhật phải viết kèm Furigana theo đúng định dạng {Kanji|kana}, ví dụ: {日本語|にほんご}を{勉強|べんきょう}します.
- Ngữ cảnh bài học hiện tại (nếu có): {{attached_context_json}}
```
> **Điểm cực hay:** Nhờ ép Bot trả về định dạng `{Kanji|kana}`, bạn có thể **tái sử dụng ngay Widget hiển thị Furigana sẵn có của app** trong bong bóng chat (bật/tắt Furigana, chạm vào từ để tra từ điển offline!).

### 4.3. Lưu trữ lịch sử Chat trong `progress.db`
Thêm 2 bảng nhẹ vào `progress.db` (để xem lại lịch sử hỏi đáp khi offline và tự động nằm trong file Backup lên Google Drive):
- `chat_sessions`: `id (PK)`, `mode` (`sensei` / `sentence_coach` / `kaiwa` / `mistake_drill`), `context_uid` (nullable — gắn với `grammar_uid` hoặc `question_uid`), `title`, `created_at`, `updated_at`.
- `chat_messages`: `id (PK)`, `session_id (FK)`, `role` (`user` / `assistant`), `content`, `created_at`.

---

## 5. LỘ TRÌNH TRIỂN KHAI CHI TIẾT (4 BƯỚC – KHOẢNG 1 TUẦN)

| Bước | Công việc cụ thể | Thời gian |
| :---: | :--- | :---: |
| **Bước 1** | **Cài đặt API Key & Chat UI cơ bản:** Tạo màn hình nhập Gemini API Key (lưu `flutter_secure_storage`), kết nối endpoint `streamGenerateContent` (Gemini 2.5 Flash) qua `dio` để chữ hiện mượt theo thời gian thực, lưu lịch sử vào `progress.db`. | 1.5 ngày |
| **Bước 2** | **Tích hợp nút "Hỏi Sensei" theo ngữ cảnh:** Đặt 1 nút nhỏ ở màn hình *Chi tiết Ngữ pháp* và *Xem lại câu sai Đề thi JLPT*. Khi bấm → tự tạo session mới kèm `attached_context` của đúng mẫu ngữ pháp/câu hỏi đó. | 1.5 ngày |
| **Bước 3** | **Xây dựng 2 chế độ Ôn tập chủ động:**<br>• **Sentence Coach:** Tự bốc 1 thẻ FSRS đến hạn → chấm câu bạn đặt.<br>• **Kaiwa Roleplay:** 6–8 kịch bản tình huống N5–N4 có sẵn + nút bật/tắt Furigana & đọc audio câu trả lời của Bot. | 2 ngày |
| **Bước 4** | **Chế độ dự phòng Offline (Hybrid):** Khi thiết bị mất mạng, tự chuyển sang **Offline Mistake Drill Bot** (lấy câu hỏi từ `mistake_bank` và `mini_drills` để hỏi đáp theo dạng chat, không báo lỗi trắng trang). | 1 ngày |

---

## 6. MẸO TỐI ƯU CHI PHÍ & TRÁNH HẾT QUOTA FREE TIER
1. **Cắt ngữ cảnh hội thoại (Sliding Window):** Chỉ gửi **10–12 tin nhắn gần nhất** của phiên chat lên API thay vì gửi cả lịch sử dài hàng trăm câu → tiết kiệm 70% token và phản hồi nhanh hơn.
2. **Dùng model tốc độ cao:** Ưu tiên `gemini-2.5-flash` (rất nhanh, thông minh vượt trội cho tiếng Nhật N5–N1, hạn mức miễn phí thoải mái cho hàng trăm lượt hỏi đáp mỗi ngày của 1 cá nhân).
3. **Cache câu hỏi mẫu:** Lưu lại các câu giải thích hay vào `personal_notes` hoặc giữ trong `chat_messages` của `progress.db` để lần sau mở lại xem hoàn toàn offline không cần hỏi lại AI.
