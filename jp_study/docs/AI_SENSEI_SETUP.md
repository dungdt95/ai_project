# AI Sensei — hướng dẫn cài đặt và sử dụng

Tài liệu cho người dùng cuối của JP Study. AI Sensei là trợ lý trò chuyện ôn tập dùng Gemini của Google. Bạn tự lấy một **API key miễn phí** rồi dán vào app. Nếu không dùng AI, Bot đố offline vẫn hoạt động đầy đủ (không cần mạng, không cần key).

Các chế độ cần AI Sensei: **Hỏi Sensei** (từ màn ngữ pháp, kết quả thi, Sổ lỗi sai), **Hỏi tự do**, **Sentence Coach** (đặt câu và được chấm), **Kaiwa nhập vai** (hội thoại theo tình huống). Chế độ **Đố nhanh Sổ lỗi sai** (Bot đố offline) không cần AI.

Mọi luồng Học, Ôn tập, Quiz, Thi thử và trò chơi vẫn chạy 100% offline. Chỉ khi bạn gửi tin trong khung chat AI thì app mới kết nối mạng.

## 1. Lấy API key ở Google AI Studio

1. Mở trình duyệt trên điện thoại hoặc máy tính, vào **https://aistudio.google.com/apikey**.
2. Đăng nhập bằng tài khoản Google cá nhân của bạn (không cần thẻ tín dụng cho gói miễn phí).
3. Nếu có hộp thoại điều khoản, đọc và đồng ý.
4. Bấm **Create API key** (Tạo khoá API). Nếu được hỏi chọn dự án, chọn một dự án có sẵn hoặc để Google tạo dự án mới.
5. Khi khoá hiện ra (một chuỗi dài, thường bắt đầu bằng `AIza`), bấm biểu tượng sao chép để chép khoá.
6. Giữ khoá bí mật như mật khẩu: không đăng lên mạng xã hội, không gửi cho người khác. Nếu nghi ngờ lộ khoá, quay lại trang trên để xoá khoá đó và tạo khoá mới.

## 2. Dán key vào app

1. Trong JP Study, vào **Cài đặt → AI Sensei**.
2. Dán khoá vào ô **Dán API key** (ký tự được ẩn khi gõ), bấm **Lưu key**.
3. App chỉ hiển thị 4 ký tự cuối của khoá đã lưu (ví dụ `••••abcd`) để bạn nhận ra.
4. Bấm **Kiểm tra kết nối**: app gửi một yêu cầu rất ngắn để xác nhận khoá dùng được. Báo thành công là xong.
5. Muốn bỏ khoá khỏi máy: bấm **Xoá key**.

## 3. Chọn model

Cũng trong **Cài đặt → AI Sensei**, mục **Model**:

| Lựa chọn | Dùng khi |
| :--- | :--- |
| `gemini-3.8-flash` (mặc định) | Dùng hằng ngày, cân bằng giữa chất lượng và tốc độ, có gói miễn phí |
| `gemini-3.5-flash-lite` | Cần trả lời nhanh hơn, nhẹ hơn; có gói miễn phí |
| Tuỳ chỉnh | Nhập ID model khác (chỉ gồm chữ, số, `.`, `-`, `_`) khi Google ra model mới |

Lưu ý: model `gemini-2.5-flash` **ngừng hoạt động từ 01/12/2026**. Nếu bạn từng nhập ID này ở mục Tuỳ chỉnh, hãy đổi sang model mặc định. Khi model không còn tồn tại, app báo "Model … không tồn tại hoặc đã ngừng — đổi model trong Cài đặt".

## 4. Hạn mức miễn phí và lỗi 429

- Gói miễn phí của Gemini có **giới hạn số yêu cầu mỗi phút và mỗi ngày**, và giới hạn này do Google quyết định, có thể thay đổi theo thời gian và theo model. Xem con số hiện hành tại trang giới hạn (rate limits) trong tài liệu Gemini API của Google.
- Với một người học cá nhân, mức này thường đủ cho nhiều lượt hỏi đáp mỗi ngày. Nếu bạn gửi tin dồn dập hoặc dùng hết hạn mức trong ngày, Google trả lỗi **429**, app hiện: "Đã hết hạn mức miễn phí tạm thời, thử lại sau ít phút."
- Cách xử lý: chờ vài phút rồi bấm **Thử lại**; nếu đã hết hạn mức ngày thì chờ sang ngày hôm sau, hoặc đổi sang model khác (mỗi model có hạn mức riêng). Trong lúc chờ có thể dùng Bot đố offline.

## 5. Quyền riêng tư

**Dữ liệu được gửi tới Google khi bạn dùng chat AI** (mỗi lần gửi tin):

- Nội dung câu bạn gõ và tối đa 12 tin gần nhất của cuộc trò chuyện đang mở.
- Cấp JLPT của bạn (cấp cao nhất trong các gói đang bật, mặc định N5).
- Mục bạn đang hỏi/luyện: mẫu ngữ pháp hoặc câu hỏi (đề bài, các lựa chọn, đáp án đúng, đáp án bạn đã chọn, giải thích), từ hoặc mẫu đang luyện ở Sentence Coach, hoặc tên và mục tiêu của tình huống Kaiwa.
- Nếu công tắc **Gửi ngữ cảnh học** đang bật: tối đa 10 từ/mẫu bạn hay quên nhất (chỉ chữ, nghĩa và số lần quên) và tối đa 5 lỗi sai gần đây (chỉ dạng chữ).
- Mỗi đoạn văn bản bị cắt tối đa 300 ký tự và toàn bộ ngữ cảnh tối đa 4.000 ký tự.

**Không bao giờ gửi:** API key (trừ việc nó nằm trong header xác thực của chính yêu cầu tới Google), mã nội bộ của mục học, tên hoặc đường dẫn file, email Google Drive, **ghi chú cá nhân trong Sổ tay** (trừ khi bạn tự gõ hoặc dán nội dung đó vào khung chat), tiến độ ôn tập chi tiết, điểm thi.

**Công tắc tắt:** **Cài đặt → AI Sensei → Gửi ngữ cảnh học**. Khi tắt, chỉ gửi mục bạn chủ động hỏi/luyện và câu bạn gõ. Chế độ Đố nhanh Sổ lỗi sai (offline) không gửi gì ra ngoài.

**Gói miễn phí và việc Google dùng dữ liệu:** theo điều khoản của Google, dữ liệu gửi qua gói miễn phí của Gemini API **có thể được Google dùng để cải thiện sản phẩm**, và có thể được người đánh giá của Google xem. Vì vậy đừng gõ thông tin nhạy cảm (mật khẩu, số thẻ, giấy tờ tuỳ thân, thông tin người khác) vào khung chat. Nếu bạn muốn dữ liệu không dùng để cải thiện sản phẩm, hãy tìm hiểu điều khoản của gói trả phí trên trang của Google. Điều khoản có thể thay đổi nên hãy đọc bản hiện hành của Google.

**Nơi lưu API key:** chỉ trong kho an toàn của Android (Keystore, mã hoá trên máy). Key:

- không nằm trong file sao lưu `.jpbackup`, không được tải lên Google Drive cùng bản sao lưu;
- bị loại khỏi Android Auto Backup;
- vì vậy khi **đổi máy hoặc khôi phục từ bản sao lưu, bạn phải nhập lại API key**.

**Lịch sử chat** được lưu trong dữ liệu học của máy (có trong file sao lưu) để bạn xem lại. Xoá một cuộc trò chuyện trong danh sách, hoặc xoá tất cả bằng **Cài đặt → AI Sensei → Xoá toàn bộ lịch sử chat**. Lưu ý: xoá ở app không xoá dữ liệu mà Google đã nhận.

## 6. Xử lý sự cố

| Thông báo trong app | Nguyên nhân thường gặp | Cách xử lý |
| :--- | :--- | :--- |
| Chưa có API key (thẻ hướng dẫn) | Chưa nhập khoá, hoặc vừa đổi máy | Bấm **Nhập API key** và làm theo mục 1–2. Muốn ôn ngay: **Dùng Bot đố offline** |
| API key không hợp lệ hoặc chưa bật Gemini API | Dán thiếu/thừa ký tự, khoá đã bị xoá, hoặc dự án chưa bật Gemini API | Tạo khoá mới ở aistudio.google.com/apikey, dán lại, bấm **Kiểm tra kết nối** |
| Model "…" không tồn tại hoặc đã ngừng | Gõ sai ID model, hoặc model đã ngừng (như `gemini-2.5-flash`) | Chọn lại `gemini-3.8-flash` ở **Cài đặt → AI Sensei** |
| Đã hết hạn mức miễn phí tạm thời (429) | Gửi quá nhiều trong thời gian ngắn hoặc hết hạn mức ngày | Chờ vài phút rồi **Thử lại**; hết hạn mức ngày thì đợi hôm sau hoặc đổi model |
| Máy chủ Gemini đang lỗi hoặc quá tải (HTTP 503) | Model đang quá tải ("high demand"), rất hay gặp với `gemini-3.8-flash` ở gói miễn phí | App **tự chuyển** sang `gemini-3.5-flash-lite` cho lượt đó và ghi chú lại; nếu cả hai đều bận thì chờ vài phút rồi **Thử lại** |
| Quá 30 giây không nhận được phản hồi | Mạng chậm hoặc máy chủ treo | Kiểm tra mạng rồi **Thử lại** |
| Không kết nối được tới Sensei | Mất mạng, VPN hoặc DNS riêng (Private DNS) chặn `generativelanguage.googleapis.com` | Kiểm tra mạng/VPN/DNS rồi **Thử lại**; hoặc bấm **Chuyển Bot đố offline** |
| Yêu cầu bị từ chối (400) | Model không hỗ trợ yêu cầu, hoặc ngữ cảnh gửi đi không được chấp nhận | Thử đổi model, hoặc tắt **Gửi ngữ cảnh học** rồi thử lại |
| Sensei không trả lời được câu này | Bộ lọc an toàn của model chặn câu hỏi/câu trả lời | Diễn đạt lại câu hỏi |
| Sensei trả về dữ liệu không đọc được | Phản hồi rỗng hoặc sai định dạng | Bấm **Thử lại** |
| "(chưa hoàn tất)" dưới tin trả lời | Bạn bấm Dừng, mất mạng giữa chừng, hoặc câu trả lời bị cắt vì quá dài | Bấm **Thử lại**, hoặc nhắn "Tiếp tục" |

Mẹo khác:

- Nút loa trên tin nhắn của Sensei đọc phần tiếng Nhật bằng giọng của máy. Nếu không thấy nút loa, máy chưa có giọng tiếng Nhật: cài **Dữ liệu giọng nói tiếng Nhật** trong cài đặt Chuyển văn bản thành giọng nói (Text-to-speech) của Android.
- Furigana lạ hoặc sai là do AI trả lời; app chỉ hiển thị chứ không thực thi nội dung đó. Hãy coi các giải thích của AI là tham khảo và đối chiếu với bài học khi nghi ngờ.
- Sentence Coach cần có thẻ từ vựng hoặc ngữ pháp trong Ôn tập; chưa có thì hãy học vài mục trước.
