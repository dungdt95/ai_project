import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/app_providers.dart';
import '../../data/models/meta_team.dart';
import '../../data/models/tactical_note.dart';
import 'settings_tab.dart';

class IntelScreen extends ConsumerStatefulWidget {
  const IntelScreen({super.key});

  @override
  ConsumerState<IntelScreen> createState() => _IntelScreenState();
}

class _IntelScreenState extends ConsumerState<IntelScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _showAddNoteDialog() async {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    var category = 'Khắc Chế';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Thêm Ghi chú Chiến thuật'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Tiêu đề ngắn'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Phân loại'),
                  items: const [
                    DropdownMenuItem(
                        value: 'Khắc Chế', child: Text('Khắc Chế')),
                    DropdownMenuItem(
                        value: 'Bẫy Cơ Chế', child: Text('Bẫy Cơ Chế')),
                    DropdownMenuItem(
                        value: 'Meta Server', child: Text('Meta Server')),
                    DropdownMenuItem(
                        value: 'Trang Bị & Ngựa',
                        child: Text('Trang Bị & Ngựa')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => category = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: contentCtrl,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(labelText: 'Nội dung rút ra'),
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

    final title = titleCtrl.text.trim();
    final content = contentCtrl.text.trim();
    titleCtrl.dispose();
    contentCtrl.dispose();

    if (ok != true || title.isEmpty || !mounted) return;
    await ref.read(intelRepoProvider).saveNote(
          TacticalNote(title: title, category: category, content: content),
        );
    bumpDataVersion(ref);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chiến Báo & Cài Đặt'),
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Ghi Chú'),
            Tab(text: 'Meta Server'),
            Tab(text: 'Chiến Báo'),
            Tab(text: 'Cài Đặt AI'),
          ],
        ),
      ),
      floatingActionButton: AnimatedBuilder(
        animation: _tabCtrl,
        builder: (_, __) {
          if (_tabCtrl.index != 0) return const SizedBox.shrink();
          return FloatingActionButton.small(
            tooltip: 'Thêm ghi chú chiến thuật',
            onPressed: _showAddNoteDialog,
            child: const Icon(Icons.add),
          );
        },
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: const [
          _NotesSubTab(),
          _MetaTeamsSubTab(),
          _BattleReportsSubTab(),
          SettingsTab(),
        ],
      ),
    );
  }
}

class _NotesSubTab extends ConsumerWidget {
  const _NotesSubTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesAsync = ref.watch(tacticalNotesProvider);
    final scheme = Theme.of(context).colorScheme;
    return notesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Lỗi tải ghi chú.')),
      data: (notes) {
        if (notes.isEmpty) {
          return const Center(child: Text('Chưa có ghi chú chiến thuật nào.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 72),
          itemCount: notes.length,
          itemBuilder: (ctx, i) {
            final n = notes[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Row(
                  children: [
                    if (n.isPinned)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(Icons.push_pin,
                            size: 16, color: scheme.primary),
                      ),
                    Expanded(
                      child: Text(
                        n.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('[${n.category}] ${n.content}',
                      style: const TextStyle(fontSize: 12.5)),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) async {
                    if (n.id == null) return;
                    if (action == 'pin') {
                      await ref
                          .read(intelRepoProvider)
                          .saveNote(n.copyWith(isPinned: !n.isPinned));
                      bumpDataVersion(ref);
                    } else if (action == 'delete') {
                      final ok = await _confirmDelete(ctx, 'Xóa ghi chú này?');
                      if (ok == true) {
                        await ref.read(intelRepoProvider).deleteNote(n.id!);
                        bumpDataVersion(ref);
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'pin',
                      child: Text(n.isPinned ? 'Bỏ ghim' : 'Ghim lên đầu'),
                    ),
                    const PopupMenuItem(value: 'delete', child: Text('Xóa')),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _MetaTeamsSubTab extends ConsumerWidget {
  const _MetaTeamsSubTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(metaTeamsProvider);
    final scheme = Theme.of(context).colorScheme;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Lỗi tải đội Meta Server.')),
      data: (items) {
        final pvp = items.where((m) => m.category == 'PVP').toList();
        final npc = items.where((m) => m.category == 'NPC').toList();
        return ListView(
          padding: const EdgeInsets.all(10),
          children: [
            Text(
              'Top Meta PvP Server (${pvp.length}/8 — nạp thẳng vào Bộ Mô Phỏng)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            for (final m in pvp) _metaCard(context, ref, m, scheme),
            const SizedBox(height: 12),
            Text(
              'Đội Mẫu Đất NPC (${npc.length})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            for (final m in npc) _metaCard(context, ref, m, scheme),
          ],
        );
      },
    );
  }

  Widget _metaCard(
    BuildContext context,
    WidgetRef ref,
    MetaTeam m,
    ColorScheme scheme,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(m.name,
            style:
                const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        subtitle: Text(
          '${m.formation} · ${m.units.map((u) => '${u.generalName} (${u.tactics.join(', ')})').join(' | ')}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: m.id != null
            ? IconButton(
                icon:
                    Icon(Icons.delete_outline, size: 20, color: scheme.outline),
                onPressed: () async {
                  final ok = await _confirmDelete(
                      context, 'Xóa đội Meta "${m.name}"?');
                  if (ok == true) {
                    await ref.read(intelRepoProvider).deleteMetaTeam(m.id!);
                    bumpDataVersion(ref);
                  }
                },
              )
            : null,
      ),
    );
  }
}

class _BattleReportsSubTab extends ConsumerWidget {
  const _BattleReportsSubTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(battleReportsProvider);
    final scheme = Theme.of(context).colorScheme;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Lỗi tải nhật ký chiến báo.')),
      data: (reports) {
        if (reports.isEmpty) {
          return const Center(
            child: Text('Chưa có chiến báo. Vào Tab Quét Ảnh AI để thêm!'),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(10),
          itemCount: reports.length,
          itemBuilder: (ctx, i) {
            final r = reports[i];
            final isWin = r.result == 'win';
            final badgeColor = isWin
                ? const Color(0xFF15803D)
                : (r.result == 'draw' ? const Color(0xFFD97706) : scheme.error);
            final badgeLabel =
                isWin ? 'THẮNG' : (r.result == 'draw' ? 'HÒA' : 'THUA');
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: badgeColor.withValues(alpha: 0.15),
                  child: Text(
                    badgeLabel[0],
                    style: TextStyle(
                        color: badgeColor, fontWeight: FontWeight.bold),
                  ),
                ),
                title: Text(
                  '${r.myTeam} vs ${r.enemyTeam}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                subtitle: Text(
                  '${r.date}${r.enemyPlayer.isNotEmpty ? ' · ${r.enemyPlayer}' : ''} · Quân: ${r.myTroopsLeft} vs ${r.enemyTroopsLeft} · +${r.merit} CT\n${r.lesson}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: r.id != null
                    ? IconButton(
                        icon: Icon(Icons.delete_outline,
                            size: 20, color: scheme.outline),
                        onPressed: () async {
                          final ok =
                              await _confirmDelete(ctx, 'Xóa chiến báo này?');
                          if (ok == true) {
                            await ref
                                .read(intelRepoProvider)
                                .deleteBattleReport(r.id!);
                            bumpDataVersion(ref);
                          }
                        },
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

Future<bool?> _confirmDelete(BuildContext context, String message) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Xác nhận xóa'),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Xóa'),
        ),
      ],
    ),
  );
}
