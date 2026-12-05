# Spike M0 — kiểm chứng AI (Gemini)

Mục tiêu: xác nhận trước M2 ba điều về model Gemini mặc định (xem `AiSettings.defaultModel`).

| # | Câu hỏi |
|---|---|
| (a) | Schema bước 1 (PLAN §4.3) với 3 ảnh mẫu (1 cây, 1 con vật, 1 áo) có được trả JSON đúng không? |
| (b) | Schema bước 2 có module tuỳ chọn (nullable object, PLAN §4.4): model có đặt `null` đúng module không áp dụng? |
| (c) | Công cụ `google_search` có dùng chung được với `responseSchema` trong một request không (PLAN §4.7)? Nếu không, dự phòng: chỉ bật tool và parse JSON khoan dung từ text. |

## Cách chạy

Script `tool/spike_gemini.dart` chỉ dùng `dio` (không Flutter), đọc key từ biến môi trường, không in key.

```bash
cd appraisal_app
# bash / Git Bash
GEMINI_API_KEY=<key của bạn> dart run tool/spike_gemini.dart cay.jpg thu_cung.jpg ao.jpg
# PowerShell
$env:GEMINI_API_KEY = "<key>"; dart run tool/spike_gemini.dart cay.jpg thu_cung.jpg ao.jpg
```

- Tối đa 3 ảnh được dùng; chạy riêng từng ảnh (1 ảnh/lần) để xem từng danh mục.
- Tuỳ chọn: `GEMINI_MODEL=<tên model>` (mặc định `gemini-4-hydrogen`).
- Không có `GEMINI_API_KEY` thì script thoát ngay (mã 2) và không gọi mạng.
- Không commit ảnh mẫu chứa thông tin riêng tư; dán kết quả (không có key) vào mục dưới.

## Kết quả (chạy 2026-12-05, model `gemini-4-hydrogen`, key gói miễn phí)

Ảnh mẫu Wikimedia: lá Monstera (mép lá cháy nhẹ), mèo mướp, người mặc áo denim + bốt. Mỗi ảnh chạy riêng.

| Bước | Kết quả | Nhận xét |
|---|---|---|
| (a) Nhận dạng | **OK** cả 3 (áo phải chạy lại do 503) | Đúng danh mục, tên tiếng Việt + tên khoa học, độ chắc chắn 92–98. Ảnh người mặc đồ → model chỉ mô tả trang phục (đúng ý PLAN). **`suggestedModules` trả chữ tự do** ("care_guide", "Gợi ý phối đồ"…) → phải khai báo `enum` trong schema. `suggestedShots` hữu ích, `slotId` luôn null. |
| (b) Module tuỳ chọn | **OK** (mèo, áo) | Model đặt đúng `null` cho module không áp dụng (mèo: health+care; áo: condition+care). Các mảng con không bắt buộc bị **bỏ hẳn** (`health.actions`, `condition.defects`) → schema cần `required` cho từng module; validator coi mảng thiếu là `[]`. |
| (c) google_search | **Không dùng được với key này** | Cả "schema + tool" lẫn "chỉ tool" đều HTTP 429 ngay lập tức, kể cả sau khi chờ 70s trong khi (a) cùng lúc vẫn chạy → hạn mức grounding của key miễn phí = 0, không phải giới hạn tần suất. Chưa xác định được schema + tool có dùng chung được không. |
| Ổn định | — | Gặp **HTTP 503 "high demand"** 3/12 lần gọi; 429 khi gọi dồn ~4 request/phút. |

## Quyết định rút ra (đã cập nhật PLAN)
1. `suggestedModules` dùng `enum` {health, condition, authenticity, care}.
2. Mỗi object module khai báo `required` các trường chính; validator: mảng thiếu → `[]`.
3. 503 → tự thử lại 1 lần sau ~3s (tách biệt với retry JSON hỏng); 429 → không tự thử lại, báo người dùng.
4. Ước giá (M3): thử grounding trước; 429/không hỗ trợ → dự phòng gọi không có tool, hiển thị nhãn "AI ước lượng, không có nguồn tham khảo".

## Live test M2 (2026-12-05, `flutter test test_live`)
- `gemini-4-hydrogen`: cây pass; động vật quá 180s không phản hồi, áo 503 sau khi đã retry → model đang quá tải.
- `gemini-3.8-flash`: **3/3 pass** (2 phút 21 giây). Động vật + "Khó thở" → urgency urgent, khuyên đi thú y, không có thuốc/liều. Áo chỉ 1 ảnh → authenticity inconclusive, policy hạ tin cậy ≤ 40 vì thiếu 2 ô bắt buộc. Cây → cảnh báo độc với chó mèo.
- Đã nâng `receiveTimeout` của GeminiClient từ 90s lên 180s.

## Đổi model mặc định (2026-12-05, theo yêu cầu chủ dự án)
- `gemini-3.8-flash` cũng hay lỗi khi dùng thật → mặc định đổi sang **`gemini-flash-lite-latest`** (alias Google tự trỏ bản lite mới nhất; có trong ListModels của key).
- Lần đầu với lite: cây + mèo pass; 2 kịch bản quần áo bị từ chối vì model nhỏ hiểu luật 7 ("ảnh là người") quá chặt → viết lại luật 7 (người mặc đồ/cầm con vật là bình thường, chỉ từ chối chân dung/giấy tờ/không có đối tượng; thiếu chi tiết thì hạ confidence chứ không từ chối), `promptVersion` 2026-12-05.3.
- Sau sửa: **4/4 live pass trong 1 phút 34 giây**, không 503/timeout. Mèo + "Khó thở" → urgent; áo → hạng B, xác thực inconclusive, giá 150–350 nghìn VND (không nguồn).
