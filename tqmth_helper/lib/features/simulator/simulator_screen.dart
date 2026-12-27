import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/app_providers.dart';
import '../../data/models/gear_item.dart';
import '../../data/models/general.dart';
import '../../data/models/horse_item.dart';
import '../../data/models/meta_team.dart';
import '../../data/models/tactic.dart';
import '../../data/models/team_lineup.dart';
import '../../domain/simulator/combat_engine.dart';
import '../../domain/simulator/sim_models.dart';

class SimulatorScreen extends ConsumerStatefulWidget {
  const SimulatorScreen({super.key});

  @override
  ConsumerState<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends ConsumerState<SimulatorScreen> {
  int _selectedTeamIndex = 0;
  String _mode = 'PVP';
  int _runs = 200;
  int _gauntletLen = 3;
  bool _isRunning = false;
  String? _error;
  TeamSimulationReport? _report;
  List<GridSearchEntry>? _gridResults;

  // Grid Search controls
  int _gridUnitIdx = 2;
  int _gridTacticSlot = 1;

  SimTeamSpec _buildSimSpec(TeamLineup team) {
    final generals =
        ref.read(allGeneralsProvider).valueOrNull ?? const <General>[];
    final gears = ref.read(gearsProvider).valueOrNull ?? const <GearItem>[];
    final horses = ref.read(horsesProvider).valueOrNull ?? const <HorseItem>[];
    return team.toSimTeamSpec(
      generalMap: {for (final g in generals) g.name: g},
      gearMap: {for (final g in gears) g.name: g},
      horseMap: {for (final h in horses) h.name: h},
    );
  }

  List<SimTeamSpec> _getBenchmarks() {
    final metas = ref.read(metaTeamsProvider).valueOrNull ?? const <MetaTeam>[];
    return metas
        .where((m) => m.category == _mode)
        .map((m) => m.toSimTeamSpec())
        .toList();
  }

  Future<void> _runSimulation(TeamLineup team) async {
    setState(() {
      _isRunning = true;
      _error = null;
      _gridResults = null;
    });
    try {
      final teamSpec = _buildSimSpec(team);
      final benchmarks = _getBenchmarks();
      final runs = _runs;
      final mode = _mode;
      final gauntlet = _gauntletLen;

      final res = await Isolate.run(
        () => simulateAgainstBenchmarks(
          teamSpec,
          benchmarks,
          runs: runs,
          mode: mode,
          gauntletLen: gauntlet,
        ),
      );
      if (!mounted) return;
      setState(() => _report = res);
    } catch (_) {
      if (!mounted) return;
      setState(
          () => _error = 'Lỗi khi chạy mô phỏng. Hãy kiểm tra lại đội hình.');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _runGridSearch(TeamLineup team) async {
    setState(() {
      _isRunning = true;
      _error = null;
    });
    try {
      final teamSpec = _buildSimSpec(team);
      final benchmarks = _getBenchmarks();
      final ownedTactics =
          ref.read(ownedTacticsProvider).valueOrNull ?? const <Tactic>[];
      final candidates = ownedTactics
          .where((t) =>
              t.rarity == 'Cam' ||
              t.name == 'Thần Linh Giúp Sức' ||
              t.name == 'Né Tránh Nhuệ Khí' ||
              t.name == 'Đúc Giáp Hạ Khiên')
          .map((t) => t.name)
          .take(12)
          .toList();
      final unitIdx = _gridUnitIdx.clamp(0, teamSpec.units.length - 1);
      final slotIdx = _gridTacticSlot;
      final mode = _mode;

      final res = await Isolate.run(
        () => runTacticGridSearch(
          baseTeam: teamSpec,
          unitIndex: unitIdx,
          tacticSlotIndex: slotIdx,
          candidates: candidates,
          benchmarks: benchmarks,
          runs: 100,
          mode: mode,
        ),
      );
      if (!mounted) return;
      setState(() => _gridResults = res);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Lỗi khi chạy Auto-Grid Search.');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teamsAsync = ref.watch(teamsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Mô Phỏng Monte Carlo 8 Hiệp')),
      body: teamsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: FilledButton(
            onPressed: () => bumpDataVersion(ref),
            child: const Text('Tải lại dữ liệu'),
          ),
        ),
        data: (teams) {
          if (teams.isEmpty) {
            return const Center(child: Text('Chưa có đội hình để mô phỏng.'));
          }
          final safeIdx = _selectedTeamIndex.clamp(0, teams.length - 1);
          final selectedTeam = teams[safeIdx];

          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<int>(
                        initialValue: safeIdx,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Chọn đội hình của bạn'),
                        items: [
                          for (var i = 0; i < teams.length; i++)
                            DropdownMenuItem(
                                value: i, child: Text(teams[i].name)),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _selectedTeamIndex = v;
                              _gridUnitIdx = 0;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(
                                    value: 'PVP', label: Text('PVP Meta')),
                                ButtonSegment(
                                    value: 'NPC', label: Text('Đất NPC')),
                              ],
                              selected: {_mode},
                              onSelectionChanged: (s) =>
                                  setState(() => _mode = s.first),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Số trận/kèo:',
                              style: TextStyle(fontSize: 12.5)),
                          for (final r in [100, 200, 500])
                            ChoiceChip(
                              label: Text('$r'),
                              selected: _runs == r,
                              onSelected: (_) => setState(() => _runs = r),
                            ),
                          const SizedBox(width: 8),
                          const Text('Liên chiến:',
                              style: TextStyle(fontSize: 12.5)),
                          for (final g in [0, 3, 5])
                            ChoiceChip(
                              label: Text(g == 0 ? 'Tắt' : '$g trận'),
                              selected: _gauntletLen == g,
                              onSelected: (_) =>
                                  setState(() => _gauntletLen = g),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isRunning
                              ? null
                              : () => _runSimulation(selectedTeam),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(
                            _isRunning
                                ? 'Đang chạy trên Isolate...'
                                : 'Chạy Mô Phỏng Offline',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Auto-Grid Search card
              Card(
                child: ExpansionTile(
                  title: const Text(
                    'Auto-Grid Search (Thử đổi 1 ô Chiến pháp)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Quét tự động 12 chiến pháp mạnh nhất & xếp hạng',
                    style: TextStyle(fontSize: 12),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _gridUnitIdx.clamp(
                                0, selectedTeam.units.length - 1),
                            isExpanded: true,
                            decoration:
                                const InputDecoration(labelText: 'Tướng'),
                            items: [
                              for (var i = 0;
                                  i < selectedTeam.units.length;
                                  i++)
                                DropdownMenuItem(
                                  value: i,
                                  child:
                                      Text(selectedTeam.units[i].generalName),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _gridUnitIdx = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _gridTacticSlot,
                            isExpanded: true,
                            decoration: const InputDecoration(
                                labelText: 'Ô Chiến pháp'),
                            items: const [
                              DropdownMenuItem(value: 0, child: Text('Ô 1')),
                              DropdownMenuItem(value: 1, child: Text('Ô 2')),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _gridTacticSlot = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        onPressed: _isRunning
                            ? null
                            : () => _runGridSearch(selectedTeam),
                        icon: const Icon(Icons.grid_on_rounded, size: 18),
                        label: const Text('Quét tổ hợp tối ưu'),
                      ),
                    ),
                    if (_gridResults != null) ...[
                      const SizedBox(height: 10),
                      for (var i = 0; i < _gridResults!.take(6).length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 13,
                            child: Text('#${i + 1}',
                                style: const TextStyle(fontSize: 11)),
                          ),
                          title: Text(
                            _gridResults![i].label,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          trailing: Text(
                            '${_gridResults![i].avgWinRate}%',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (_isRunning) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
              if (_report != null) ...[
                const SizedBox(height: 14),
                _ReportSummaryCard(report: _report!),
                const SizedBox(height: 8),
                for (final m in _report!.matchups)
                  _MatchupResultCard(result: m),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ReportSummaryCard extends StatelessWidget {
  final TeamSimulationReport report;

  const _ReportSummaryCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = report.gauntlet;
    return Card(
      color: scheme.primaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${report.teamName} (${report.mode} · ${report.runs} trận/kèo)',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  '${report.avgWinRate}%',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
            if (g != null) ...[
              const SizedBox(height: 8),
              Text(
                'Liên chiến ${g.streakLen} trận: TB thắng ${g.avgStreak}/${g.streakLen} · Quét sạch: ${g.fullSweepPct}% · Diệt địch TB: ${g.avgEnemyKilled} quân',
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w500),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MatchupResultCard extends StatelessWidget {
  final SimMatchupResult result;

  const _MatchupResultCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final warnings = result.warnings;
    final winFlex = (result.winRate * 10).round().clamp(0, 1000);
    final drawFlex = (result.drawRate * 10).round().clamp(0, 1000);
    final lossFlex = (result.lossRate * 10).round().clamp(0, 1000);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.opponent,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    if (winFlex > 0)
                      Expanded(
                          flex: winFlex,
                          child: Container(color: const Color(0xFF16A34A))),
                    if (drawFlex > 0)
                      Expanded(
                          flex: drawFlex,
                          child: Container(color: const Color(0xFFD97706))),
                    if (lossFlex > 0)
                      Expanded(
                          flex: lossFlex,
                          child: Container(color: const Color(0xFFDC2626))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Thắng ${result.winRate}% · Hòa ${result.drawRate}% · Thua ${result.lossRate}%',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
                Text(
                  'Quân TB: ${result.avgRemA} vs ${result.avgRemB}',
                  style:
                      TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            if (warnings.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final w in warnings)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        w,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
