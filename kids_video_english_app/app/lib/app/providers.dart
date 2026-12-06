import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/media_resolver.dart';
import '../data/pack_installer.dart';
import '../data/progress_storage.dart';
import '../data/topic_repository.dart';
import '../domain/models/topic_progress.dart';
import '../domain/models/video_topic.dart';
import '../services/pack_file_picker.dart';
import '../services/screen_awake.dart';
import '../services/video_player_gateway.dart';

const progressBoxName = 'progress';

/// Khởi tạo Hive ở thư mục tài liệu của app (gọi trong `main` trước `runApp`).
Future<void> initHive() async {
  final dir = await getApplicationDocumentsDirectory();
  Hive.init(p.join(dir.path, 'hive'));
}

/// `<appDocDir>/packs`.
final packsRootProvider = FutureProvider<Directory>((ref) async {
  final dir = await getApplicationDocumentsDirectory();
  return Directory(p.join(dir.path, 'packs'));
});

final progressBoxProvider = FutureProvider<Box<Map>>(
  (ref) => Hive.openBox<Map>(progressBoxName),
);

final progressStorageProvider = FutureProvider<ProgressStorage>((ref) async {
  final box = await ref.watch(progressBoxProvider.future);
  return HiveProgressStorage(box);
});

/// Tăng sau mỗi lần ghi dữ liệu (nạp/gỡ gói, ghi tiến độ) để các provider phụ thuộc tải lại.
class DataVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

void bumpDataVersion(WidgetRef ref) =>
    ref.read(dataVersionProvider.notifier).bump();

/// Dùng khi đang ở trong provider/notifier.
void bumpDataVersionFromRef(Ref ref) =>
    ref.read(dataVersionProvider.notifier).bump();

final topicRepositoryProvider = FutureProvider<TopicRepository>((ref) async {
  final root = await ref.watch(packsRootProvider.future);
  return DefaultTopicRepository(
    assetLoader: rootBundle.loadString,
    packsRoot: root,
  );
});

final packInstallerProvider = FutureProvider<PackInstaller>((ref) async {
  final root = await ref.watch(packsRootProvider.future);
  return PackInstaller(root);
});

final mediaResolverProvider = Provider<MediaResolver>(
  (ref) => const MediaResolver(),
);

final topicsProvider = FutureProvider<TopicCatalog>((ref) async {
  ref.watch(dataVersionProvider);
  final repo = await ref.watch(topicRepositoryProvider.future);
  return repo.loadAll();
});

final allProgressProvider = FutureProvider<Map<String, TopicProgress>>((
  ref,
) async {
  ref.watch(dataVersionProvider);
  final storage = await ref.watch(progressStorageProvider.future);
  return storage.all();
});

/// Nhà máy tạo trình phát video; test override bằng fake.
final videoPlayerGatewayFactoryProvider = Provider<VideoPlayerGatewayFactory>(
  (ref) =>
      (source) => PluginVideoPlayerGateway(source),
);

/// Bộ chọn file gói chủ đề; test override bằng fake.
final packFilePickerProvider = Provider<PackFilePicker>(
  (ref) => const PluginPackFilePicker(),
);

/// Các gói đã nạp (làm mới theo [dataVersionProvider]).
final installedPacksProvider = FutureProvider<List<VideoTopic>>((ref) async {
  ref.watch(dataVersionProvider);
  final installer = await ref.watch(packInstallerProvider.future);
  return installer.listInstalled();
});

/// Giữ màn hình sáng khi xem video; test override bằng fake.
final screenAwakeProvider = Provider<ScreenAwake>(
  (ref) => const WakelockScreenAwake(),
);
