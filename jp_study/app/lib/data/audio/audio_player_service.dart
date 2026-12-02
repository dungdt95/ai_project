import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import '../packs/pack_storage.dart';

/// Lỗi phát audio với thông báo tiếng Việt hiển thị trực tiếp cho người dùng.
class AudioPlayException implements Exception {
  const AudioPlayException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Phát một file cục bộ. Tách interface để test dùng bản giả (DEV_RULES §2.5).
abstract interface class AudioPlayerService {
  /// Phát file ở [absolutePath]; ném [AudioPlayException] nếu không phát được.
  Future<void> playFile(String absolutePath);

  Future<void> stop();

  Future<void> dispose();
}

/// Bản thật dùng `just_audio`; player được tạo lười khi phát lần đầu.
class JustAudioPlayerService implements AudioPlayerService {
  AudioPlayer? _player;

  @override
  Future<void> playFile(String absolutePath) async {
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.setFilePath(absolutePath);
      // Không await play(): future hoàn tất khi phát xong, UI không cần chờ.
      player.play().ignore();
    } on Object {
      throw const AudioPlayException('Không phát được âm thanh. Hãy thử lại hoặc cài lại gói nội dung.');
    }
  }

  @override
  Future<void> stop() async => _player?.stop();

  @override
  Future<void> dispose() async {
    final player = _player;
    _player = null;
    await player?.dispose();
  }
}

/// Phát audio theo (thư mục gói, `audio_path` tương đối trong gói). Widget chỉ gọi lớp này.
class PackAudioPlayer {
  PackAudioPlayer({required this.storage, required this.service, this.onBeforePlay});

  final PackStorage storage;
  final AudioPlayerService service;

  /// Gọi ngay trước khi phát (vd dừng Nghe rảnh tay để không chồng tiếng — M11.2).
  final void Function()? onBeforePlay;

  /// Đường dẫn tuyệt đối = `packDir(mediaDir)` + [ref]; `null` nếu [ref] không an toàn.
  String? resolve(String mediaDir, String ref) {
    final root = storage.packDir(mediaDir).path;
    if (ref.isEmpty || p.isAbsolute(ref) || p.split(ref).contains('..')) return null;
    final full = p.normalize(p.join(root, ref));
    return p.isWithin(root, full) ? full : null;
  }

  /// File audio có thật sự tồn tại trong gói không (để chế độ Nghe lùi về lật thẻ khi thiếu file).
  bool exists(String mediaDir, String? ref) {
    if (ref == null || ref.isEmpty) return false;
    final path = resolve(mediaDir, ref);
    return path != null && File(path).existsSync();
  }

  /// Phát; trả `null` nếu thành công, ngược lại là thông báo lỗi tiếng Việt (không ném, không crash).
  Future<String?> play(String mediaDir, String? ref) async {
    if (ref == null || ref.isEmpty) return 'Mục này chưa có âm thanh.';
    final path = resolve(mediaDir, ref);
    if (path == null) return 'Đường dẫn âm thanh không hợp lệ.';
    if (!File(path).existsSync()) return 'Không tìm thấy file âm thanh. Hãy cài lại gói nội dung.';
    try {
      onBeforePlay?.call();
      await service.playFile(path);
      return null;
    } on AudioPlayException catch (e) {
      return e.message;
    } on Object {
      return 'Không phát được âm thanh.';
    }
  }
}
