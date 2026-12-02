import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/m9_providers.dart';
import '../../app/router.dart';
import '../../data/games/boss.dart';

/// Tiêu đề nhóm "Phần k" trong danh sách bài (cụm [bossClusterSize] bài liên tiếp của một gói).
class ClusterHeader extends StatelessWidget {
  const ClusterHeader({super.key, required this.packId, required this.index, required this.showPack, this.packName});

  final String packId;
  final int index;
  final bool showPack;
  final String? packName;

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('cluster_${packId}_$index'),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Text(
      showPack && packName != null ? '$packName · Phần $index' : 'Phần $index',
      style: Theme.of(context).textTheme.titleSmall,
    ),
  );
}

/// Lối vào Đấu Boss cuối mỗi cụm: hiện khoá/mở khoá/đã chinh phục theo tiến độ ôn tập.
class BossTile extends ConsumerWidget {
  const BossTile({super.key, required this.packId, required this.index});

  final String packId;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(bossStatusesProvider).asData?.value[bossScopeKey(packId, index)];
    if (status == null) return const SizedBox.shrink();
    final p = status.progress;
    final scheme = Theme.of(context).colorScheme;
    final (icon, subtitle) = status.conquered
        ? (Icons.verified, 'Đã chinh phục · bấm để đấu lại')
        : p.unlocked
        ? (Icons.sports_martial_arts, 'Sẵn sàng! Đúng từ $bossRatioPercent% là chinh phục')
        : (Icons.lock_outline, 'Khoá · ${p.done}/${p.total} mục đã vào ôn tập (cần $bossRatioPercent%)');
    return Card(
      key: ValueKey('boss_${packId}_$index'),
      color: status.conquered ? scheme.primaryContainer : null,
      child: ListTile(
        leading: Icon(icon),
        title: Text('Đấu Boss · ${status.cluster.title}'),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(Routes.boss(packId, index)),
      ),
    );
  }
}
