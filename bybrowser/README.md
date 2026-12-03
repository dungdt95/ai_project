# ByBrowser

Ứng dụng đọc, hiển thị và chỉnh sửa tài liệu đa định dạng cho **Android** (Flutter), hoạt động **100% offline** cho đọc/sửa file qua Storage Access Framework (SAF) và tích hợp tùy chọn **Trợ lý AI (`gemini-flash-lite-latest`)** để tổng hợp và phân tích tài liệu.

## Tính năng chính

- **Văn bản & Mã nguồn** (`.txt`, `.json`, `.xml`, `.yaml`, `.dart`, `.py`, `.js`, `.sql`…):
  - Tự nhận bảng mã UTF-8, UTF-8 BOM, UTF-16 LE/BE, **Windows-1258** (tiếng Việt), **Windows-1252**, Latin-1; giữ nguyên CRLF/LF.
  - Tô màu cú pháp ~30 ngôn ngữ, tìm/thay thế (regex), đổi bảng mã/xuống dòng, chỉnh cỡ chữ, Đi tới dòng, **Format & kiểm tra cú pháp JSON/XML**.
- **Markdown** (`.md`, `.markdown`): Xem trước GFM (bảng, checkbox, code block), chuyển nhanh Xem trước ↔ Chỉnh sửa mã nguồn, mục lục H1–H3.
- **HTML** (`.html`, `.htm`): Xem trước offline (chặn ảnh & script mạng ngoài) ↔ Chỉnh sửa mã nguồn.
- **Bảng tính Excel (`.xlsx`) & CSV/TSV (`.csv`, `.tsv`)**:
  - Đọc/ghi theo cơ chế vá XML giữ nguyên chart, conditional formatting, styles.
  - Lưới 2 chiều với ô gộp, freeze panes, màu nền/chữ/viền cơ bản, ô nhiều dòng, copy/paste ô, thêm/đổi tên/xóa sheet, dịch tham chiếu công thức khi chèn/xóa dòng cột.
  - CSV: tự nhận dấu phân cách, hỗ trợ Windows-1258/1252, chuyển bảng ↔ văn bản, **xuất ra `.xlsx`**.
- **Tài liệu Word (`.docx`)**: Sửa rich text, đếm từ/ký tự, chèn ảnh mới, giữ nguyên bảng/ảnh cũ/header-footer khi lưu.
- **PDF (`.pdf`) & PowerPoint (`.pptx`)**: Đọc offline (`pdfx` cho PDF với cuộn mượt/zoom/nhảy trang/trích text; trình đọc slide `.pptx` kèm ảnh & ghi chú diễn giả).
- **Trợ lý AI (`gemini-flash-lite-latest`)**:
  - Nút ✨ trên mọi màn hình tài liệu: tóm tắt, trích xuất ý chính, phân tích bảng dữ liệu, giải thích mã nguồn, hỏi đáp nhiều lượt streaming SSE, hỗ trợ gửi PDF scan ≤ 10 MB.
  - Người dùng tự nhập Gemini API Key trong **Cài đặt Trợ lý AI** (lưu bảo mật bằng `flutter_secure_storage`), có hộp thoại xác nhận quyền riêng tư trước lần gửi đầu tiên.

## Thiết lập & Build

```bash
flutter pub get
dart analyze
flutter test
flutter build apk --release
```

### Ký bản Release (tùy chọn)
Tạo file `android/key.properties` (không commit vào git):
```properties
storePassword=...
keyPassword=...
keyAlias=...
storeFile=../keystore.jks
```
Nếu không có `android/key.properties`, Gradle tự động fallback sang debug keystore.

Bản release bật R8 (`isMinifyEnabled`, `isShrinkResources`) với rule trong `android/app/proguard-rules.pro`, và chạy Impeller (chỉ bản debug tắt Impeller qua `src/debug/AndroidManifest.xml`).

### Cài lên điện thoại qua Wi‑Fi (Android 11+)
1. Trên điện thoại: **Tùy chọn nhà phát triển → Gỡ lỗi không dây** → bật, chọn **Ghép nối thiết bị bằng mã ghép nối**.
2. Trên máy tính (cùng mạng Wi‑Fi):
   ```bash
   adb pair <IP>:<cổng-ghép-nối>     # nhập mã 6 số hiển thị trên điện thoại
   adb connect <IP>:<cổng-gỡ-lỗi>    # cổng ở màn hình "Gỡ lỗi không dây"
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

## Thiết lập Trợ lý AI (Gemini API Key)

1. Vào [Google AI Studio](https://aistudio.google.com/apikey) → **Create API key** (miễn phí).
2. Trong app: menu ⋮ ở màn hình chính → **Cài đặt Trợ lý AI** → dán key → **Kiểm tra kết nối**.
3. Model mặc định `gemini-flash-lite-latest` (có thể đổi model ID trong cài đặt).

Key được lưu bằng `flutter_secure_storage` (Android Keystore), gửi qua header `x-goog-api-key`, không nằm trên URL. Mạng chỉ được dùng khi bạn chủ động mở Trợ lý AI và đồng ý gửi nội dung tài liệu; mọi tính năng đọc/sửa file vẫn chạy offline.

## Kiểm thử

- Unit test: codec văn bản, CSV, XLSX (đọc/ghi, undo delta, merge cache), DOCX, PPTX, `DocumentRef`, `RecentFilesStore`, `GeminiClient` (mock HTTP/SSE, lỗi 403/429/mất mạng), `DocumentContextExtractor`.
- Widget test: `EditorShell` (chặn Back, Lưu, Lưu thành lỗi), `ExcelEditorPage` (commit thanh công thức), `MarkdownEditorPage` (Xem trước ↔ Sửa), `AiAssistantSheet`, Intent "Mở bằng…".
