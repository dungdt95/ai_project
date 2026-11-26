import '../errors.dart';
import '../io/entry_path.dart';
import '../io/pack_file_system.dart';
import '../ruby/ruby.dart';

final _idRe = RegExp(r'^[a-z0-9][a-z0-9_]*$');

const audioExtensions = {'.mp3', '.m4a', '.ogg', '.opus'};
const imageExtensions = {'.webp', '.png', '.jpg', '.jpeg'};
const svgExtensions = {'.svg'};

/// Trạng thái dùng chung khi kiểm một gói: nơi gom lỗi, bảng uid, danh sách media đã tham chiếu.
class ValidationContext {
  ValidationContext(this.fs, this.sink);

  final PackFileSystem fs;
  final ErrorSink sink;

  /// uid → vị trí khai báo đầu tiên (`data/vocab.json [3].uid`), để báo trùng.
  final Map<String, String> uidOwner = {};

  /// Các `*_ref` hợp lệ và tồn tại; số phần tử = `counts.media_files`.
  final Set<String> mediaRefs = {};

  void error(String file, String path, String msg) => sink.error(file, path, msg);
  void warn(String file, String path, String msg) => sink.warn(file, path, msg);

  /// Kiểm định dạng id (`uid`, `pack_id`, id nhóm/phần): `^[a-z0-9][a-z0-9_]*$`, ≤ 64 ký tự.
  bool checkId(String file, String path, String value, {String label = 'uid'}) {
    if (value.isEmpty) return false; // JsonObj đã báo thiếu/rỗng
    if (value.length > 64 || !_idRe.hasMatch(value)) {
      error(file, path, '$label "$value" không hợp lệ (chỉ a-z, 0-9, _; bắt đầu bằng chữ/số; tối đa 64 ký tự)');
      return false;
    }
    return true;
  }

  /// Đăng ký `uid` (duy nhất trong gói, mọi loại). `path` trỏ tới trường uid.
  void registerUid(String file, String path, String uid) {
    if (!checkId(file, path, uid)) return;
    final prev = uidOwner[uid];
    if (prev != null) {
      error(file, path, 'uid "$uid" bị trùng (đã dùng ở $prev)');
    } else {
      uidOwner[uid] = '$file $path';
    }
  }

  /// Kiểm một `*_ref`: nằm dưới `media/`, an toàn, đúng đuôi, và file tồn tại trong gói.
  void checkRef(String file, String path, String? ref, Set<String> extensions) {
    if (ref == null) return;
    if (!ref.startsWith('media/') || ref.endsWith('/') || !isSafeEntryPath(ref)) {
      error(file, path, 'đường dẫn media "$ref" không hợp lệ (phải bắt đầu bằng media/, không chứa .. hoặc đường dẫn tuyệt đối)');
      return;
    }
    final dot = ref.lastIndexOf('.');
    final ext = dot < 0 ? '' : ref.substring(dot).toLowerCase();
    if (!extensions.contains(ext)) {
      error(file, path, 'đuôi file "$ext" không được chấp nhận (cho phép: ${extensions.join(' ')})');
      return;
    }
    if (!fs.exists(ref)) {
      error(file, path, 'file không tồn tại: $ref');
      return;
    }
    mediaRefs.add(ref);
  }

  /// Kiểm cú pháp ruby `{漢字|かな}` của một chuỗi tiếng Nhật.
  void checkRuby(String file, String path, String? text) {
    if (text == null || !text.contains(RegExp('[{}]'))) return;
    try {
      parseRuby(text);
    } on RubyFormatException catch (e) {
      error(file, path, 'ruby không hợp lệ: $e');
    }
  }
}
