import 'dart:convert';
import 'dart:io';

/// Trạng thái cục bộ của trình kiểm tra cập nhật.
class UpdateState {
  const UpdateState({
    this.lastCheckAt,
    this.skippedBuild,
  });

  final DateTime? lastCheckAt;
  final int? skippedBuild;
}

/// Giao diện lưu trữ trạng thái kiểm tra cập nhật.
abstract class UpdateStateStore {
  Future<UpdateState> read();
  Future<void> saveLastCheck(DateTime timestamp);
  Future<void> saveSkippedBuild(int buildNumber);
  Future<void> clearSkippedBuild();
}

/// Lưu trạng thái cập nhật dưới dạng JSON trong `filesDir` của ứng dụng.
class FileUpdateStateStore implements UpdateStateStore {
  FileUpdateStateStore(
    Directory filesDir, {
    String fileName = 'app_updater_state.json',
  }) : _file = File('${filesDir.path}${Platform.pathSeparator}$fileName');

  FileUpdateStateStore.fromFile(File file) : _file = file;

  final File _file;

  @override
  Future<UpdateState> read() async {
    try {
      if (!await _file.exists()) {
        return const UpdateState();
      }
      final raw = await _file.readAsString();
      if (raw.trim().isEmpty) {
        return const UpdateState();
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const UpdateState();
      }

      DateTime? lastCheckAt;
      final lastCheckMs = decoded['lastCheckMs'];
      if (lastCheckMs is int && lastCheckMs > 0) {
        lastCheckAt = DateTime.fromMillisecondsSinceEpoch(
          lastCheckMs,
          isUtc: true,
        );
      }

      int? skippedBuild;
      final skippedRaw = decoded['skippedBuild'];
      if (skippedRaw is int && skippedRaw > 0) {
        skippedBuild = skippedRaw;
      }

      return UpdateState(
        lastCheckAt: lastCheckAt,
        skippedBuild: skippedBuild,
      );
    } catch (_) {
      // Nếu tệp bị hỏng hoặc không đọc được, khởi tạo lại trạng thái an toàn.
      return const UpdateState();
    }
  }

  @override
  Future<void> saveLastCheck(DateTime timestamp) async {
    final current = await read();
    await _writeState(
      UpdateState(
        lastCheckAt: timestamp.toUtc(),
        skippedBuild: current.skippedBuild,
      ),
    );
  }

  @override
  Future<void> saveSkippedBuild(int buildNumber) async {
    final current = await read();
    await _writeState(
      UpdateState(
        lastCheckAt: current.lastCheckAt,
        skippedBuild: buildNumber,
      ),
    );
  }

  @override
  Future<void> clearSkippedBuild() async {
    final current = await read();
    await _writeState(
      UpdateState(
        lastCheckAt: current.lastCheckAt,
        skippedBuild: null,
      ),
    );
  }

  Future<void> _writeState(UpdateState state) async {
    final parent = _file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }

    final lastCheck = state.lastCheckAt;
    final skipped = state.skippedBuild;
    final payload = <String, Object?>{
      if (lastCheck != null) 'lastCheckMs': lastCheck.millisecondsSinceEpoch,
      if (skipped != null) 'skippedBuild': skipped,
    };

    final tempFile = File('${_file.path}.tmp');
    await tempFile.writeAsString(jsonEncode(payload), flush: true);
    if (await _file.exists()) {
      await _file.delete();
    }
    await tempFile.rename(_file.path);
  }
}
