import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../app/m6_providers.dart';
import '../../../app/m9_providers.dart';
import '../../../app/providers.dart';
import '../../../app/router.dart';

/// Khối tiến độ (M6.7): mỗi gói đang bật một thanh % = mục đã vào ôn tập / tổng mục.
class PackProgressCard extends ConsumerWidget {
  const PackProgressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(installedPacksProvider).asData?.value ?? const [];
    final progress = ref.watch(packProgressProvider).asData?.value ?? const [];
    final kanji = ref.watch(kanjiWallSummaryProvider).asData?.value ?? const {};
    final text = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('home_pack_progress'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text('Tiến độ học', style: text.titleSmall),
            if (packs.isEmpty)
              const Text('Chưa có gói nội dung nào. Hãy nạp gói .jpack để bắt đầu.')
            else if (progress.isEmpty)
              Text('Đã cài ${packs.length} gói, chưa có gói nào đang bật.')
            else
              for (final p in progress)
                Column(
                  key: ValueKey('pack_progress_${p.packId}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(p.name, overflow: TextOverflow.ellipsis)),
                        Text('${(p.fraction * 100).round()}% · ${p.done}/${p.total} mục'),
                      ],
                    ),
                    LinearProgressIndicator(value: p.fraction, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                    if (kanji[p.packId] case final k? when k.total > 0)
                      InkWell(
                        key: ValueKey('pack_kanji_${p.packId}'),
                        onTap: () => context.push(Routes.kanjiWall(packId: p.packId)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            'Kanji: ${k.remembered}/${k.total} chữ đã nhớ',
                            style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.primary),
                          ),
                        ),
                      ),
                  ],
                ),
          ],
        ),
      ),
    );
  }
}
