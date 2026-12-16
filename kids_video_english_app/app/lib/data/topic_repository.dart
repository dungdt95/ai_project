import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/logic/topic_validator.dart';
import '../domain/models/video_topic.dart';

/// Đọc nội dung asset dạng chuỗi (mặc định là `rootBundle.loadString` ở provider).
typedef AssetLoader = Future<String> Function(String assetPath);

/// Kết quả nạp: danh sách chủ đề hợp nhất + các cảnh báo (gói hỏng bị bỏ qua).
class TopicCatalog {
  const TopicCatalog({required this.topics, this.issues = const []});

  final List<VideoTopic> topics;
  final List<String> issues;
}

abstract class TopicRepository {
  Future<TopicCatalog> loadAll();
}

/// Kết quả quét thư mục gói.
class PackScan {
  const PackScan(this.topics, this.issues);
  final List<VideoTopic> topics;
  final List<String> issues;
}

/// Quét `<packsRoot>/*/topic.json`, bỏ qua `.tmp_*`, `.old_*` và gói hỏng.
Future<PackScan> scanPacks(Directory packsRoot) async {
  final topics = <VideoTopic>[];
  final issues = <String>[];
  if (!await packsRoot.exists()) return PackScan(topics, issues);
  await for (final e in packsRoot.list(followLinks: false)) {
    if (e is! Directory) continue;
    final name = p.basename(e.path);
    if (name.startsWith('.')) continue;
    try {
      final file = File(p.join(e.path, 'topic.json'));
      if (!await file.exists()) {
        issues.add('Gói "$name" không có topic.json.');
        continue;
      }
      final topic = VideoTopic.fromJson(
        jsonDecode(await file.readAsString()),
        origin: TopicOrigin.pack,
        baseDir: e.path,
      );
      if (topic.id != name) {
        issues.add('Gói "$name" có mã chủ đề không khớp tên thư mục.');
        continue;
      }
      final errors = TopicValidator.validate(topic);
      if (errors.isNotEmpty) {
        issues.add('Gói "$name" không hợp lệ: ${errors.first}');
        continue;
      }
      topics.add(topic);
    } on FormatException catch (ex) {
      issues.add('Gói "$name" bị hỏng: ${ex.message}');
    } on FileSystemException {
      issues.add('Không đọc được gói "$name".');
    }
  }
  return PackScan(topics, issues);
}

class DefaultTopicRepository implements TopicRepository {
  DefaultTopicRepository({
    required this.assetLoader,
    required this.packsRoot,
    this.builtInAssets = defaultBuiltInAssets,
  });

  static const defaultBuiltInAssets = ['assets/content/topics/t01_hello.json'];

  final AssetLoader assetLoader;
  final Directory packsRoot;
  final List<String> builtInAssets;

  @override
  Future<TopicCatalog> loadAll() async {
    final issues = <String>[];
    final byId = <String, VideoTopic>{};

    for (final asset in builtInAssets) {
      try {
        final topic = VideoTopic.fromJson(jsonDecode(await assetLoader(asset)));
        final errors = TopicValidator.validate(topic);
        if (errors.isNotEmpty) {
          issues.add(
            'Chủ đề có sẵn "${p.basename(asset)}" không hợp lệ: ${errors.first}',
          );
          continue;
        }
        byId[topic.id] = topic;
      } on FormatException catch (e) {
        issues.add('Chủ đề có sẵn "${p.basename(asset)}" bị lỗi: ${e.message}');
      } catch (_) {
        issues.add('Không đọc được chủ đề có sẵn "${p.basename(asset)}".');
      }
    }

    final scan = await scanPacks(packsRoot);
    issues.addAll(scan.issues);
    // Q15: gói trùng id ghi đè bản built-in.
    for (final t in scan.topics) {
      byId[t.id] = t;
    }

    final topics = byId.values.toList()
      ..sort((a, b) {
        final c = a.order.compareTo(b.order);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    return TopicCatalog(topics: topics, issues: issues);
  }
}
