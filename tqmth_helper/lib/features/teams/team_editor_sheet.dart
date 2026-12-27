import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_info.dart';
import '../../core/constants/formations.dart';
import '../../core/providers/app_providers.dart';
import '../../data/models/gear_item.dart';
import '../../data/models/general.dart';
import '../../data/models/horse_item.dart';
import '../../data/models/tactic.dart';
import '../../data/models/team_lineup.dart';

class TeamEditorSheet extends ConsumerStatefulWidget {
  final TeamLineup team;

  const TeamEditorSheet({super.key, required this.team});

  @override
  ConsumerState<TeamEditorSheet> createState() => _TeamEditorSheetState();
}

class _TeamEditorSheetState extends ConsumerState<TeamEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _roleCtrl;
  late final TextEditingController _winCtrl;
  late final TextEditingController _avoidCtrl;
  late final TextEditingController _notesCtrl;
  late String _formation;
  late List<TeamUnitSlot> _units;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.team.name);
    _roleCtrl = TextEditingController(text: widget.team.role);
    _winCtrl = TextEditingController(text: widget.team.winMatchups);
    _avoidCtrl = TextEditingController(text: widget.team.avoidMatchups);
    _notesCtrl = TextEditingController(text: widget.team.notes);
    _formation = kFormations.containsKey(widget.team.formation)
        ? widget.team.formation
        : 'Cánh Cung';
    _units = widget.team.units.map((u) => u.copyWith()).toList();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _winCtrl.dispose();
    _avoidCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final updated = widget.team.copyWith(
        name: _nameCtrl.text.trim().isEmpty
            ? widget.team.name
            : _nameCtrl.text.trim(),
        role: _roleCtrl.text.trim(),
        formation: _formation,
        winMatchups: _winCtrl.text.trim(),
        avoidMatchups: _avoidCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
        units: _units,
      );
      await ref.read(teamRepoProvider).saveTeam(updated);
      bumpDataVersion(ref);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final generals =
        ref.watch(ownedGeneralsProvider).valueOrNull ?? const <General>[];
    final tactics =
        ref.watch(ownedTacticsProvider).valueOrNull ?? const <Tactic>[];
    final gears = ref.watch(gearsProvider).valueOrNull ?? const <GearItem>[];
    final horses = ref.watch(horsesProvider).valueOrNull ?? const <HorseItem>[];

    final generalNames = generals.map((e) => e.name).toList();
    final tacticNames = ['', ...tactics.map((e) => e.name)];
    final gearNames = ['', ...gears.map((e) => e.name)];
    final horseNames = ['', ...horses.map((e) => e.name)];

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        maxChildSize: 0.96,
        builder: (context, scrollCtrl) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Chỉnh sửa Đội hình',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Lưu'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextField(
                      controller: _nameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Tên đội hình'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _roleCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Vai trò (PVP/NPC)'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _formation,
                            decoration:
                                const InputDecoration(labelText: 'Trận hình'),
                            items: [
                              for (final f in kFormationNames)
                                DropdownMenuItem(value: f, child: Text(f)),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _formation = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < _units.length; i++)
                      _buildUnitEditor(
                        index: i,
                        unit: _units[i],
                        generalNames: generalNames,
                        tacticNames: tacticNames,
                        gearNames: gearNames,
                        horseNames: horseNames,
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _winCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Kèo ăn chắc (nên đâm)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _avoidCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Kèo khắc cứng (nên né)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText: 'Ghi chú tốc độ / vận hành'),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildUnitEditor({
    required int index,
    required TeamUnitSlot unit,
    required List<String> generalNames,
    required List<String> tacticNames,
    required List<String> gearNames,
    required List<String> horseNames,
  }) {
    final gOptions = generalNames.contains(unit.generalName)
        ? generalNames
        : [unit.generalName, ...generalNames];
    final t1 = unit.tactics.isNotEmpty ? unit.tactics[0] : '';
    final t2 = unit.tactics.length > 1 ? unit.tactics[1] : '';
    final t1Options =
        tacticNames.contains(t1) ? tacticNames : [t1, ...tacticNames];
    final t2Options =
        tacticNames.contains(t2) ? tacticNames : [t2, ...tacticNames];
    final gearOptions = gearNames.contains(unit.gearName)
        ? gearNames
        : [unit.gearName, ...gearNames];
    final horseOptions = horseNames.contains(unit.horseName)
        ? horseNames
        : [unit.horseName, ...horseNames];

    void updateUnit(TeamUnitSlot next) {
      setState(() => _units[index] = next);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vị trí #${index + 1}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: unit.generalName,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tướng'),
                    items: [
                      for (final g in gOptions)
                        DropdownMenuItem(value: g, child: Text(g)),
                    ],
                    onChanged: (v) {
                      if (v != null) updateUnit(unit.copyWith(generalName: v));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: unit.pos,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Hàng'),
                    items: const [
                      DropdownMenuItem(value: 'front', child: Text('Trước')),
                      DropdownMenuItem(value: 'back', child: Text('Sau')),
                    ],
                    onChanged: (v) {
                      if (v != null) updateUnit(unit.copyWith(pos: v));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: kStatFocusOptions.contains(unit.statFocus)
                  ? unit.statFocus
                  : 'vo',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Hướng cộng điểm'),
              items: [
                for (final f in kStatFocusOptions)
                  DropdownMenuItem(value: f, child: Text(statFocusLabel(f))),
              ],
              onChanged: (v) {
                if (v != null) updateUnit(unit.copyWith(statFocus: v));
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: t1,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Chiến pháp 1'),
                    items: [
                      for (final t in t1Options)
                        DropdownMenuItem(
                            value: t, child: Text(t.isEmpty ? '— Trống —' : t)),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        updateUnit(unit.copyWith(
                            tactics:
                                [v, t2].where((e) => e.isNotEmpty).toList()));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: t2,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Chiến pháp 2'),
                    items: [
                      for (final t in t2Options)
                        DropdownMenuItem(
                            value: t, child: Text(t.isEmpty ? '— Trống —' : t)),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        updateUnit(unit.copyWith(
                            tactics:
                                [t1, v].where((e) => e.isNotEmpty).toList()));
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: unit.gearName,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Trang bị'),
                    items: [
                      for (final g in gearOptions)
                        DropdownMenuItem(
                            value: g, child: Text(g.isEmpty ? '— Trống —' : g)),
                    ],
                    onChanged: (v) {
                      if (v != null) updateUnit(unit.copyWith(gearName: v));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: unit.horseName,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Ngựa'),
                    items: [
                      for (final h in horseOptions)
                        DropdownMenuItem(
                            value: h, child: Text(h.isEmpty ? '— Trống —' : h)),
                    ],
                    onChanged: (v) {
                      if (v != null) updateUnit(unit.copyWith(horseName: v));
                    },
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
