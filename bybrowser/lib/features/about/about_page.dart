import 'package:flutter/material.dart';

import '../../services/app_update_service.dart';

/// Giới thiệu ứng dụng và giới hạn hỗ trợ từng định dạng.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key, required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Giới thiệu')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Icon(
                  Icons.description,
                  size: 30,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ByBrowser', style: theme.textTheme.headlineSmall),
                  Text('Phiên bản $version', style: theme.textTheme.bodyMedium),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Đọc, hiển thị và chỉnh sửa file văn bản, Markdown, HTML, CSV/TSV, '
            'Excel (.xlsx), Word (.docx), PDF và PowerPoint (.pptx) ngay trên '
            'điện thoại, hoàn toàn offline. Tích hợp tùy chọn Trợ lý AI Gemini '
            'Flash Lite để tổng hợp và phân tích tài liệu.',
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('Kiểm tra cập nhật'),
              subtitle: Text('Phiên bản hiện tại: $version'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  AppUpdateService.checkAndPrompt(context, manual: true),
            ),
          ),
          const SizedBox(height: 24),
          const _Section(
            icon: Icons.description_outlined,
            color: Colors.blueGrey,
            title: 'Văn bản & Mã nguồn (.txt, .json, .xml, .yaml…)',
            ok: [
              'Tự nhận UTF-8 / UTF-8 BOM / UTF-16 / Windows-1258 / Windows-1252, giữ nguyên CRLF/LF',
              'Số dòng, tô màu cú pháp ~30 ngôn ngữ, tự xuống dòng, chỉnh cỡ chữ, Đi tới dòng',
              'Tìm kiếm / thay thế (regex), Format & kiểm tra cú pháp JSON/XML',
            ],
            limits: [
              'File > 5 MB chỉ xem; file > 512 KB không tô màu cú pháp',
            ],
          ),
          const _Section(
            icon: Icons.article_outlined,
            color: Colors.indigo,
            title: 'Markdown (.md) & HTML (.html)',
            ok: [
              'Markdown: xem trước GFM (bảng, checkbox, code), chuyển nhanh sang sửa mã nguồn, mục lục H1–H3',
              'HTML: xem trước offline (chặn ảnh/script mạng ngoài), chuyển sang sửa mã nguồn',
            ],
            limits: [
              'HTML chỉ hiển thị nội dung tĩnh offline, không chạy JavaScript',
            ],
          ),
          const _Section(
            icon: Icons.grid_on_outlined,
            color: Colors.teal,
            title: 'Bảng CSV / TSV (.csv, .tsv)',
            ok: [
              'Mở mặc định dạng lưới bảng tính, tự nhận dấu phân cách (, ; Tab |), hỗ trợ Windows-1258/1252',
              'Chuyển nhanh giữa dạng bảng tính ↔ văn bản, đổi dấu phân cách, xuất ra .xlsx',
            ],
            limits: [
              'File > 200.000 ô hoặc > 5 MB sẽ hỏi trước khi mở dạng bảng',
            ],
          ),
          const _Section(
            icon: Icons.table_chart_outlined,
            color: Colors.green,
            title: 'Bảng tính Excel (.xlsx)',
            ok: [
              'Nhiều sheet, ô gộp, freeze panes, màu nền/chữ/viền cơ bản, độ rộng cột, định dạng số/ngày/%',
              'Sửa ô, copy/paste ô, thêm/đổi tên/xóa sheet, chèn/xóa dòng cột có dịch tham chiếu công thức',
              'Chỉ vá phần dữ liệu; chart, conditional formatting… trong file được giữ nguyên',
            ],
            limits: [
              'Không tính lại công thức trong app (Excel sẽ tính lại khi mở)',
              'Không hỗ trợ .xls (Excel 97-2003)',
            ],
          ),
          const _Section(
            icon: Icons.article_outlined,
            color: Colors.blue,
            title: 'Tài liệu Word (.docx)',
            ok: [
              'Sửa văn bản, đậm/nghiêng/gạch chân/gạch ngang, màu, cỡ chữ, heading 1-6, danh sách, căn lề, link',
              'Đếm từ/ký tự, chèn ảnh mới; giữ nguyên bảng, ảnh cũ, header/footer khi lưu',
            ],
            limits: [
              'Bảng có sẵn chỉ xem; footnote, comment, track changes sẽ mất khi lưu',
              'Không hỗ trợ .doc (Word 97-2003)',
            ],
          ),
          const _Section(
            icon: Icons.picture_as_pdf_outlined,
            color: Colors.red,
            title: 'PDF (.pdf) & PowerPoint (.pptx)',
            ok: [
              'PDF: đọc offline, zoom, nhảy trang, tìm kiếm từ khóa và trích nội dung cho Trợ lý AI',
              'PPTX: xem nội dung từng slide, ảnh nhúng và ghi chú diễn giả',
            ],
            limits: [
              'Chỉ xem (read-only), không chỉnh sửa trực tiếp',
            ],
          ),
          const _Section(
            icon: Icons.auto_awesome_outlined,
            color: Colors.deepPurple,
            title: 'Trợ lý AI (Gemini Flash Lite Latest)',
            ok: [
              'Tóm tắt, trích xuất ý chính, phân tích bảng dữ liệu, giải thích mã nguồn, hỏi đáp streaming',
              'Dùng API Key cá nhân lưu trong bộ nhớ bảo mật Android; hỗ trợ OCR PDF scan ≤ 10 MB',
            ],
            limits: [
              'Cần kết nối Internet và chỉ gửi nội dung file khi bạn chủ động mở Trợ lý AI',
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.color,
    required this.title,
    required this.ok,
    required this.limits,
  });

  final IconData icon;
  final Color color;
  final String title;
  final List<String> ok;
  final List<String> limits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 8),
            for (final s in ok) _Line(Icons.check_circle_outline, Colors.green, s),
            for (final s in limits)
              _Line(Icons.info_outline, theme.colorScheme.tertiary, s),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.color, this.text);
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
