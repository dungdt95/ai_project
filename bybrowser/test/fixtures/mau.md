# Báo cáo kiểm thử ByBrowser

## Tổng quan tính năng

Ứng dụng hỗ trợ **xem trước ngoại tuyến** với *định dạng GFM* và [liên kết tham khảo](https://example.com).

> Tài liệu này được đọc và chỉnh sửa hoàn toàn ngoại tuyến.

### Danh sách công việc & Bảng dữ liệu

- [x] Hiển thị tiêu đề H1 đến H3
- [x] Hỗ trợ bảng biểu và danh sách công việc
- [ ] Chặn tải ảnh từ mạng ngoài

| Định dạng | Chế độ | Ghi chú |
| :--- | :---: | ---: |
| Markdown | Xem trước & Mã nguồn | Hỗ trợ GFM |
| PDF | Chỉ đọc | Tìm kiếm từ khóa |

```dart
// Khối mã nguồn mẫu
# Dòng chú thích này không được xuất hiện trong mục lục
void main() {
  print('Xin chào ByBrowser');
}
```

## Hình ảnh ngoại tuyến

![Ảnh minh họa ngoại tuyến](https://example.com/blocked.png)
