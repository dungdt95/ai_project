import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_info.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_themes.dart';
import '../../core/utils/text_normalizer.dart';
import '../../data/models/gear_item.dart';
import '../../data/models/general.dart';
import '../../data/models/horse_item.dart';
import '../../data/models/tactic.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showAddItemDialog() async {
    final tabIdx = _tabCtrl.index;
    final nameCtrl = TextEditingController();
    final extraCtrl = TextEditingController();
    var selectedFaction = 'Ngô';
    var selectedTroop = 'Thương';
    var selectedRarity = 'Cam';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(switch (tabIdx) {
            0 => 'Thêm Tướng sở hữu',
            1 => 'Thêm Chiến pháp sở hữu',
            2 => 'Thêm Trang bị',
            3 => 'Thêm Ngựa',
            _ => 'Thêm Chiến pháp Địch',
          }),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Tên'),
                ),
                const SizedBox(height: 10),
                if (tabIdx == 0) ...[
                  DropdownButtonFormField<String>(
                    initialValue: selectedFaction,
                    decoration: const InputDecoration(labelText: 'Phe'),
                    items: [
                      for (final f in kFactions)
                        DropdownMenuItem(value: f, child: Text(f)),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedFaction = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedTroop,
                    decoration: const InputDecoration(labelText: 'Binh chủng'),
                    items: [
                      for (final t in kTroopTypes)
                        DropdownMenuItem(value: t, child: Text(t)),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedTroop = v);
                    },
                  ),
                ] else ...[
                  DropdownButtonFormField<String>(
                    initialValue: selectedRarity,
                    decoration: const InputDecoration(labelText: 'Phẩm chất'),
                    items: const [
                      DropdownMenuItem(value: 'Cam', child: Text('Cam')),
                      DropdownMenuItem(value: 'Tím', child: Text('Tím')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedRarity = v);
                    },
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: extraCtrl,
                  decoration: InputDecoration(
                    labelText: tabIdx == 2 || tabIdx == 3
                        ? 'Đặc kỹ (nếu có)'
                        : 'Mô tả / Chiến pháp gốc',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );

    final name = nameCtrl.text.trim();
    final extra = extraCtrl.text.trim();
    nameCtrl.dispose();
    extraCtrl.dispose();

    if (saved != true || name.isEmpty || !mounted) return;
    final repo = ref.read(inventoryRepoProvider);
    switch (tabIdx) {
      case 0:
        await repo.upsertGeneral(
          General(
            name: name,
            faction: selectedFaction,
            troopType: selectedTroop,
            signatureTactic: extra,
          ),
        );
      case 1:
        await repo.upsertTactic(
          Tactic(name: name, rarity: selectedRarity, effect: extra),
        );
      case 2:
        await repo.upsertGear(
          GearItem(name: name, rarity: selectedRarity, special: extra),
        );
      case 3:
        await repo.upsertHorse(
          HorseItem(name: name, rarity: selectedRarity, special: extra),
        );
      default:
        await repo.upsertTactic(
          Tactic(name: name, rarity: 'Địch', effect: extra, isOwned: false),
        );
    }
    bumpDataVersion(ref);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kho Đồ & Từ Điển'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(98),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText:
                        'Tìm không dấu (vd: truong phi, pha tran, cuu chu)...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
              TabBar(
                controller: _tabCtrl,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(text: 'Tướng'),
                  Tab(text: 'Chiến pháp'),
                  Tab(text: 'Trang bị'),
                  Tab(text: 'Ngựa'),
                  Tab(text: 'Từ điển Địch'),
                ],
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.small(
        tooltip: 'Thêm mới vào kho',
        onPressed: _showAddItemDialog,
        child: const Icon(Icons.add),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          _GeneralsTab(query: _query),
          _TacticsTab(query: _query, isOwned: true),
          _GearsTab(query: _query),
          _HorsesTab(query: _query),
          _EnemyDictTab(query: _query),
        ],
      ),
    );
  }
}

class _GeneralsTab extends ConsumerWidget {
  final String query;
  const _GeneralsTab({required this.query});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ownedGeneralsProvider);
    final scheme = Theme.of(context).colorScheme;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Lỗi tải danh sách tướng.')),
      data: (items) {
        final filtered = items
            .where(
              (g) =>
                  normalizedContains(g.name, query) ||
                  normalizedContains(g.faction, query) ||
                  normalizedContains(g.signatureTactic, query),
            )
            .toList();
        if (filtered.isEmpty) {
          return const Center(child: Text('Không tìm thấy tướng phù hợp.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(10),
          itemCount: filtered.length,
          itemBuilder: (_, i) {
            final g = filtered[i];
            final col = factionColor(g.faction, scheme);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: col.withValues(alpha: 0.16),
                  child: Text(
                    g.faction.isNotEmpty ? g.faction[0] : '?',
                    style: TextStyle(color: col, fontWeight: FontWeight.bold),
                  ),
                ),
                title: Text(
                  '${g.name} · Lv${g.level}${g.stars > 0 ? ' (★${g.stars})' : ''}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: Text(
                  '${g.troopType} · ${g.signatureTactic}\n${g.signatureDesc}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _TacticsTab extends ConsumerWidget {
  final String query;
  final bool isOwned;
  const _TacticsTab({required this.query, required this.isOwned});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allTacticsProvider);
    final scheme = Theme.of(context).colorScheme;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Lỗi tải chiến pháp.')),
      data: (items) {
        final filtered = items
            .where((t) => t.isOwned == isOwned)
            .where(
              (t) =>
                  normalizedContains(t.name, query) ||
                  normalizedContains(t.type, query) ||
                  normalizedContains(t.effect, query),
            )
            .toList();
        if (filtered.isEmpty) {
          return const Center(
              child: Text('Không tìm thấy chiến pháp phù hợp.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(10),
          itemCount: filtered.length,
          itemBuilder: (_, i) {
            final t = filtered[i];
            final badgeColor = t.rarity == 'Cam'
                ? const Color(0xFFD97706)
                : (t.rarity == 'Tím' ? const Color(0xFF7E22CE) : scheme.error);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                    Text(
                      '${t.rarity} · ${t.type} · ${t.rate}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: badgeColor,
                      ),
                    ),
                  ],
                ),
                subtitle: Text(t.effect, style: const TextStyle(fontSize: 12)),
              ),
            );
          },
        );
      },
    );
  }
}

class _GearsTab extends ConsumerWidget {
  final String query;
  const _GearsTab({required this.query});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(gearsProvider);
    final scheme = Theme.of(context).colorScheme;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Lỗi tải trang bị.')),
      data: (items) {
        final filtered = items
            .where(
              (g) =>
                  normalizedContains(g.name, query) ||
                  normalizedContains(g.special, query) ||
                  normalizedContains(g.equippedBy, query),
            )
            .toList();
        if (filtered.isEmpty) {
          return const Center(child: Text('Không tìm thấy trang bị phù hợp.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(10),
          itemCount: filtered.length,
          itemBuilder: (_, i) {
            final g = filtered[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(g.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(
                  '${g.stat1Name} +${g.stat1Value} · ${g.stat2Name} +${g.stat2Value}${g.special.isNotEmpty ? ' · Đặc kỹ: ${g.special}' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: g.equippedBy.isNotEmpty
                    ? Chip(
                        label: Text(g.equippedBy,
                            style: const TextStyle(fontSize: 11)),
                        backgroundColor: scheme.secondaryContainer,
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}

class _HorsesTab extends ConsumerWidget {
  final String query;
  const _HorsesTab({required this.query});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(horsesProvider);
    final scheme = Theme.of(context).colorScheme;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Lỗi tải kho ngựa.')),
      data: (items) {
        final filtered = items
            .where(
              (h) =>
                  normalizedContains(h.name, query) ||
                  normalizedContains(h.special, query) ||
                  normalizedContains(h.equippedBy, query),
            )
            .toList();
        if (filtered.isEmpty) {
          return const Center(child: Text('Không tìm thấy ngựa phù hợp.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(10),
          itemCount: filtered.length,
          itemBuilder: (_, i) {
            final h = filtered[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(h.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(
                  '${h.stat1Name} +${h.stat1Value} · ${h.stat2Name} +${h.stat2Value}${h.special.isNotEmpty ? ' · Đặc kỹ: ${h.special}' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: h.equippedBy.isNotEmpty
                    ? Chip(
                        label: Text(h.equippedBy,
                            style: const TextStyle(fontSize: 11)),
                        backgroundColor: scheme.secondaryContainer,
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}

class _EnemyDictTab extends ConsumerWidget {
  final String query;
  const _EnemyDictTab({required this.query});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final generalsAsync = ref.watch(allGeneralsProvider);
    final tacticsAsync = ref.watch(allTacticsProvider);
    if (generalsAsync.isLoading || tacticsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final enemyGenerals = (generalsAsync.valueOrNull ?? const <General>[])
        .where((g) => !g.isOwned)
        .where((g) =>
            normalizedContains(g.name, query) ||
            normalizedContains(g.signatureTactic, query))
        .toList();
    final enemyTactics = (tacticsAsync.valueOrNull ?? const <Tactic>[])
        .where((t) => !t.isOwned)
        .where((t) =>
            normalizedContains(t.name, query) ||
            normalizedContains(t.effect, query))
        .toList();

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Text(
            'Tướng Địch Meta (Chưa sở hữu — tách riêng khỏi kho)',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        for (final g in enemyGenerals)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Text('${g.name} (${g.faction} · ${g.troopType})'),
              subtitle: Text('${g.signatureTactic}: ${g.signatureDesc}'),
            ),
          ),
        const SizedBox(height: 10),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Text(
            'Chiến Pháp Địch (Chưa sở hữu)',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        for (final t in enemyTactics)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Text('${t.name} (${t.type} · ${t.rate})'),
              subtitle: Text(t.effect),
            ),
          ),
      ],
    );
  }
}
