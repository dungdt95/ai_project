import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/m9_providers.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../data/games/kanji_wall.dart';
import 'game_tokens.dart';

/// Bức tường Kanji (M9.1): lưới mọi chữ của gói, tô màu theo mức nhớ (xám/vàng/xanh dương/xanh ngọc).
class KanjiWallScreen extends ConsumerStatefulWidget {
  const KanjiWallScreen({super.key, this.initialPackId});

  final String? initialPackId;

  @override
  ConsumerState<KanjiWallScreen> createState() => _KanjiWallScreenState();
}

class _KanjiWallScreenState extends ConsumerState<KanjiWallScreen> {
  String? _packId;

  @override
  void initState() {
    super.initState();
    _packId = widget.initialPackId;
  }

  @override
  Widget build(BuildContext context) {
    final packs = [
      for (final p in ref.watch(installedPacksProvider).asData?.value ?? const [])
        if (p.isEnabled) p,
    ];
    // Gói được chọn không còn (bị tắt/xoá) → quay về mọi gói.
    final pack = packs.any((p) => p.packId == _packId) ? _packId : null;
    final entries = ref.watch(kanjiWallEntriesProvider(pack));
    return Scaffold(
      appBar: AppBar(title: const Text('Bức tường Kanji')),
      body: Column(
        children: [
          if (packs.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: DropdownButton<String?>(
                key: const ValueKey('wall_pack'),
                isExpanded: true,
                value: pack,
                items: [
                  const DropdownMenuItem(value: null, child: Text('Tất cả gói đang bật')),
                  for (final p in packs) DropdownMenuItem(value: p.packId, child: Text(p.name)),
                ],
                onChanged: (v) => setState(() => _packId = v),
              ),
            ),
          Expanded(
            child: entries.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Không tải được Bức tường Kanji: $e')),
              data: (list) => list.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Chưa có chữ Kanji nào. Hãy nạp và bật một gói nội dung có Kanji.',
                          key: ValueKey('wall_empty'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : _Wall(entries: list),
            ),
          ),
        ],
      ),
    );
  }
}

class _Wall extends StatelessWidget {
  const _Wall({required this.entries});

  final List<KanjiWallEntry> entries;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final summary = KanjiWallSummary.of([for (final e in entries) e.tier]);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Column(
            spacing: 6,
            children: [
              Text(
                'Kanji: ${summary.remembered}/${summary.total} chữ đã nhớ',
                key: const ValueKey('wall_summary'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final t in KanjiTier.values)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: GameColors.tier(t, scheme),
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                        ),
                        Text('${t.label} (${summary.counts[t]})', style: Theme.of(context).textTheme.labelSmall),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 72,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: entries.length,
            itemBuilder: (context, i) {
              final e = entries[i];
              final bg = GameColors.tier(e.tier, scheme);
              return Semantics(
                label: '${e.character}: ${e.tier.label}',
                child: Material(
                  key: ValueKey('wall_tile_${e.uid}'),
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => context.push(Routes.kanji(e.uid)),
                    child: Center(
                      child: Text(e.character, style: TextStyle(fontSize: 30, color: GameColors.onColor(bg))),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
