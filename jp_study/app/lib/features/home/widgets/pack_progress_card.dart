import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/m6_providers.dart';
import '../../../app/providers.dart';

/// Khối tiến độ (M6.7): mỗi gói đang bật một thanh % = mục đã vào ôn tập / tổng mục.
class PackProgressCard extends ConsumerWidget {
  const PackProgressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(installedPacksProvider).asData?.value ?? const [];
    final progress = ref.watch(packProgressProvider).asData?.value ?? const [];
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
                  ],
                ),
          ],
        ),
      ),
    );
  }
}
