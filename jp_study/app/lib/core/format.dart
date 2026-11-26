/// Định dạng dung lượng: `1,2 MB`, `850 KB`.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2).replaceAll('.', ',')} GB';
}

/// Nhãn tiếng Việt cho `pack_type`.
String packTypeLabel(String type) => switch (type) {
  'course_pack' => 'Khoá học',
  'vocab_pack' => 'Từ vựng',
  'kanji_pack' => 'Kanji',
  'grammar_pack' => 'Ngữ pháp',
  'exam_pack' => 'Đề thi',
  'dictionary_pack' => 'Từ điển',
  _ => type,
};

/// Trọng âm (pitch accent) dạng `[0]`, `[2]`…; chuỗi rỗng nếu không có dữ liệu.
String formatPitch(int? pitch) => pitch == null ? '' : '[$pitch]';

/// `dd/MM/yyyy HH:mm` theo giờ địa phương.
String formatDateTime(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
}
