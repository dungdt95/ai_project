/// Kiểm tra tên entry trong file zip có an toàn để giải nén không (chống zip-slip).
/// Từ chối: rỗng, tuyệt đối (`/`, `\`), ổ đĩa (`C:`), chứa `\`, ký tự NUL/điều khiển,
/// thành phần `..` / `.` / rỗng. Entry thư mục (kết thúc `/`) được chấp nhận nếu phần còn lại an toàn.
bool isSafeEntryPath(String name) {
  if (name.isEmpty || name.length > 512) return false;
  if (name.startsWith('/') || name.contains(r'\')) return false;
  if (RegExp(r'^[A-Za-z]:').hasMatch(name)) return false;
  for (final u in name.codeUnits) {
    if (u < 0x20 || u == 0x7F) return false;
  }
  final trimmed = name.endsWith('/') ? name.substring(0, name.length - 1) : name;
  if (trimmed.isEmpty) return false;
  for (final part in trimmed.split('/')) {
    if (part.isEmpty || part == '.' || part == '..') return false;
  }
  return true;
}

/// `true` nếu thuộc tính Unix của entry zip (external attributes >> 16) là symlink.
/// App phải từ chối entry symlink khi giải nén.
bool isSymlinkMode(int unixMode) => (unixMode & 0xF000) == 0xA000;
