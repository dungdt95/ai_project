# KẾ HOẠCH M12–M13 — BOT CHAT ÔN TẬP (AI SENSEI + BOT ĐỐ OFFLINE)

**Ngày lập:** 28/11/2026 · **Review:** Claude (Opus) · **Triển khai:** agent Sonnet
**Căn cứ:** `docs/KHAO_SAT_BOT_CHAT_ON_TAP.md` (gọi tắt **KS**) + quyết định của người dùng ngày 28/11/2026.
**Áp dụng cùng:** `DEV_RULES.md` (§8 và **§9 mới**), `DEV_CHECKLIST.md` mục E.

---

## 0. QUYẾT ĐỊNH ĐÃ CHỐT

### 0.1. Người dùng chọn
| Câu hỏi | Lựa chọn |
| :--- | :--- |
| Nhà cung cấp AI | **Gemini**, BYOK (người dùng tự dán API key Google AI Studio) |
| Mất mạng / chưa có key | **Hybrid**: tự chuyển sang Bot đố offline (Sổ lỗi sai + mini_drills + thẻ hay quên) |
| Chế độ đợt đầu | **Cả 4**: Hỏi Sensei theo ngữ cảnh (gồm hỏi tự do / phân biệt sắc thái), Đố nhanh Sổ lỗi sai, Sentence Coach, Kaiwa nhập vai |
| Dữ liệu | **Gửi ngữ cảnh học** lên Gemini; **lưu lịch sử chat** trong `progress.db` (có trong backup), có nút xoá |

### 0.2. Điều chỉnh so với KS (đã kiểm tài liệu Gemini chính thức ngày 28/11/2026)
1. **Model:** KS đề xuất `gemini-2.5-flash` — model này **ngừng ngày 01/12/2026**. Mặc định dùng **`gemini-3.8-flash`** (Stable, có free tier); lựa chọn thứ hai **`gemini-3.5-flash-lite`** (nhanh, rẻ, có free tier); cho phép nhập ID tuỳ ý trong Cài đặt. Không dùng alias `-latest` làm mặc định (bị hoán đổi model).
2. **Endpoint:** `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse`, key gửi bằng header **`x-goog-api-key`** (không đưa vào query để key không lọt vào log URL). Google gắn nhãn API này là "Legacy" nhưng vẫn hỗ trợ, không có ngày tắt; Interactions API mới chưa xác minh đủ định dạng stream → **đặt sau interface `ChatLlmClient`** để đổi sau không ảnh hưởng UI.
3. Body: `systemInstruction {parts:[{text}]}`, `contents [{role: "user"|"model", parts:[{text}]}]`, `generationConfig {maxOutputTokens}`. Không dựa vào `temperature` (bị bỏ qua từ Gemini 3.6 Flash). Chunk: `candidates[0].content.parts[].text`, `finishReason`, `promptFeedback.blockReason`.
4. **Không thêm `dio`**: dùng package `http` sẵn có (`Client.send` + đọc stream). **Thêm duy nhất `flutter_secure_storage`** (lưu API key bằng Android Keystore).
5. **Không thêm `flutter_markdown`**: tự viết renderer nhẹ (đoạn, gạch đầu dòng, **đậm**, dòng ❌/✅) ghép với `RubyText`. Ruby từ AI có thể sai cú pháp → parser **khoan dung** (hiển thị phần hợp lệ, bỏ ngoặc lỗi), không hiện nguyên văn cả tin nhắn.
6. **Không thêm `connectivity_plus`**: phát hiện offline bằng chính lỗi khi gọi (SocketException/timeout/DNS) → đề xuất chuyển Bot đố offline.

### 0.3. Ngoài phạm vi
On-device LLM (KS Phương án 2) · nhập giọng nói (`speech_to_text`) · Interactions API · đồng bộ chat nhiều máy.

---

## 1. KIẾN TRÚC

```text
features/chat/*  (UI: danh sách phiên, màn chat, bong bóng, ô nhập, chọn chế độ)
      │
      ▼
data/chat/chat_controller (Riverpod) ──► ChatRepository (progress.db: chat_sessions/chat_messages)
      │                              └─► ContextBuilder (thuần, đọc content/progress qua repository có sẵn)
      ├─► ChatLlmClient (interface) ──► GeminiClient (http, SSE)        ← DUY NHẤT chỗ dùng mạng
      └─► OfflineDrillBot (thuần, kịch bản) ──► MistakeQuestionResolver / grammar drills / SRS lapses
ApiKeyStore (interface) ──► SecureApiKeyStore (flutter_secure_storage)
```

### 1.1. Dữ liệu — `progress.db` v3 (M12)
```text
chat_sessions  id INT PK AUTO, mode TEXT, context_uid TEXT NULL, title TEXT, created_at INT, updated_at INT
chat_messages  id INT PK AUTO, session_id INT (index), role TEXT, content TEXT, created_at INT,
               status TEXT DEFAULT 'done'   -- done | error | partial (stream bị ngắt)
```
- `mode`: `sensei` | `free` | `mistake_drill` | `sentence_coach` | `kaiwa`. `role`: `user` | `assistant` | `system_note` (ghi chú hệ thống hiển thị, vd "Đã chuyển sang chế độ offline"; **không** gửi lên API).
- Xoá phiên = xoá tin nhắn của phiên trong cùng transaction. "Xoá toàn bộ lịch sử chat" trong Cài đặt.
- Migration v2→v3 chỉ `createTable`; test nâng cấp DB v2 có dữ liệu + khôi phục backup v2.

### 1.2. Khoá `app_settings` mới
`chat_model` (mặc định `gemini-3.8-flash`), `chat_send_context` (`1`), `chat_max_output_tokens` (1024). **API key KHÔNG nằm trong `app_settings`** (vì progress.db vào backup/Drive).

### 1.3. Context Builder (thuần, ~300–600 token)
Đầu vào từ repository có sẵn, đầu ra JSON gọn đưa vào `systemInstruction`:
- `jlpt_level`: cấp cao nhất trong các gói đang bật (mặc định N5).
- `attached`: theo điểm vào — mẫu ngữ pháp (pattern, meaning, usage, compare, 2 ví dụ) / câu hỏi (đề bài, 4 lựa chọn, đáp án đúng, đáp án người dùng chọn, `explanation_vi`) / thẻ Coach (từ/mẫu + nghĩa) / kịch bản Kaiwa.
- `weak_items` (chỉ khi `chat_send_context=1`): tối đa 10 thẻ `lapses` cao nhất + 5 lỗi chưa giải quyết gần nhất (dạng chữ, không gửi uid nội bộ).
- Giới hạn cứng: mỗi chuỗi cắt 300 ký tự, tổng JSON ≤ 4.000 ký tự. Không gửi: API key, tên file, đường dẫn, email Drive, ghi chú cá nhân (`personal_notes`) trừ khi người dùng tự dán vào chat.
- **Cửa sổ trượt:** gửi tối đa 12 tin `user`/`assistant` gần nhất của phiên (bỏ `system_note`, bỏ tin `error`).

### 1.4. System prompt (tiếng Việt, theo KS §4.2, bổ sung)
- Gia sư tiếng Nhật cho người Việt, trình độ `{{jlpt_level}}`, chỉ dùng từ/ngữ pháp ≤ cấp đó khi ví dụ/hội thoại.
- Giải thích ngắn bằng tiếng Việt; sửa lỗi luôn có dòng `❌ …` / `✅ …`.
- Mọi chữ Hán trong câu tiếng Nhật kèm furigana đúng định dạng `{漢字|かな}`; không dùng bảng Markdown, chỉ dùng gạch đầu dòng và **đậm**.
- Câu hỏi ngoài chủ đề tiếng Nhật → trả lời ngắn và hướng về bài học.
- Phần riêng theo chế độ (Coach/Kaiwa/Sensei) — xem M13.
Prompt đặt trong 1 file Dart (`data/chat/prompts.dart`), có test snapshot đảm bảo chứa các ràng buộc trên.

### 1.5. Xử lý lỗi Gemini (thông báo tiếng Việt, lưu tin `status=error`, có nút "Thử lại")
| Tình huống | Hiển thị |
| :--- | :--- |
| Chưa có key | Thẻ hướng dẫn lấy key ở aistudio.google.com + nút "Nhập API key" + nút "Dùng Bot đố offline" |
| 400 `API_KEY_INVALID` / 401 / 403 | "API key không hợp lệ hoặc chưa bật Gemini API" |
| 404 model | "Model … không tồn tại hoặc đã ngừng — đổi model trong Cài đặt" |
| 429 | "Đã hết hạn mức miễn phí tạm thời, thử lại sau ít phút" |
| 5xx / timeout 30 s / mất mạng | "Không kết nối được" + nút "Chuyển Bot đố offline" |
| `promptFeedback.blockReason` / `finishReason=SAFETY` | "Sensei không trả lời được câu này" |
| Stream đứt giữa chừng | giữ phần đã nhận, `status=partial`, nút "Thử lại" |
Nút **Dừng** khi đang stream (huỷ request, giữ phần đã nhận).

---

## 2. MILESTONE

### M12 — Nền tảng chat + Hỏi Sensei + Bot đố offline (P0) · ~4–5 ngày
- **M12.1** `ApiKeyStore` (interface + `SecureApiKeyStore` + bản giả). Màn "AI Sensei" trong Cài đặt: dán key (ẩn ký tự, hiện 4 ký tự cuối), "Kiểm tra kết nối" (gọi 1 request ngắn), xoá key, chọn model (2 model + "Tuỳ chỉnh"), công tắc "Gửi ngữ cảnh học", "Xoá toàn bộ lịch sử chat". Link hướng dẫn mở bằng cách hiển thị URL để người dùng tự mở (không thêm `url_launcher`; nếu đã có sẵn thì dùng).
- **M12.2** `ChatLlmClient` + `GeminiClient`: dựng body, gửi header, parser SSE **chịu được dòng bị cắt giữa 2 chunk**, nhiều `data:` trong 1 chunk, dòng trống/comment; trả `Stream<ChatDelta>` (text / finish / blocked / error có mã). Huỷ được. Test bằng `MockClient`/`http.Client` giả — **không gọi mạng thật trong test**; test khẳng định key chỉ ở header.
- **M12.3** progress.db v3 (§1.1) + `ChatRepository` + test migration v2→v3 có dữ liệu + backup v2 khôi phục trên app v3.
- **M12.4** `ContextBuilder` + `prompts.dart` (§1.3–1.4), thuần + test (giới hạn độ dài, tắt "gửi ngữ cảnh" thì không có `weak_items`, không lọt uid/đường dẫn).
- **M12.5** UI chat: danh sách phiên (theo `updated_at`, đổi tên, xoá), màn chat (bong bóng, stream từng chữ, Dừng, Thử lại, cuộn tự động), renderer nhẹ + `RubyText` khoan dung (parser khoan dung đặt trong `jpack_core` cạnh ruby parser, có test), nút chép, nút **"Lưu vào Sổ tay"** (tạo `personal_notes` với nội dung tin nhắn đã bỏ ruby làm `note`, tiêu đề do người dùng sửa).
- **M12.6** Điểm vào **"Hỏi Sensei"**: màn ngữ pháp (cả 3 tab và 4 bước), màn kết quả/xem lại câu sai đề thi, Sổ lỗi sai, Quick Quiz/bài tập sau khi trả lời sai. Tạo phiên `sensei` với `context_uid` + tin mở đầu gợi ý (chip: "Giải thích lại dễ hơn", "Cho thêm 3 ví dụ", "Vì sao đáp án kia sai?"). Lối vào chung "Chat ôn tập" trên Home (ô Học nhanh) để hỏi tự do (`free`).
- **M12.7** `OfflineDrillBot` (thuần, kịch bản, **không mạng**): hỏi lần lượt các câu từ Sổ lỗi sai (dùng `MistakeQuestionResolver` có sẵn: mcq/star_order/quiz/conj/drill), rồi mini_drills của mẫu ngữ pháp liên quan, rồi thẻ `lapses ≥ 2` dạng "nghĩa của X là gì?" (4 lựa chọn từ generator Quick Quiz). Trả lời bằng nút lựa chọn trong khung chat; đúng → khen + `markResolved` như luồng làm lại hiện có; sai → hiện `explanation_vi` + (nếu online & có key) nút "Hỏi Sensei câu này". Phiên `mistake_drill` lưu lịch sử như phiên AI. Combo/feedback M6 dùng lại. Hết câu → tổng kết.
- **M12.8** Hybrid: mở "Chat ôn tập" khi chưa có key hoặc lần gọi gần nhất lỗi mạng → đề xuất Bot đố offline; trong phiên AI bị lỗi mạng → tin `system_note` + nút chuyển.

### M13 — Sentence Coach + Kaiwa nhập vai (P1) · ~3 ngày
- **M13.1 Sentence Coach:** lấy 1 thẻ vocab/grammar đến hạn (ưu tiên như `buildSession`, không ghi FSRS) → bot yêu cầu đặt 1 câu dùng mục đó → chấm theo khung cố định trong prompt: `Đánh giá: Đúng/Gần đúng/Sai`, `❌/✅`, giải thích ≤ 3 dòng, 1 câu gợi ý tự nhiên hơn. Nút "Mục tiếp theo". Không có key → không vào được (giải thích + nút Bot đố offline). Câu người học chọn "Lưu vào Sổ tay".
- **M13.2 Kaiwa nhập vai:** 8 kịch bản tĩnh trong code (`data/chat/kaiwa_scenarios.dart`): gọi món quán ăn (N5), mua đồ cửa hàng tiện lợi (N5), hỏi đường ga tàu (N5), giới thiệu bản thân (N5), hẹn bạn đi chơi cuối tuần (N5), đi khám bệnh (N4), xin nghỉ phép ở công ty (N4), gọi điện đặt bàn (N4). Mỗi kịch bản: vai bot, mục tiêu người học, 3 mẫu câu gợi ý (ruby), cấp JLPT. Bot mở đầu; mỗi lượt bot trả lời ≤ 3 câu tiếng Nhật + (nếu người học sai) 1 dòng sửa nhẹ tiếng Việt; nút "Gợi ý câu tiếp" (hỏi bot gợi ý), "Kết thúc & nhận xét" (bot tóm tắt lỗi + điểm tốt).
- **M13.3 TTS tiếng Nhật:** nút loa trên tin nhắn bot (Kaiwa và mọi chế độ) đọc phần tiếng Nhật (bỏ ruby, bỏ dòng tiếng Việt) bằng `flutter_tts` `ja-JP` (đã có từ M11, dùng chung `TtsService` mở rộng ngôn ngữ). Máy không có giọng `ja-JP` → ẩn nút. Dừng Nghe rảnh tay khi phát (như audio gói).
- **M13.4** Gỡ trạng thái "Sắp có" (nếu có) của Coach/Kaiwa trong màn chọn chế độ; tài liệu `docs/AI_SENSEI_SETUP.md` (lấy key, chọn model, hạn mức free tier, quyền riêng tư: dữ liệu gửi đi gồm những gì, free tier có thể được Google dùng để cải thiện sản phẩm).

---

## 3. QUY TRÌNH
Như kế hoạch M6: 1 milestone/lần → agent Sonnet → Claude review (đọc diff, chạy lại toàn bộ test + build) → commit vào worktree `feature/jp-study`. Kiểm thử thật với Gemini do người dùng làm trên máy (agent và test không gọi API thật).
