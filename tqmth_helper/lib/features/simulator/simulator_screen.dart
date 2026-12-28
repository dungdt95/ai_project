import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/formations.dart';
import '../../core/providers/app_providers.dart';
import '../../data/models/meta_team.dart';
import '../../data/models/team_lineup.dart';
import '../../domain/simulator/combat_engine.dart';
import '../../domain/simulator/sim_models.dart';

class _SimArgs {
  final SimTeamSpec team;
  final List<SimTeamSpec> benchmarks;
  final int runs;
  final String mode;
  final int gauntletLen;
  final Map<String, DynamicTacticSpec> customTactics;

  const _SimArgs({
    required this.team,
    required this.benchmarks,
    required this.runs,
    required this.mode,
    required this.gauntletLen,
    required this.customTactics,
  });
}

class _GridArgs {
  final SimTeamSpec baseTeam;
  final int unitIndex;
  final int tacticSlotIndex;
  final List<String> candidates;
  final List<SimTeamSpec> benchmarks;
  final String mode;
  final Map<String, DynamicTacticSpec> customTactics;

  const _GridArgs({
    required this.baseTeam,
    required this.unitIndex,
    required this.tacticSlotIndex,
    required this.candidates,
    required this.benchmarks,
    required this.mode,
    required this.customTactics,
  });
}

TeamSimulationReport _runSimIsolate(_SimArgs args) {
  return simulateAgainstBenchmarks(
    args.team,
    args.benchmarks,
    runs: args.runs,
    mode: args.mode,
    gauntletLen: args.gauntletLen,
    customTactics: args.customTactics,
  );
}

List<GridSearchEntry> _runGridIsolate(_GridArgs args) {
  return runTacticGridSearch(
    baseTeam: args.baseTeam,
    unitIndex: args.unitIndex,
    tacticSlotIndex: args.tacticSlotIndex,
    candidates: args.candidates,
    benchmarks: args.benchmarks,
    runs: 100,
    mode: args.mode,
    customTactics: args.customTactics,
  );
}

class SimulatorScreen extends ConsumerStatefulWidget {
  const SimulatorScreen({super.key});

  @override
  ConsumerState<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends ConsumerState<SimulatorScreen> {
  int _selectedTeamIndex = 0;
  String _mode = 'PVP';
  // 'all' | 'meta:<index>' | 'own:<slotIndex>' | 'custom'
  String _opponentKey = 'all';
  SimTeamSpec? _customOpponent;
  int _runs = 200;
  int _gauntletLen = 3;
  bool _allowEstimatedEnemy = false;
  bool _isRunning = false;
  String? _error;
  SimValidationResult? _validationBlock;
  TeamSimulationReport? _report;
  List<GridSearchEntry>? _gridResults;

  // Grid Search controls
  int _gridUnitIdx = 2;
  int _gridTacticSlot = 1;

  Future<SimTeamSpec> _buildSimSpecAsync(TeamLineup team) async {
    final generals = await ref.read(allGeneralsProvider.future);
    final gears = await ref.read(gearsProvider.future);
    final horses = await ref.read(horsesProvider.future);
    return team.toSimTeamSpec(
      generalMap: {for (final g in generals) g.name: g},
      gearMap: {for (final g in gears) g.name: g},
      horseMap: {for (final h in horses) h.name: h},
    );
  }

  Future<List<SimTeamSpec>> _resolveOpponents(List<TeamLineup> myTeams) async {
    final metas = await ref.read(metaTeamsProvider.future);
    final filteredMetas = metas
        .where((m) =>
            m.category == _mode || (_mode == 'PVP' && m.category == 'CUSTOM'))
        .toList();
    final benchmarkMetas = metas.where((m) => m.category == _mode).toList();
    final defaultList =
        _mode == 'NPC' ? kDefaultNpcBenchmarks : kDefaultPvpBenchmarks;

    if (_opponentKey == 'custom' && _customOpponent != null) {
      return [_customOpponent!];
    }
    if (_opponentKey.startsWith('meta:')) {
      final idx = int.tryParse(_opponentKey.substring(5)) ?? -1;
      if (idx >= 0 && idx < filteredMetas.length) {
        return [filteredMetas[idx].toSimTeamSpec()];
      }
    }
    if (_opponentKey.startsWith('own:')) {
      final slot = int.tryParse(_opponentKey.substring(4)) ?? -1;
      final match = myTeams.where((t) => t.slotIndex == slot).toList();
      if (match.isNotEmpty) {
        return [await _buildSimSpecAsync(match.first)];
      }
    }
    if (benchmarkMetas.isNotEmpty) {
      return [for (final m in benchmarkMetas) m.toSimTeamSpec()];
    }
    return defaultList;
  }

  Future<Map<String, DynamicTacticSpec>> _loadCustomTacticsAsync() async {
    final allTactics = await ref.read(allTacticsProvider.future);
    return {
      for (final t in allTactics)
        t.name.trim(): DynamicTacticSpec.fromDb(
          name: t.name.trim(),
          type: t.type,
          category: t.category,
          rate: t.rate,
          effect: t.effect,
        ),
    };
  }

  Future<void> _runSimulation(
      TeamLineup team, List<TeamLineup> allTeams) async {
    setState(() {
      _isRunning = true;
      _error = null;
      _validationBlock = null;
      _gridResults = null;
    });
    try {
      final teamSpec = await _buildSimSpecAsync(team);
      final benchmarks = await _resolveOpponents(allTeams);
      final customTactics = await _loadCustomTacticsAsync();
      final validation = validateSimulationInputs(
        teamSpec,
        benchmarks,
        customTactics: customTactics,
      );
      if (validation.hasHardBlocker ||
          (!validation.isStrictlyValid && !_allowEstimatedEnemy)) {
        if (!mounted) return;
        setState(() {
          _validationBlock = validation;
          _report = null;
        });
        return;
      }
      final res = await compute(
        _runSimIsolate,
        _SimArgs(
          team: teamSpec,
          benchmarks: benchmarks,
          runs: _runs,
          mode: _mode,
          gauntletLen: _gauntletLen,
          customTactics: customTactics,
        ),
      );
      if (!mounted) return;
      setState(() => _report = res);
    } catch (e, st) {
      debugPrint('Simulator error: $e\n$st');
      if (!mounted) return;
      setState(
        () => _error = 'Lỗi khi chạy mô phỏng. Hãy kiểm tra lại đội hình.',
      );
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _runGridSearch(
      TeamLineup team, List<TeamLineup> allTeams) async {
    setState(() {
      _isRunning = true;
      _error = null;
      _validationBlock = null;
    });
    try {
      final teamSpec = await _buildSimSpecAsync(team);
      final benchmarks = await _resolveOpponents(allTeams);
      final customTactics = await _loadCustomTacticsAsync();
      final validation = validateSimulationInputs(
        teamSpec,
        benchmarks,
        customTactics: customTactics,
      );
      if (validation.hasHardBlocker ||
          (!validation.isStrictlyValid && !_allowEstimatedEnemy)) {
        if (!mounted) return;
        setState(() => _validationBlock = validation);
        return;
      }
      final ownedTactics = await ref.read(ownedTacticsProvider.future);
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
      final res = await compute(
        _runGridIsolate,
        _GridArgs(
          baseTeam: teamSpec,
          unitIndex: unitIdx,
          tacticSlotIndex: _gridTacticSlot,
          candidates: candidates,
          benchmarks: benchmarks,
          mode: _mode,
          customTactics: customTactics,
        ),
      );
      if (!mounted) return;
      setState(() => _gridResults = res);
    } catch (e, st) {
      debugPrint('Grid search error: $e\n$st');
      if (!mounted) return;
      setState(() => _error = 'Lỗi khi chạy Auto-Grid Search.');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _openCustomOpponentSheet() async {
    final generals = await ref.read(allGeneralsProvider.future);
    final tactics = await ref.read(allTacticsProvider.future);
    if (!mounted) return;
    final picked =
        await showModalBottomSheet<({SimTeamSpec spec, bool saveAsMeta})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CustomOpponentSheet(
        initial: _customOpponent,
        generalNames: generals.map((g) => g.name).toList()..sort(),
        tacticNames: tactics.map((t) => t.name).toList()..sort(),
      ),
    );
    if (picked != null && mounted) {
      if (picked.saveAsMeta) {
        final meta = MetaTeam(
          name: picked.spec.name,
          category: _mode,
          formation: picked.spec.formation,
          units: [
            for (final u in picked.spec.units)
              TeamUnitSlot(
                generalName: u.name,
                pos: u.pos,
                statFocus: u.statFocus,
                tactics: u.tactics,
              ),
          ],
        );
        try {
          await ref.read(intelRepoProvider).saveMetaTeam(meta);
          bumpDataVersion(ref);
        } on FormatException {
          await ref.read(intelRepoProvider).saveMetaTeam(
                MetaTeam(
                  name: meta.name,
                  category: 'CUSTOM',
                  formation: meta.formation,
                  units: meta.units,
                ),
              );
          bumpDataVersion(ref);
        }
      }
      if (!mounted) return;
      setState(() {
        _customOpponent = picked.spec;
        _opponentKey = 'custom';
        _validationBlock = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final teamsAsync = ref.watch(teamsProvider);
    final metasAsync = ref.watch(metaTeamsProvider);
    // Keep inventory providers warm for instant spec building
    ref.watch(allGeneralsProvider);
    ref.watch(gearsProvider);
    ref.watch(horsesProvider);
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
          final allMetas = metasAsync.valueOrNull ?? const <MetaTeam>[];
          final metas = allMetas
              .where((m) =>
                  m.category == _mode ||
                  (_mode == 'PVP' && m.category == 'CUSTOM'))
              .toList();
          final benchmarkCount =
              allMetas.where((m) => m.category == _mode).length;

          // Build valid opponent dropdown items
          final opponentItems = <DropdownMenuItem<String>>[
            DropdownMenuItem(
              value: 'all',
              child: Text(
                _mode == 'PVP'
                    ? 'Tất cả đội Meta PVP (${benchmarkCount > 0 ? benchmarkCount : kDefaultPvpBenchmarks.length} đội)'
                    : 'Tất cả đạo NPC (${benchmarkCount > 0 ? benchmarkCount : kDefaultNpcBenchmarks.length} đạo)',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (var i = 0; i < metas.length; i++)
              DropdownMenuItem(
                value: 'meta:$i',
                child: Text(
                  metas[i].category == 'CUSTOM'
                      ? '1v1 [Đã lưu]: ${metas[i].name}'
                      : '1v1: ${metas[i].name}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            for (final t in teams)
              DropdownMenuItem(
                value: 'own:${t.slotIndex}',
                child: Text(
                  'Nội chiến: ${t.name}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (_customOpponent != null)
              DropdownMenuItem(
                value: 'custom',
                child: Text(
                  'Tự chọn: ${_customOpponent!.name}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ];
          final validKeys = opponentItems.map((e) => e.value).toSet();
          final safeOppKey =
              validKeys.contains(_opponentKey) ? _opponentKey : 'all';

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
                          labelText: 'Đội hình của bạn',
                        ),
                        items: [
                          for (var i = 0; i < teams.length; i++)
                            DropdownMenuItem(
                              value: i,
                              child: Text(
                                teams[i].name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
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
                                  value: 'PVP',
                                  label: Text('PVP Meta'),
                                ),
                                ButtonSegment(
                                  value: 'NPC',
                                  label: Text('Đất NPC'),
                                ),
                              ],
                              selected: {_mode},
                              onSelectionChanged: (s) => setState(() {
                                _mode = s.first;
                                if (_opponentKey.startsWith('meta:')) {
                                  _opponentKey = 'all';
                                }
                              }),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey(
                                  '$_mode-$safeOppKey-${metas.length}'),
                              initialValue: safeOppKey,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Đối thủ mô phỏng',
                              ),
                              items: opponentItems,
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _opponentKey = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Tự dựng đội đối thủ tùy chỉnh',
                            onPressed: _openCustomOpponentSheet,
                            icon: const Icon(Icons.tune_rounded),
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
                              : () => _runSimulation(selectedTeam, teams),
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
                              0,
                              selectedTeam.units.length - 1,
                            ),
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
                              labelText: 'Ô Chiến pháp',
                            ),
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
                            : () => _runGridSearch(selectedTeam, teams),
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
              if (_validationBlock != null) ...[
                const SizedBox(height: 12),
                _ValidationBlockCard(
                  validation: _validationBlock!,
                  allowEstimated: _allowEstimatedEnemy,
                  onAllowEstimatedChanged: (v) =>
                      setState(() => _allowEstimatedEnemy = v),
                ),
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

class _CustomOpponentSheet extends StatefulWidget {
  final SimTeamSpec? initial;
  final List<String> generalNames;
  final List<String> tacticNames;

  const _CustomOpponentSheet({
    required this.initial,
    required this.generalNames,
    required this.tacticNames,
  });

  @override
  State<_CustomOpponentSheet> createState() => _CustomOpponentSheetState();
}

class _CustomOpponentSheetState extends State<_CustomOpponentSheet> {
  late String _formation;
  late List<String> _gens;
  late List<String> _pos;
  late List<List<String>> _tactics;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _formation = init?.formation ?? 'Cánh Cung';
    final fallbackGens = widget.generalNames.isNotEmpty
        ? widget.generalNames
        : ['Tào Tháo', 'Viên Thiệu', 'Mã Siêu'];
    _gens = [
      for (var i = 0; i < 3; i++)
        (init != null && i < init.units.length)
            ? init.units[i].name
            : fallbackGens[i % fallbackGens.length],
    ];
    _pos = [
      for (var i = 0; i < 3; i++)
        (init != null && i < init.units.length)
            ? init.units[i].pos
            : (i == 0 ? 'front' : 'back'),
    ];
    final fallbackT = widget.tacticNames.isNotEmpty
        ? widget.tacticNames.first
        : 'Đúc Giáp Hạ Khiên';
    _tactics = [
      for (var i = 0; i < 3; i++)
        [
          (init != null &&
                  i < init.units.length &&
                  init.units[i].tactics.isNotEmpty)
              ? init.units[i].tactics[0]
              : fallbackT,
          (init != null &&
                  i < init.units.length &&
                  init.units[i].tactics.length > 1)
              ? init.units[i].tactics[1]
              : fallbackT,
        ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final gList = widget.generalNames;
    final tList = widget.tacticNames;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tự dựng Đội Đối Thủ 1v1',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _formation,
              decoration: const InputDecoration(labelText: 'Trận hình địch'),
              items: [
                for (final f in kFormationNames)
                  DropdownMenuItem(value: f, child: Text(f)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _formation = v);
              },
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < 3; i++) ...[
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              initialValue: gList.contains(_gens[i])
                                  ? _gens[i]
                                  : gList.first,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Tướng địch ${i + 1}',
                              ),
                              items: [
                                for (final g in gList)
                                  DropdownMenuItem(
                                    value: g,
                                    child: Text(g,
                                        overflow: TextOverflow.ellipsis),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _gens[i] = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _pos[i],
                              decoration:
                                  const InputDecoration(labelText: 'Vị trí'),
                              items: const [
                                DropdownMenuItem(
                                    value: 'front', child: Text('Trước')),
                                DropdownMenuItem(
                                    value: 'back', child: Text('Sau')),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _pos[i] = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var slot = 0; slot < 2; slot++) ...[
                            if (slot == 1) const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: tList.contains(_tactics[i][slot])
                                    ? _tactics[i][slot]
                                    : tList.first,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: 'CP ${slot + 1}',
                                ),
                                items: [
                                  for (final t in tList)
                                    DropdownMenuItem(
                                      value: t,
                                      child: Text(t,
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _tactics[i][slot] = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      final spec = SimTeamSpec(
                        name: '${_gens[0]} – ${_gens[1]} – ${_gens[2]}',
                        formation: _formation,
                        units: [
                          for (var i = 0; i < 3; i++)
                            SimUnitSpec(
                              name: _gens[i],
                              pos: _pos[i],
                              statFocus: 'vo',
                              tactics: List<String>.from(_tactics[i]),
                            ),
                        ],
                      );
                      Navigator.pop(context, (spec: spec, saveAsMeta: false));
                    },
                    child: const Text('Test tạm 1v1'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final spec = SimTeamSpec(
                        name: '${_gens[0]} – ${_gens[1]} – ${_gens[2]}',
                        formation: _formation,
                        units: [
                          for (var i = 0; i < 3; i++)
                            SimUnitSpec(
                              name: _gens[i],
                              pos: _pos[i],
                              statFocus: 'vo',
                              tactics: List<String>.from(_tactics[i]),
                            ),
                        ],
                      );
                      Navigator.pop(context, (spec: spec, saveAsMeta: true));
                    },
                    child: const Text('Lưu vào Meta'),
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

class _ValidationBlockCard extends StatelessWidget {
  final SimValidationResult validation;
  final bool allowEstimated;
  final ValueChanged<bool> onAllowEstimatedChanged;

  const _ValidationBlockCard({
    required this.validation,
    required this.allowEstimated,
    required this.onAllowEstimatedChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hard = validation.hasHardBlocker;
    return Card(
      color: scheme.errorContainer.withValues(alpha: 0.75),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.gpp_bad_outlined, color: scheme.onErrorContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hard
                        ? 'Chưa đủ thông tin để mô phỏng (Không mô phỏng mập mờ)'
                        : 'Có chiến pháp địch chưa chụp tooltip gốc',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (validation.missingGenerals.isNotEmpty)
              Text(
                '• Tướng chưa có dữ liệu chỉ số: ${validation.missingGenerals.join(', ')}',
                style:
                    TextStyle(fontSize: 12.5, color: scheme.onErrorContainer),
              ),
            if (validation.emptyTacticUnits.isNotEmpty)
              Text(
                '• Thiếu ô chiến pháp: ${validation.emptyTacticUnits.join(', ')}',
                style:
                    TextStyle(fontSize: 12.5, color: scheme.onErrorContainer),
              ),
            if (validation.unknownTactics.isNotEmpty)
              Text(
                '• Chiến pháp CHƯA CÓ thông tin Lv10: ${validation.unknownTactics.join(', ')}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onErrorContainer,
                ),
              ),
            if (validation.estimatedOnlyTactics.isNotEmpty)
              Text(
                '• Chiến pháp địch mới ước lượng từ chiến báo: ${validation.estimatedOnlyTactics.join(', ')}',
                style:
                    TextStyle(fontSize: 12.5, color: scheme.onErrorContainer),
              ),
            const SizedBox(height: 6),
            Text(
              'Vui lòng bổ sung tooltip Lv10 ở Tab Quét AI / Kho Đồ trước khi mô phỏng.',
              style: TextStyle(fontSize: 12, color: scheme.onErrorContainer),
            ),
            if (!hard && validation.estimatedOnlyTactics.isNotEmpty) ...[
              const SizedBox(height: 6),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Cho phép chạy bằng hệ số ước lượng đã hiệu chỉnh',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onErrorContainer,
                  ),
                ),
                value: allowEstimated,
                onChanged: onAllowEstimatedChanged,
              ),
            ],
          ],
        ),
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
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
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
                        child: Container(color: const Color(0xFF16A34A)),
                      ),
                    if (drawFlex > 0)
                      Expanded(
                        flex: drawFlex,
                        child: Container(color: const Color(0xFFD97706)),
                      ),
                    if (lossFlex > 0)
                      Expanded(
                        flex: lossFlex,
                        child: Container(color: const Color(0xFFDC2626)),
                      ),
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
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Quân TB: ${result.avgRemA} vs ${result.avgRemB}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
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
                        horizontal: 8,
                        vertical: 3,
                      ),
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
