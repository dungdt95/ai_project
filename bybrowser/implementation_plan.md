# Kế hoạch nâng cấp toàn diện — ByBrowser (v1.2 → v2.0)

Tài liệu này tiếp nối lộ trình từ Giai đoạn 6 trong [PLAN.md](file:///d:/workspace/ai_project/bybrowser/PLAN.md), bao gồm toàn bộ các hạng mục cải tiến từ khảo sát mã nguồn và 2 tính năng lớn mới: **mở rộng định dạng tài liệu (Markdown, PDF, HTML, PPTX…)** và **tích hợp Cloud AI (`gemini-flash-lite-latest`) để tổng hợp & phân tích tài liệu**.

---

## Tổng quan lộ trình

```mermaid
flowchart LR
    G7["GĐ7: An toàn dữ liệu (P0)"] --> G8["GĐ8: Hiệu năng & Bộ nhớ (P1)"]
    G8 --> G9["GĐ9: Mở rộng định dạng tài liệu"]
    G9 --> G10["GĐ10: Cloud AI Gemini Flash Lite"]
    G10 --> G11["GĐ11: UX & Tính năng nâng cao"]
    G11 --> G12["GĐ12: Android Release & Test"]
```

| Giai đoạn | Trọng tâm | Mức độ ưu tiên |
|---|---|---|
| **GĐ7** | Sửa lỗi mất dữ liệu (Excel formula bar, Intent, Save As) & gia cố SAF | P0 (Bắt buộc trước) |
| **GĐ8** | Tối ưu Text dirty check, Excel delta undo, Isolate cho XLSX/DOCX, merge index | P1 |
| **GĐ9** | Đọc/xem tài liệu mới: Markdown preview, PDF, HTML preview, PPTX, JSON/XML format | Tính năng mới |
| **GĐ10** | Nhúng Cloud AI `gemini-flash-lite-latest` (tóm tắt, phân tích, Q&A streaming) | Tính năng mới |
| **GĐ11** | Tạo file mới, nâng cấp Home/Excel/CSV/Text/Word UX, Windows-1258, CSV→XLSX | P1–P2 |
| **GĐ12** | Cấu hình Android (Impeller, `pathPattern`, signing/R8), Widget tests, README | P2 |

---

## Giai đoạn 7 — An toàn dữ liệu & Gia cố tầng SAF (P0)

### 7.1. Commit dữ liệu thanh công thức Excel/CSV trước khi Lưu / Back
- **File ảnh hưởng**: [document_editor.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/editor/document_editor.dart), [editor_shell.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/editor/editor_shell.dart), [excel_editor_page.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/excel_editor/excel_editor_page.dart).
- **Thay đổi**:
  - Thêm phương thức `void commitPending() {}` và getter `bool get hasPendingChanges => isDirty;` vào `DocumentEditorController`.
  - Ở `ExcelEditorPage`, đồng bộ trạng thái đang gõ trên `_input` (`onChanged`) để `EditorShell` biết có thay đổi chưa commit và luôn gọi `controller.commitPending()` trước khi `encode()` hoặc khi người dùng bấm Back.

### 7.2. Bảo vệ thay đổi chưa lưu khi nhận Intent "Mở bằng…"
- **File ảnh hưởng**: [home_page.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/home/home_page.dart).
- **Thay đổi**:
  - Thay `Navigator.of(context).popUntil((r) => r.isFirst)` bằng cơ chế đóng tuần tự qua `maybePop()` (tôn trọng `PopScope` của `EditorShell`). Nếu người dùng chọn "Hủy" trên hộp thoại chưa lưu, hủy mở file từ Intent mới.

### 7.3. Sửa lỗi `_saveAs()` ghi đè `_doc` quá sớm
- **File ảnh hưởng**: [editor_shell.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/editor/editor_shell.dart).
- **Thay đổi**:
  - Trong `_saveAs()`, gọi `encode()` và `SafService.writeBytes(target.uri, bytes)` trước. Chỉ cập nhật `_doc = target`, `markSaved()` và `recents.touch(_doc)` sau khi ghi thành công.

### 7.4. Gia cố `SafPlugin.kt` phía Android
- **File ảnh hưởng**: [SafPlugin.kt](file:///d:/workspace/ai_project/bybrowser/android/app/src/main/kotlin/com/dtdung/bybrowser/SafPlugin.kt).
- **Thay đổi**:
  - **Ghi file an toàn**: Ưu tiên `"wt"` và `"rwt"`; nếu phải dùng `ParcelFileDescriptor`, gọi truncate rõ ràng để không bao giờ để lại byte rác cuối file.
  - **Persist quyền cho file chỉ đọc**: Trong `onActivityResult`, thử `takePersistableUriPermission(READ | WRITE)`; nếu gặp `SecurityException`, fallback sang `takePersistableUriPermission(READ)` để vẫn giữ được quyền đọc lâu dài.
  - **Giới hạn đọc an toàn**: Trong `readBytes()`, đọc theo buffer và ném `SafError("too_large", ...)` nếu vượt ngưỡng cứng (VD: `50 MB`) nhằm tránh OOM trên JVM trước khi truyền sang Dart.

---

## Giai đoạn 8 — Tối ưu hiệu năng & Bộ nhớ (P1)

1. **Text Editor dirty check O(1)** ([text_editor_page.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/text_editor/text_editor_page.dart)):
   - Tránh gọi `code.text != _savedText` mỗi khi di chuyển con trỏ. Chỉ đánh dấu/kiểm tra dirty khi nội dung `code.codeLines` thực sự thay đổi (so sánh theo tham chiếu `codeLines` trước khi kiểm tra nội dung).
2. **Delta-based Undo/Redo cho Excel/CSV** ([excel_controller.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/excel_editor/excel_controller.dart)):
   - Tách 2 loại `_UndoEntry`: `CellEditEntry(sheetIndex, row, col, oldCell, newCell)` cho thao tác sửa từng ô và `SheetSnapshotEntry` chỉ dùng cho chèn/xóa dòng cột.
   - Theo dõi `_savedUndoIndex` để `isDirty` trở về `false` nếu người dùng Undo về đúng mốc đã lưu gần nhất.
3. **Chạy đọc/ghi `.xlsx` và `.docx` trong Isolate (`compute`)** ([open_document.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/home/open_document.dart), [excel_controller.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/excel_editor/excel_controller.dart), [docx_editor_page.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/docx_editor/docx_editor_page.dart)):
   - Đưa `XlsxReader.read`, `DocxReader.read`, `XlsxWriter.write`, `DocxWriter.write` vào `compute()` để UI không khựng khi mở/lưu file lớn.
4. **Đánh chỉ mục ô gộp `mergeAt(r, c)`** ([xlsx_model.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/excel_editor/xlsx/xlsx_model.dart)):
   - Cache `Map<(int, int), CellRange>` trong `Worksheet`, tự động invalidate khi `merges` thay đổi (chèn/xóa dòng cột, restore snapshot).

---

## Giai đoạn 9 — Mở rộng định dạng tài liệu (Markdown, PDF, HTML, PPTX…)

### 9.1. Mở rộng `DocumentKind` & nhận diện định dạng
- **File ảnh hưởng**: [document_ref.dart](file:///d:/workspace/ai_project/bybrowser/lib/core/models/document_ref.dart), [saf_service.dart](file:///d:/workspace/ai_project/bybrowser/lib/core/saf/saf_service.dart), [open_document.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/home/open_document.dart).
- Thêm các loại tài liệu mới:
  - `DocumentKind.markdown` (`.md`, `.markdown`, `text/markdown`)
  - `DocumentKind.pdf` (`.pdf`, `application/pdf`)
  - `DocumentKind.html` (`.html`, `.htm`, `text/html`)
  - `DocumentKind.pptx` (`.pptx`, `application/vnd.openxmlformats-officedocument.presentationml.presentation`)

### 9.2. Trình đọc & sửa Markdown (`lib/features/markdown_editor/`)
- **Package đề xuất**: `flutter_markdown_plus` (hoặc `markdown` + `flutter_markdown` tương thích Dart 3.13).
- **Tính năng**:
  - Mở mặc định ở chế độ **Xem trước (Preview)** với đầy đủ GFM (Heading, bảng, checkbox, code block tô màu cú pháp, blockquote, link).
  - Nút chuyển nhanh trên AppBar: **Xem trước ↔ Chỉnh sửa mã nguồn** (tái sử dụng `TextEditorPage` hoặc `CodeEditor` trực tiếp trong cùng `MarkdownEditorPage` để không mất undo/dirty).
  - Mục lục nhanh (Table of Contents Drawer/BottomSheet) trích từ các thẻ `# H1..H3`.

### 9.3. Trình đọc PDF offline (`lib/features/pdf_viewer/`)
- **Package đề xuất**: `pdfrx` (nhanh, dựa trên PDFium, hỗ trợ zoom, text selection, text search & trích xuất text từng trang hoàn toàn offline).
- **Tính năng**:
  - Cuộn mượt, pinch-to-zoom, nhảy tới số trang, tìm kiếm từ khóa trong PDF.
  - Cung cấp bộ trích xuất text theo trang (và raw bytes PDF) cho GĐ10 (Cloud AI phân tích PDF).

### 9.4. Trình xem HTML & PPTX & tiện ích JSON/XML
- **HTML (`.html`, `.htm`)**: Thêm chế độ **Xem trước dạng đọc (Reader Preview)** (dùng `flutter_widget_from_html_core` hoặc chuyển HTML → Markdown/RichText offline, không tải tài nguyên mạng ngoài) kèm nút chuyển sang **Chỉnh sửa mã nguồn**.
- **PowerPoint (`.pptx`)** (`lib/features/pptx_viewer/`): Tự viết reader nhẹ bằng `archive` + `xml` đã có sẵn (đọc `ppt/slides/slideN.xml` và `ppt/notesSlides/notesSlideN.xml`) để hiển thị danh sách slide (tiêu đề, nội dung text, ảnh nhúng, ghi chú diễn giả) ở chế độ chỉ đọc và hỗ trợ AI tóm tắt bài thuyết trình.
- **JSON / XML trong Text Editor**: Thêm mục menu **"Định dạng đẹp (Format)"** và kiểm tra lỗi cú pháp nhanh.

---

## Giai đoạn 10 — Tích hợp Cloud AI (`gemini-flash-lite-latest`)

> [!IMPORTANT]
> **Nguyên tắc quyền riêng tư & Offline-first**: Ứng dụng vẫn hoạt động 100% offline cho toàn bộ tính năng đọc/sửa file. Kết nối mạng (`android.permission.INTERNET`) chỉ được sử dụng khi người dùng chủ động nhấn mở **Trợ lý AI** và đồng ý gửi nội dung tài liệu lên Google Gemini API.

### 10.1. Kiến trúc module AI (`lib/features/ai_assistant/`)
- **`ai_settings.dart`**:
  - Lưu Gemini API Key an toàn bằng `flutter_secure_storage` (không lưu plain text trong `SharedPreferences`).
  - Cấu hình model mặc định: `gemini-flash-lite-latest` (cho phép người dùng đổi model ID nếu muốn).
  - Cờ `hasAcceptedAiPrivacy` để hiển thị hộp thoại xác nhận trước lần gửi dữ liệu đầu tiên.
- **`gemini_client.dart`**:
  - Gọi trực tiếp **Gemini REST API v1beta** qua package `http` (tránh phụ thuộc SDK cũ bị deprecated):
    - Endpoint streaming: `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse`
    - Header: `x-goog-api-key: <API_KEY>` (không đặt key trên URL query để tránh lọt vào log).
  - Hỗ trợ:
    - Streaming token theo thời gian thực (SSE) để phản hồi tức thì trên mobile.
    - Gửi text thuần (`parts: [{text: ...}]`) **và** gửi trực tiếp PDF nhỏ ≤ 10 MB dưới dạng `inlineData` (`application/pdf`) khi PDF là bản scan không có lớp text.
    - Xử lý lỗi rõ ràng bằng tiếng Việt (sai API key `400/403`, hết quota `429`, không có mạng, quá giới hạn context).
- **`document_context_extractor.dart`**:
  - Chuẩn hóa nội dung từ mọi loại editor thành ngữ cảnh tối ưu token cho Gemini:
    - **Text / Code / Markdown / HTML**: Gửi nội dung (kèm tên file, ngôn ngữ); nếu file quá dài (> ~120.000 ký tự), tự động cắt thông minh hoặc hỏi người dùng chọn phạm vi (VD: đoạn đang chọn / phần đầu-cuối).
    - **Excel / CSV**: Trích danh sách sheet, số dòng/cột, dòng tiêu đề và dữ liệu dạng TSV/Markdown table gọn (giới hạn số dòng tối đa cho mỗi lượt gửi để tránh vượt token).
    - **Word (`.docx`)**: Trích toàn bộ plain text từ Quill Delta + nội dung các bảng chỉ đọc (`blockRaws`).
    - **PDF / PPTX**: Trích text theo từng trang/slide (`--- Trang 1 ---`, `--- Slide 1 ---`); nếu PDF rỗng text (PDF scan), đề xuất gửi trực tiếp file PDF (≤ 10 MB) cho Gemini multimodal đọc OCR & phân tích.

### 10.2. Giao diện Trợ lý AI (`ai_assistant_sheet.dart`)
- Tích hợp nút **✨ AI** ngay trên `AppBar` của `EditorShell` (áp dụng cho mọi loại file: Text, MD, Excel, CSV, Word, PDF, PPTX).
- Mở dạng **DraggableScrollableSheet** (không đóng mất editor đang làm việc):
  - **Tác vụ nhanh 1 chạm (Quick Actions)** tùy theo loại file:
    - *Chung (Word / PDF / MD / PPTX)*: **Tóm tắt ngắn gọn**, **Trích xuất ý chính & Việc cần làm**, **Dịch Việt ↔ Anh**.
    - *Excel / CSV*: **Phân tích số liệu & xu hướng**, **Phát hiện dữ liệu bất thường / trống**, **Giải thích công thức**.
    - *Code / JSON / XML*: **Giải thích mã nguồn**, **Tìm lỗi tiềm ẩn & đề xuất tối ưu**.
  - **Hỏi đáp nhiều lượt (Multi-turn Chat)** dựa trên ngữ cảnh file hiện tại, hiển thị kết quả bằng Markdown renderer.
  - **Hành động trên kết quả AI**: Sao chép (Copy), tạo ghi chú mới, hoặc chèn tóm tắt vào tài liệu (với Text/MD/Word).
- **Màn hình Cài đặt AI** (truy cập từ menu ⋮ ở Home hoặc khi chưa có API Key): nhập/ẩn-hiện API Key, nút "Kiểm tra kết nối", link hướng dẫn lấy key miễn phí từ Google AI Studio, xóa key.

---

## Giai đoạn 11 — Cải thiện UX & Tính năng Editor nâng cao (P1–P2)

1. **Màn hình Home** ([home_page.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/home/home_page.dart)):
   - Thêm nút/FAB mở rộng **"Tạo file mới"** (`.txt`, `.md`, `.csv`, `.xlsx`, `.docx` — có template tối thiểu hợp lệ cho `.xlsx`/`.docx`).
   - Thanh tìm kiếm + chip lọc theo loại file trong danh sách Gần đây; nút "Xóa tất cả"; SnackBar **"Hoàn tác"** khi vuốt xóa (trì hoãn `releasePermission`).
2. **Excel / CSV**:
   - Đọc thêm màu nền (`fills`), màu chữ, viền từ `styles.xml` để hiển thị trên `SheetGrid`.
   - Hỗ trợ **freeze panes** (`sheetView/pane`), xem/sửa ô nhiều dòng, copy/paste ô, thêm/đổi tên/xóa sheet.
   - Thêm **"Xuất ra .xlsx"** từ màn hình CSV và giải mã **Windows-1258 / Windows-1252** cho file CSV ANSI tiếng Việt xuất từ Excel.
3. **Text Editor**:
   - Cho phép đổi encoding (UTF-8 / UTF-8 BOM / UTF-16) và kiểu xuống dòng (LF ↔ CRLF), tùy chỉnh cỡ chữ (lưu `AppSettings`), và "Đi tới dòng…" (Go to line).
4. **Word Editor**:
   - Hiển thị bộ đếm từ/ký tự, hỗ trợ chèn ảnh mới (tạo part `word/media/` + relationship khi lưu), xem xét sửa text cơ bản trong bảng.
5. **Đồng bộ thông tin UI**:
   - Cập nhật [about_page.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/about/about_page.dart) và `_EmptyState` của [home_page.dart](file:///d:/workspace/ai_project/bybrowser/lib/features/home/home_page.dart) với đầy đủ định dạng mới và tính năng AI.

---

## Giai đoạn 12 — Cấu hình Android, Build Release & Kiểm thử (P2)

1. **Android Manifest** ([AndroidManifest.xml](file:///d:/workspace/ai_project/bybrowser/android/app/src/main/AndroidManifest.xml)):
   - Thêm `<uses-permission android:name="android.permission.INTERNET"/>` cho tính năng AI.
   - Di chuyển `EnableImpeller=false` sang `android/app/src/debug/AndroidManifest.xml` để bản release chạy Impeller trên máy thật.
   - Mở rộng intent-filter: thêm `ACTION_EDIT`, thêm MIME/đuôi `.pdf`, `.pptx`, `.html`, `.htm`, `.yaml`, `.yml`, `.xml` và bổ sung `pathPattern` nhiều dấu chấm (hoặc `android:pathSuffix` cho Android 12+).
2. **Release Build** ([build.gradle.kts](file:///d:/workspace/ai_project/bybrowser/android/app/build.gradle.kts)):
   - Cấu hình `signingConfigs` đọc từ `android/key.properties` (fallback debug nếu chưa có), bật `isMinifyEnabled = true` và `isShrinkResources = true` kèm ProGuard rules nếu cần cho `pdfrx`/`flutter_secure_storage`.
3. **Kiểm thử & Tài liệu**:
   - Bổ sung **Unit tests**: `DocumentContextExtractor`, `GeminiClient` (mock HTTP/SSE), `PptxReader`, `RecentFilesStore`, `DocumentRef`.
   - Bổ sung **Widget tests**: `EditorShell` (chặn Back, Save, Save As khi lỗi), `ExcelEditorPage` (commit thanh công thức trước khi lưu), `MarkdownEditorPage` (chuyển Preview ↔ Edit), `AiAssistantSheet`.
   - Viết lại [README.md](file:///d:/workspace/ai_project/bybrowser/README.md) đầy đủ hướng dẫn build, tính năng và thiết lập Gemini API Key.

---

## Kế hoạch kiểm chứng (Verification Plan)

1. **Tự động (Unit & Widget Tests)**:
   - Chạy `dart analyze` và `flutter test` sau mỗi giai đoạn; đảm bảo 0 warning/error và toàn bộ test cũ (58+) + test mới pass.
2. **Kiểm thử thủ công trên Android Emulator / Thiết bị thật**:
   - **GĐ7**: Sửa ô trên thanh công thức Excel → bấm trực tiếp Lưu/Back → xác nhận dữ liệu được lưu; mở file khác bằng "Mở bằng…" khi đang có thay đổi chưa lưu → xác nhận hiện hộp thoại hỏi lưu.
   - **GĐ8**: Mở file text ~4 MB và CSV ~100k ô → kiểm tra độ mượt khi di chuyển con trỏ, sửa ô, Undo/Redo.
   - **GĐ9**: Mở `.md` (chuyển Preview ↔ Edit), `.pdf` (cuộn, zoom, tìm kiếm), `.html` (Preview ↔ Source), `.pptx` (xem các slide).
   - **GĐ10**: Nhập Gemini API Key → test kết nối → mở từng loại file (`.md`, `.xlsx`, `.docx`, `.pdf`) → chạy Quick Actions & Chat streaming với `gemini-flash-lite-latest`; tắt mạng để kiểm tra thông báo lỗi offline rõ ràng.
   - **GĐ11–12**: Tạo file mới từ Home, xuất CSV → `.xlsx`, build APK release và cài thử.
