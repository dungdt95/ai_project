import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_info.dart';
import '../../core/constants/formations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_themes.dart';
import '../../core/utils/duplicate_checker.dart';
import '../../data/models/general.dart';
import '../../data/models/team_lineup.dart';
import 'auto_suggest_sheet.dart';
import 'team_editor_sheet.dart';

class TeamsScreen extends ConsumerWidget {
  const TeamsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teamsAsync = ref.watch(teamsProvider);
    final generalsAsync = ref.watch(allGeneralsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Đội Hình (5 Đạo)'),
        actions: [
          FilledButton.tonalIcon(
            onPressed: () => _openAutoSuggest(context),
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: const Text('Đề xuất'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: teamsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: scheme.error),
                const SizedBox(height: 12),
                const Text('Không tải được danh sách đội hình.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => bumpDataVersion(ref),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
        data: (teams) {
          if (teams.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.groups_outlined, size: 56, color: scheme.outline),
                  const SizedBox(height: 12),
                  const Text('Chưa có đội hình nào.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _openAutoSuggest(context),
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Tạo đội hình tự động'),
                  ),
                ],
              ),
            );
          }

          final generalMap = {
            for (final g in generalsAsync.valueOrNull ?? const <General>[])
              g.name: g,
          };
          final dupIssues = findDuplicateIssues([
            for (final t in teams)
              TeamRef(
                teamName: t.name,
                units: [
                  for (final u in t.units)
                    TeamUnitRef(
                      generalName: u.generalName,
                      tactics: u.tactics,
                      gearName: u.gearName,
                      horseName: u.horseName,
                    ),
                ],
              ),
          ]);

          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              if (dupIssues.isNotEmpty)
                _DuplicateBanner(issues: dupIssues)
              else
                _HealthyBanner(teamCount: teams.length),
              const SizedBox(height: 10),
              for (final team in teams)
                _TeamCard(
                  team: team,
                  generalMap: generalMap,
                  onToggleLock: () async {
                    if (team.id == null) return;
                    await ref
                        .read(teamRepoProvider)
                        .toggleLock(team.id!, !team.isLocked);
                    bumpDataVersion(ref);
                  },
                  onEdit: () => _openEditor(context, team),
                ),
            ],
          );
        },
      ),
    );
  }

  void _openEditor(BuildContext context, TeamLineup team) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TeamEditorSheet(team: team),
    );
  }

  void _openAutoSuggest(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const AutoSuggestSheet(),
    );
  }
}

class _HealthyBanner extends StatelessWidget {
  final int teamCount;
  const _HealthyBanner({required this.teamCount});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_outlined, color: scheme.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$teamCount đội hình sẵn sàng · 0 trùng lặp Tướng / Chiến pháp / Đồ / Ngựa',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DuplicateBanner extends StatelessWidget {
  final List<DuplicateIssue> issues;
  const _DuplicateBanner({required this.issues});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cảnh báo trùng lặp (${issues.length} mục)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final issue in issues.take(4))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '• ${issue.message}',
                style: TextStyle(fontSize: 12, color: scheme.onErrorContainer),
              ),
            ),
        ],
      ),
    );
  }
}

class _TeamCard extends StatelessWidget {
  final TeamLineup team;
  final Map<String, General> generalMap;
  final VoidCallback onToggleLock;
  final VoidCallback onEdit;

  const _TeamCard({
    required this.team,
    required this.generalMap,
    required this.onToggleLock,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final factions = [
      for (final u in team.units) generalMap[u.generalName]?.faction ?? '',
    ].where((e) => e.isNotEmpty).toList();
    final sameFaction = factions.length == 3 && factions.toSet().length == 1;
    final troopTypes = {
      for (final u in team.units) generalMap[u.generalName]?.troopType ?? '',
    }..remove('');
    final hasBinhGiao = troopTypes.length == 3;
    final formSpec = kFormations[team.formation];

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: team.slotIndex <= 2,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        title: Row(
          children: [
            Expanded(
              child: Text(
                team.name,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            IconButton(
              tooltip:
                  team.isLocked ? 'Đang LOCK khi đề xuất' : 'Khóa đội (LOCK)',
              icon: Icon(
                team.isLocked ? Icons.lock : Icons.lock_open_outlined,
                size: 20,
                color: team.isLocked ? scheme.primary : scheme.outline,
              ),
              onPressed: onToggleLock,
            ),
            IconButton(
              tooltip: 'Sửa đội hình',
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: onEdit,
            ),
          ],
        ),
        subtitle: Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            if (team.role.isNotEmpty)
              _Badge(label: team.role, color: scheme.secondary),
            if (sameFaction)
              _Badge(
                label: '3/3 ${factions.first}',
                color: factionColor(factions.first, scheme),
              ),
            if (hasBinhGiao)
              _Badge(label: 'Binh Giáo -5%', color: scheme.tertiary),
            _Badge(label: team.formation, color: scheme.primary),
          ],
        ),
        children: [
          const Divider(height: 16),
          // Mục 1 & 2: Trận hình & Vị trí
          if (formSpec != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.grid_view_rounded,
                      size: 16, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Trận ${formSpec.name}: ${formSpec.summary}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          // Mục 3, 4, 5: Từng tướng chi tiết
          for (final u in team.units)
            _UnitRow(unit: u, general: generalMap[u.generalName]),
          if (team.winMatchups.isNotEmpty || team.avoidMatchups.isNotEmpty) ...[
            const SizedBox(height: 8),
            if (team.winMatchups.isNotEmpty)
              _MatchupLine(
                icon: Icons.check_circle_outline,
                color: const Color(0xFF15803D),
                label: 'Kèo ăn chắc: ',
                text: team.winMatchups,
              ),
            if (team.avoidMatchups.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _MatchupLine(
                  icon: Icons.block_outlined,
                  color: scheme.error,
                  label: 'Kèo nên né: ',
                  text: team.avoidMatchups,
                ),
              ),
          ],
          if (team.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Ghi chú: ${team.notes}',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

class _UnitRow extends StatelessWidget {
  final TeamUnitSlot unit;
  final General? general;

  const _UnitRow({required this.unit, this.general});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final posLabel = unit.pos == 'front' ? 'Hàng Trước' : 'Hàng Sau';
    final posColor = unit.pos == 'front' ? scheme.primary : scheme.secondary;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Badge(label: posLabel, color: posColor),
              Text(
                '${unit.generalName}${general != null ? ' (${general!.troopType} · Lv${general!.level})' : ''}',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              Text(
                statFocusLabel(unit.statFocus),
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Binh pháp: ${general != null && general!.signatureTactic.isNotEmpty ? '${general!.signatureTactic} (Gốc) + ' : ''}${unit.tactics.join(' + ')}',
            style: const TextStyle(fontSize: 12.5),
          ),
          if (unit.thaoLuoc.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Thao lược: ${unit.thaoLuoc.join(' · ')}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          if (unit.gearName.isNotEmpty || unit.horseName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Đồ/Ngựa: ${unit.gearName.isEmpty ? '—' : unit.gearName}  |  ${unit.horseName.isEmpty ? '—' : unit.horseName}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

class _MatchupLine extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String text;

  const _MatchupLine({
    required this.icon,
    required this.color,
    required this.label,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: label,
                  style: TextStyle(
                      fontWeight: FontWeight.w600, color: color, fontSize: 12),
                ),
                TextSpan(text: text, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;

  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style:
            TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}
