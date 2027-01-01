import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/app_providers.dart';
import '../../data/models/general.dart';
import '../../data/models/team_lineup.dart';
import '../../domain/simulator/lineup_optimizer.dart';
import '../../domain/simulator/sim_models.dart';
import '../../services/ai/ai_client.dart';
import '../../services/ai/ai_game_assistant.dart';

class _OptimizeArgs {
  final List<OptimizerGeneralInput> ownedGenerals;
  final List<String> ownedTactics;
  final OptimizeMode mode;
  final Set<String> bannedGenerals;
  final List<SimTeamSpec> lockedTeams;
  final List<SimTeamSpec> pvpBenchmarks;
  final List<SimTeamSpec> npcBenchmarks;

  const _OptimizeArgs({
    required this.ownedGenerals,
    required this.ownedTactics,
    required this.mode,
    required this.bannedGenerals,
    required this.lockedTeams,
    required this.pvpBenchmarks,
    required this.npcBenchmarks,
  });
}

OptimizationOutput _runOptimizeInIsolate(_OptimizeArgs args) {
  return optimizeLineups(
    ownedGenerals: args.ownedGenerals,
    ownedTactics: args.ownedTactics,
    mode: args.mode,
    bannedGenerals: args.bannedGenerals,
    lockedTeams: args.lockedTeams,
    pvpBenchmarks: args.pvpBenchmarks,
    npcBenchmarks: args.npcBenchmarks,
    simRuns: 60,
  );
}

class AutoSuggestSheet extends ConsumerStatefulWidget {
  const AutoSuggestSheet({super.key});

  @override
  ConsumerState<AutoSuggestSheet> createState() => _AutoSuggestSheetState();
}

class _AutoSuggestSheetState extends ConsumerState<AutoSuggestSheet> {
  OptimizeMode _mode = OptimizeMode.hybrid;
  final Set<String> _banned = {};
  bool _running = false;
  String? _error;
  List<TeamLineup>? _previewTeams;
  List<double>? _previewWinRates;
  String? _summary;

  Future<void> _runOffline() async {
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final generals = await ref.read(ownedGeneralsProvider.future);
      final tactics = await ref.read(ownedTacticsProvider.future);
      final currentTeams = await ref.read(teamsProvider.future);
      final metaTeams = await ref.read(metaTeamsProvider.future);

      final locked = currentTeams
          .where((t) => t.isLocked)
          .map((t) => t.toSimTeamSpec())
          .toList();
      final pvpB = metaTeams
          .where((m) => m.category == 'PVP')
          .map((m) => m.toSimTeamSpec())
          .toList();
      final npcB = metaTeams
          .where((m) => m.category == 'NPC')
          .map((m) => m.toSimTeamSpec())
          .toList();
      final genInputs = generals
          .map(
            (g) => OptimizerGeneralInput(
              name: g.name,
              faction: g.faction,
              troopType: g.troopType,
              level: g.level,
              stars: g.stars,
              role: g.role,
              statFocus: g.statFocus,
            ),
          )
          .toList();
      final tacticNames = tactics.map((t) => t.name).toList();
      final bannedCopy = Set<String>.from(_banned);
      final modeCopy = _mode;

      final out = await compute(
        _runOptimizeInIsolate,
        _OptimizeArgs(
          ownedGenerals: genInputs,
          ownedTactics: tacticNames,
          mode: modeCopy,
          bannedGenerals: bannedCopy,
          lockedTeams: locked,
          pvpBenchmarks: pvpB,
          npcBenchmarks: npcB,
        ),
      );

      if (!mounted) return;
      final lineups = <TeamLineup>[];
      final wrs = <double>[];
      for (var i = 0; i < out.teams.length; i++) {
        final r = out.teams[i];
        lineups.add(
          TeamLineup(
            slotIndex: i + 1,
            name: r.team.name,
            role: r.roleLabel,
            formation: r.team.formation,
            isLocked: r.isLocked,
            units: [
              for (final u in r.team.units)
                TeamUnitSlot(
                  generalName: u.name,
                  pos: u.pos,
                  statFocus: u.statFocus,
                  tactics: u.tactics,
                  thaoLuoc: u.thaoLuoc,
                ),
            ],
          ),
        );
        wrs.add(r.avgWinRate);
      }

      setState(() {
        _previewTeams = lineups;
        _previewWinRates = wrs;
        _summary = out.summary;
      });
    } catch (e) {
      if (!mounted) return;
      setState(
          () => _error = 'Không thể chạy tối ưu đội hình. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _runGeminiAi() async {
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final client = await ref.read(aiConfigServiceProvider).createClient();
      final generals = await ref.read(ownedGeneralsProvider.future);
      final tactics = await ref.read(ownedTacticsProvider.future);
      final currentTeams = await ref.read(teamsProvider.future);
      final locked = currentTeams.where((t) => t.isLocked).toList();

      final modeLabel = switch (_mode) {
        OptimizeMode.pvp => 'PVP (ưu tiên tối đa đội đánh người chơi)',
        OptimizeMode.npc => 'NPC (đánh đất tài nguyên & công thành)',
        OptimizeMode.hybrid => 'Hybrid (2 chủ lực PVP + 3 hỗ trợ/NPC)',
      };

      final assistant = AiGameAssistant(client);
      final suggested = await assistant.suggestTeams(
        ownedGenerals: generals,
        ownedTactics: tactics,
        modeLabel: modeLabel,
        bannedGenerals: _banned,
        lockedTeams: locked,
      );

      if (!mounted) return;
      setState(() {
        _previewTeams = suggested;
        _previewWinRates = null;
        _summary =
            'Gemini Free đề xuất ${suggested.length} đội (từ dữ liệu thô, không neo đội cũ).';
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() =>
          _error = 'Lỗi khi gọi Gemini Free. Bạn vẫn có thể dùng nút Offline.');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _applyPreview() async {
    final preview = _previewTeams;
    if (preview == null || preview.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Áp dụng đội hình mới?'),
        content: const Text(
          'Thao tác này sẽ thay thế danh sách đội hình hiện tại bằng phương án đề xuất.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Áp dụng'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(teamRepoProvider).replaceAllTeams(preview);
    bumpDataVersion(ref);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final generals =
        ref.watch(ownedGeneralsProvider).valueOrNull ?? const <General>[];
    final teams = ref.watch(teamsProvider).valueOrNull ?? const <TeamLineup>[];
    final lockedCount = teams.where((t) => t.isLocked).length;
    final scheme = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      maxChildSize: 0.96,
      builder: (context, scrollCtrl) {
        return ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Đề xuất Đội hình Thông minh',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Đang LOCK $lockedCount đội · BAN ${_banned.length} tướng · 0 trùng lặp.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            SegmentedButton<OptimizeMode>(
              segments: const [
                ButtonSegment(
                    value: OptimizeMode.hybrid, label: Text('2+3 Hybrid')),
                ButtonSegment(value: OptimizeMode.pvp, label: Text('Full PVP')),
                ButtonSegment(value: OptimizeMode.npc, label: Text('Full NPC')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 14),
            const Text(
              'Cấm tướng (BAN — chạm để loại khỏi danh sách xếp):',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in generals.take(25))
                  FilterChip(
                    label: Text(g.name, style: const TextStyle(fontSize: 12)),
                    selected: _banned.contains(g.name),
                    selectedColor: scheme.errorContainer,
                    onSelected: (sel) {
                      setState(() {
                        if (sel) {
                          _banned.add(g.name);
                        } else {
                          _banned.remove(g.name);
                        }
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _running ? null : _runOffline,
                    icon: const Icon(Icons.memory),
                    label: const Text('Xếp Offline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _running ? null : _runGeminiAi,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Hỏi Gemini Free'),
                  ),
                ),
              ],
            ),
            if (_running) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              const Center(
                  child: Text('Đang tính toán & chấm điểm Monte Carlo...')),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(_error!,
                    style: TextStyle(color: scheme.onErrorContainer)),
              ),
            ],
            if (_previewTeams != null) ...[
              const SizedBox(height: 16),
              if (_summary != null)
                Text(
                  _summary!,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              const SizedBox(height: 8),
              for (var i = 0; i < _previewTeams!.length; i++)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                      _previewTeams![i].name,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: Text(
                      '${_previewTeams![i].formation} · ${_previewTeams![i].units.map((u) => '${u.generalName} (${u.tactics.join(', ')})').join(' | ')}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: _previewWinRates != null
                        ? Chip(
                            label: Text(
                              '${_previewWinRates![i]}%',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          )
                        : null,
                  ),
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _applyPreview,
                icon: const Icon(Icons.check),
                label: const Text('Áp dụng đội hình này'),
              ),
            ],
          ],
        );
      },
    );
  }
}
