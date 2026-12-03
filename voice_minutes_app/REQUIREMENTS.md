# Phân Tích Yêu Cầu — AI Voice Minutes & Live Translator

Ứng dụng mobile (Flutter — Android & iOS) phục vụ nhu cầu công việc và giao tiếp hàng ngày: **ghi âm cuộc họp đa ngôn ngữ, tóm tắt tự động bằng tiếng Việt, và nghe dịch hội thoại trực tiếp**.

---

## 1. Bối cảnh & Bài toán thực tế

1. **Họp và trao đổi công việc hay bị trôi thông tin:** Sau cuộc họp dài 30–90 phút với đồng nghiệp, khách hàng hoặc đối tác, rất khó nhớ hết các quyết định đã chốt, ai nhận việc gì và deadline cụ thể.
2. **Cuộc họp đa ngôn ngữ (Việt – Nhật – Anh):** Thực tế công việc (đặc biệt mảng IT / đối tác Nhật) thường xuyên họp pha trộn 3 ngôn ngữ: nói tiếng Việt xen thuật ngữ tiếng Anh, hoặc họp với khách hàng Nhật nói tiếng Nhật xen từ mượn Katakana / tiếng Anh kỹ thuật.
3. **Giao tiếp trực tiếp gặp rào cản ngôn ngữ:** Khi trao đổi 1-1 với đồng nghiệp/khách hàng Nhật hoặc đối tác nói tiếng Anh, hoặc nghe họp online / thuyết trình tiếng Nhật–Anh cần nghe dịch nhanh sang tiếng Việt ngay tại chỗ.

---

## 2. Yêu cầu chức năng (Functional Requirements)

### Nhóm A — Ghi âm & Tóm tắt Cuộc họp Đa ngôn ngữ
- **FR-A1. Ghi âm bền bỉ (Background Recording):**
  - Bấm 1 nút để bắt đầu ghi âm (hiển thị sóng âm, thời lượng).
  - Hỗ trợ **chạy nền khi tắt màn hình hoặc chuyển sang app khác** (Android Foreground Service / iOS Background Audio).
  - Hỗ trợ **đánh dấu mốc quan trọng (Bookmark)** ngay trong lúc đang ghi âm (ví dụ bấm nút "Ghi chú nhanh" tại phút 12:30 để AI chú ý đặc biệt).
  - Hỗ trợ **tạm dừng / tiếp tục** và tự động lưu an toàn vào bộ nhớ máy tránh mất dữ liệu khi hết pin hoặc có cuộc gọi đến.
- **FR-A2. Import file ghi âm có sẵn:**
  - Cho phép chọn file ghi âm từ máy (`.m4a`, `.mp3`, `.wav`) hoặc chia sẻ từ app khác để phân tích & tóm tắt.
- **FR-A3. Nhận diện đa ngôn ngữ (Việt – Nhật – Anh) & Phân tách người nói:**
  - Tối ưu riêng cho bộ 3 ngôn ngữ **Tiếng Việt (`vi`), Tiếng Nhật (`ja`) và Tiếng Anh (`en`)** nói xen kẽ trong cùng một cuộc họp (bao gồm cả tiếng Anh phát âm kiểu Katakana của người Nhật).
  - Phân tách từng lượt nói theo mốc thời gian (`00:01:15`) và người nói (`Người nói 1`, `Người nói 2`...; cho phép đổi tên thật, ví dụ: *Anh Minh*, *Tanaka-san*).
  - Hiển thị **Transcript song ngữ**: câu nói ngôn ngữ gốc (tùy chọn bật **Furigana/Romaji** cho câu tiếng Nhật) + bản dịch tiếng Việt ngay bên dưới.
- **FR-A4. Tóm tắt chuẩn bằng tiếng Việt (Structured Vietnamese Summary):**
  - Dù cuộc họp nói tiếng Nhật, tiếng Anh hay pha trộn cả 3 ngôn ngữ Việt–Nhật–Anh, bản tóm tắt đầu ra **luôn viết bằng tiếng Việt tự nhiên, sát ngữ cảnh công sở** (chú thích rõ sắc thái/ẩn ý nếu có kính ngữ hoặc cách nói giảm nói tránh kiểu Nhật), chia cấu trúc chuẩn:
    1. **Tóm tắt nhanh** (3–5 câu nắm toàn bộ bối cảnh).
    2. **Nội dung thảo luận chính** (gom theo từng chủ đề).
    3. **Quyết định đã chốt** (Decisions).
    4. **Đầu việc cần làm (Action Items):** Ai phụ trách – Nội dung việc – Thời hạn (nếu có).
    5. **Vấn đề còn bỏ ngỏ / Cần làm rõ thêm.**
- **FR-A5. Nghe lại đồng bộ & Hỏi đáp trên cuộc họp:**
  - Bấm vào bất kỳ câu nào trong transcript để phát đúng đoạn audio tại giây đó.
  - Khung **Hỏi AI về cuộc họp này** (ví dụ: *"Khách hàng chốt ngân sách bao nhiêu?"*, *"Liệt kê các yêu cầu kỹ thuật bên Nhật vừa đề cập"*).

### Nhóm B — Nghe dịch Hội thoại Trực tiếp (Live Translator: Việt – Nhật – Anh)
- **FR-B1. Chế độ Hội thoại 2 chiều (Conversation Mode):**
  - Tập trung 3 cặp ngôn ngữ chính: **`Việt ↔ Nhật`**, **`Việt ↔ Anh`**, và **`Nhật ↔ Anh`** (kèm chế độ tự động nhận diện trong 3 ngôn ngữ này).
  - Khi dịch sang **tiếng Nhật**, cho phép chọn nhanh mức độ lịch sự (**Lịch sự công sở / Keigo** hoặc **Thân mật**).
  - Hỗ trợ chế độ bấm giữ nói / tự động phát hiện nhịp nghỉ giọng nói (VAD).
  - Hiển thị chữ gốc + bản dịch rõ ràng (tùy chọn bật Furigana cho tiếng Nhật, chế độ lật nửa màn hình cho người đối diện đọc) và tùy chọn **đọc to bản dịch (TTS)**.
- **FR-B2. Chế độ Nghe dịch liên tục (Live Subtitle / Listening Mode):**
  - Đặt điện thoại trên bàn khi nghe họp online với khách hàng Nhật/Anh phát loa ngoài hoặc nghe thuyết trình.
  - Liên tục ghi nhận theo từng câu/nhịp nghỉ và hiển thị **phụ đề song ngữ theo thời gian thực** (Nhật/Anh gốc + tiếng Việt).
  - Sau khi kết thúc phiên nghe dịch, bấm 1 nút **"Lưu & Tóm tắt tiếng Việt"** để chuyển toàn bộ phiên dịch thành một biên bản cuộc họp hoàn chỉnh lưu trong thư viện.

### Nhóm C — Quản lý, Tìm kiếm & Chia sẻ
- **FR-C1. Thư viện cuộc họp & Phân loại:**
  - Gắn thẻ thư mục/nhãn (Công việc, Đối tác, Gia đình, Cá nhân), đánh dấu sao yêu thích.
  - Tìm kiếm toàn văn (Full-text search) theo tiêu đề, nội dung tóm tắt hoặc từ khóa bên trong transcript.
- **FR-C2. Xuất biên bản & Nhắc việc:**
  - Copy nhanh hoặc chia sẻ biên bản tiếng Việt (Markdown / Text) qua Zalo, Email, Notion, Slack.
  - Chuyển từng Action Item thành thông báo nhắc việc trên điện thoại.

---

## 3. Yêu cầu phi chức năng (Non-Functional Requirements)

| Tiêu chí | Yêu cầu cụ thể |
| :--- | :--- |
| **Độ trễ nghe dịch** | Chế độ nghe dịch trực tiếp phản hồi trong khoảng **1–3 giây** sau mỗi câu nói (MVP) và hướng tới **< 1 giây** với Live Streaming API (Phase 2). |
| **Độ tin cậy ghi âm** | Ghi âm liên tục 60–120 phút không bị ngắt bởi hệ điều hành; file audio luôn được lưu cục bộ trước khi gửi lên AI. |
| **Xử lý khi mất mạng** | Vẫn ghi âm và xem lại các bản tóm tắt cũ hoàn toàn **offline**; tự động đẩy lên AI phân tích khi có mạng trở lại. |
| **Dung lượng & Tối ưu chi phí** | Ghi âm định dạng nén AAC/M4A (16kHz, mono, ~32–48 kbps → 1 tiếng chỉ ~15–20 MB), vừa nhẹ máy vừa tối ưu thời gian upload AI. |
| **Quyền riêng tư** | Toàn bộ file ghi âm và biên bản lưu cục bộ trên máy người dùng; API Key không hardcode trong mã nguồn. |
