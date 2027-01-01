import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/constants/app_info.dart';
import '../../core/constants/formations.dart';
import '../../core/providers/app_providers.dart';
import '../../core/utils/name_matcher.dart';
import '../../core/utils/text_normalizer.dart';
import '../../data/models/battle_report.dart';
import '../../data/models/meta_team.dart';
import '../../data/models/tactic.dart';
import '../../data/models/team_lineup.dart';
import '../../domain/simulator/combat_engine.dart';
import '../../services/ai/ai_client.dart';
import '../../services/ai/ai_game_assistant.dart';

class AiScannerScreen extends ConsumerStatefulWidget {
  const AiScannerScreen({super.key});

  @override
  ConsumerState<AiScannerScreen> createState() => _AiScannerScreenState();
}

class _AiScannerScreenState extends ConsumerState<AiScannerScreen> {
  bool _manualMode = false;
  ScanImageType _scanType = ScanImageType.enemyTeam;
  Uint8List? _imageBytes;
  String _mimeType = 'image/jpeg';
  bool _scanning = false;
  bool _saving = false;
  String? _error;
  AiScanResult? _scanResult;

  // Editable Mapping state for ScanImageType.enemyTeam (1 or 2 teams)
  List<_EditableTeamDraft> _editableTeams = [];
  int _activeTeamIdx = 0;

  // Editable state for scanned Tactic (so user can verify/fix effect before saving)
  final _tacticNameCtrl = TextEditingController();
  final _tacticRateCtrl = TextEditingController();
  final _tacticEffectCtrl = TextEditingController();
  String _tacticRarity = 'Cam';
  String _tacticType = 'Chủ Động';
  String _tacticCategory = 'Binh Đao';
  bool _tacticOwned = true;

  // Manual battle report form controllers (Offline mode)
  final _myTeamCtrl = TextEditingController(text: 'Đội 1 — Đào Viên');
  final _enemyTeamCtrl = TextEditingController();
  final _enemyPlayerCtrl = TextEditingController();
  final _myTroopsCtrl = TextEditingController(text: '20000');
  final _enemyTroopsCtrl = TextEditingController(text: '0');
  final _meritCtrl = TextEditingController(text: '2500');
  final _lessonCtrl = TextEditingController();
  String _manualResult = 'win';

  void _disposeEditableTeams() {
    for (final t in _editableTeams) {
      t.nameCtrl.dispose();
    }
    _editableTeams = [];
    _activeTeamIdx = 0;
  }

  @override
  void dispose() {
    _disposeEditableTeams();
    _tacticNameCtrl.dispose();
    _tacticRateCtrl.dispose();
    _tacticEffectCtrl.dispose();
    _myTeamCtrl.dispose();
    _enemyTeamCtrl.dispose();
    _enemyPlayerCtrl.dispose();
    _myTroopsCtrl.dispose();
    _enemyTroopsCtrl.dispose();
    _meritCtrl.dispose();
    _lessonCtrl.dispose();
    super.dispose();
  }

  void _initEnemyMappings(List<EnemyTeamScanDraft> drafts) {
    _disposeEditableTeams();
    final isTwoTeams = drafts.length == 2;
    final leftIsSelf = isTwoTeams &&
        normalizedContains(drafts[0].playerName, kDefaultAccount);
    final rightIsSelf = isTwoTeams &&
        normalizedContains(drafts[1].playerName, kDefaultAccount);

    _editableTeams = [
      for (var i = 0; i < drafts.length; i++)
        _EditableTeamDraft(
          side: drafts[i].side,
          playerName: drafts[i].playerName,
          selected: !isTwoTeams
              ? true
              : (leftIsSelf
                  ? i == 1
                  : (rightIsSelf ? i == 0 : i == 1)),
          nameCtrl: TextEditingController(text: drafts[i].name),
          formation: kFormationNames.contains(drafts[i].formation)
              ? drafts[i].formation
              : 'Cánh Cung',
          units: [
            for (final u in drafts[i].units)
              _EditableUnitDraft(
                generalName: u.generalMatch.matched,
                rawGeneral:
                    u.generalMatch.wasAutoFixed ? u.generalMatch.raw : null,
                pos: u.pos,
                statFocus: u.statFocus,
                tactics: [
                  u.tacticMatches.isNotEmpty ? u.tacticMatches[0].matched : '',
                  u.tacticMatches.length > 1 ? u.tacticMatches[1].matched : '',
                ],
                rawTactics: [
                  u.tacticMatches.isNotEmpty && u.tacticMatches[0].wasAutoFixed
                      ? u.tacticMatches[0].raw
                      : null,
                  u.tacticMatches.length > 1 && u.tacticMatches[1].wasAutoFixed
                      ? u.tacticMatches[1].raw
                      : null,
                ],
              ),
          ],
        ),
    ];
    // Mở sẵn tab đội đang được tích chọn đầu tiên (thường là đội đối thủ)
    final firstSelected = _editableTeams.indexWhere((t) => t.selected);
    _activeTeamIdx = firstSelected >= 0 ? firstSelected : 0;
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (xfile == null || !mounted) return;
    final bytes = await xfile.readAsBytes();
    if (!mounted) return;
    setState(() {
      _imageBytes = bytes;
      _mimeType = xfile.path.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
      _scanResult = null;
      _disposeEditableTeams();
      _error = null;
    });
  }

  Future<void> _analyzeImage() async {
    final bytes = _imageBytes;
    if (bytes == null) return;
    setState(() {
      _scanning = true;
      _error = null;
      _scanResult = null;
      _disposeEditableTeams();
    });
    try {
      final client = await ref.read(aiConfigServiceProvider).createClient();
      final dbGenerals = await ref.read(allGeneralsProvider.future);
      final dbTactics = await ref.read(allTacticsProvider.future);
      final assistant = AiGameAssistant(client);
      final result = await assistant.scanScreenshot(
        bytes,
        _scanType,
        mimeType: _mimeType,
        extraGenerals: dbGenerals.map((g) => g.name),
        extraTactics: dbTactics.map((t) => t.name),
      );
      if (!mounted) return;
      setState(() {
        _scanResult = result;
        if (result.enemyDrafts.isNotEmpty) {
          _initEnemyMappings(result.enemyDrafts);
        } else if (result.enemyDraft != null) {
          _initEnemyMappings([result.enemyDraft!]);
        }
        if (result.tactic != null) {
          final t = result.tactic!;
          _tacticNameCtrl.text = t.name;
          _tacticRateCtrl.text = t.rate;
          _tacticEffectCtrl.text = t.effect;
          _tacticRarity =
              const ['Cam', 'Tím', 'Địch'].contains(t.rarity) ? t.rarity : 'Cam';
          _tacticType = const ['Chủ Động', 'Chỉ Huy', 'Bị Động', 'Truy Kích']
                  .contains(t.type)
              ? t.type
              : 'Chủ Động';
          _tacticCategory = const [
            'Binh Đao',
            'Mưu Lược',
            'Trị Liệu',
            'Phòng Thủ',
            'Hỗ Trợ',
            'Văn Võ',
          ].contains(t.category)
              ? t.category
              : 'Binh Đao';
          _tacticOwned = t.rarity != 'Địch';
        }
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          'Không thể phân tích ảnh. Vui lòng thử ảnh rõ nét hơn hoặc nhập tay.');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  MetaTeam _buildEditedMetaTeam(
    _EditableTeamDraft team, {
    String category = 'PVP',
  }) {
    final units = [
      for (final u in team.units)
        TeamUnitSlot(
          generalName: u.generalName.trim(),
          pos: u.pos,
          statFocus: u.statFocus,
          tactics: [
            for (final t in u.tactics) t.trim(),
          ],
        ),
    ];
    final typedName = team.nameCtrl.text.trim();
    final fallbackName =
        '${units.map((u) => u.generalName).where((s) => s.isNotEmpty).join('-')} (${team.formation})';
    return MetaTeam(
      name: typedName.isEmpty ? fallbackName : typedName,
      category: category,
      formation: team.formation,
      units: units,
    );
  }

  Future<void> _confirmAndSaveScan() async {
    final res = _scanResult;
    if (res == null || _saving) return;
    setState(() => _saving = true);
    try {
      final inv = ref.read(inventoryRepoProvider);
      final intel = ref.read(intelRepoProvider);
      var savedMessage = 'Đã lưu: ${res.summary}';

      if (_editableTeams.isNotEmpty) {
        final chosenTeams =
            _editableTeams.where((t) => t.selected).toList(growable: false);
        if (chosenTeams.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Hãy tích chọn ít nhất 1 đội (Trái hoặc Phải) để lưu.'),
              ),
            );
          }
          return;
        }
        final savedNames = <String>[];
        var usedCustom = false;
        for (final teamDraft in chosenTeams) {
          final hasAnyGeneral =
              teamDraft.units.any((u) => u.generalName.trim().isNotEmpty);
          if (!hasAnyGeneral) continue;
          final metaPvp = _buildEditedMetaTeam(teamDraft, category: 'PVP');
          try {
            await intel.saveMetaTeam(metaPvp);
            savedNames.add(metaPvp.name);
          } on FormatException {
            final metaCustom =
                _buildEditedMetaTeam(teamDraft, category: 'CUSTOM');
            await intel.saveMetaTeam(metaCustom);
            savedNames.add(metaCustom.name);
            usedCustom = true;
          }
        }
        if (savedNames.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Vui lòng chọn hoặc nhập ít nhất 1 tên tướng.'),
              ),
            );
          }
          return;
        }
        savedMessage = usedCustom
            ? 'Đã lưu ${savedNames.length} đội (${savedNames.join(', ')}) vào mục Đối thủ riêng.'
            : 'Đã lưu ${savedNames.length} đội: ${savedNames.join(', ')}';
      } else if (res.metaTeam != null) {
        try {
          await intel.saveMetaTeam(res.metaTeam!);
        } on FormatException {
          await intel.saveMetaTeam(
            MetaTeam(
              name: res.metaTeam!.name,
              category: 'CUSTOM',
              formation: res.metaTeam!.formation,
              units: res.metaTeam!.units,
            ),
          );
        }
      } else if (res.battleReport != null) {
        await intel.addBattleReport(res.battleReport!);
      } else if (res.general != null) {
        await inv.upsertGeneral(res.general!);
      } else if (res.tactic != null) {
        final edited = Tactic(
          name: _tacticNameCtrl.text.trim().isEmpty
              ? res.tactic!.name
              : _tacticNameCtrl.text.trim(),
          rarity: _tacticRarity,
          type: _tacticType,
          category: _tacticCategory,
          rate: _tacticRateCtrl.text.trim().isEmpty
              ? '50%'
              : _tacticRateCtrl.text.trim(),
          effect: _tacticEffectCtrl.text.trim(),
          isOwned: _tacticOwned,
        );
        await inv.upsertTactic(edited);
        savedMessage = 'Đã lưu chiến pháp: ${edited.name}';
      } else if (res.gear != null) {
        await inv.upsertGear(res.gear!);
      } else if (res.horse != null) {
        await inv.upsertHorse(res.horse!);
      } else if (res.note != null) {
        await intel.saveNote(res.note!);
      }

      bumpDataVersion(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(savedMessage)),
      );
      setState(() {
        _scanResult = null;
        _disposeEditableTeams();
        _imageBytes = null;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể lưu dữ liệu: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickMappedName({
    required String title,
    required String currentValue,
    required List<String> options,
    required bool isTactic,
    required ValueChanged<String> onSelected,
  }) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SearchableNamePickerSheet(
        title: title,
        initialValue: currentValue,
        options: options,
        isTactic: isTactic,
      ),
    );
    if (chosen != null && mounted) {
      setState(() => onSelected(chosen));
    }
  }

  Future<void> _saveManualReport() async {
    final enemy = _enemyTeamCtrl.text.trim();
    if (enemy.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập tên đội địch.')),
      );
      return;
    }
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final report = BattleReport(
      date: dateStr,
      myTeam:
          _myTeamCtrl.text.trim().isEmpty ? 'Đội 1' : _myTeamCtrl.text.trim(),
      enemyTeam: enemy,
      enemyPlayer: _enemyPlayerCtrl.text.trim(),
      result: _manualResult,
      myTroopsLeft: int.tryParse(_myTroopsCtrl.text.trim()) ?? 0,
      enemyTroopsLeft: int.tryParse(_enemyTroopsCtrl.text.trim()) ?? 0,
      merit: int.tryParse(_meritCtrl.text.trim()) ?? 0,
      lesson: _lessonCtrl.text.trim(),
    );
    await ref.read(intelRepoProvider).addBattleReport(report);
    bumpDataVersion(ref);
    if (!mounted) return;
    _enemyTeamCtrl.clear();
    _enemyPlayerCtrl.clear();
    _lessonCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã lưu chiến báo vào Nhật ký!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aiStatus = ref.watch(aiStatusProvider).valueOrNull;
    final dbGenerals = ref.watch(allGeneralsProvider).valueOrNull ?? const [];
    final dbTactics = ref.watch(allTacticsProvider).valueOrNull ?? const [];
    final allGeneralNames = {
      ...kKnownGeneralDictionary,
      ...dbGenerals.map((g) => g.name),
    }.toList()
      ..sort();
    final allTacticNames = {
      ...kKnownTacticDictionary,
      ...dbTactics.map((t) => t.name),
    }.toList()
      ..sort();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Quét Ảnh AI & Nhập Dữ Liệu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.document_scanner_outlined),
                label: Text('Quét ảnh AI'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.edit_note_outlined),
                label: Text('Nhập tay Offline'),
              ),
            ],
            selected: {_manualMode},
            onSelectionChanged: (s) => setState(() => _manualMode = s.first),
          ),
          const SizedBox(height: 14),
          if (!_manualMode) ...[
            if (aiStatus != null && !aiStatus.isReady)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        color: scheme.onSecondaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Bạn chưa bật Gemini Free API Key. Vào Tab Chiến Báo > Cài đặt AI để nhập key miễn phí (30 giây).',
                        style: TextStyle(
                            fontSize: 12.5, color: scheme.onSecondaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
            const Text('1. Chọn loại ảnh chụp màn hình game:',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in ScanImageType.values)
                  ChoiceChip(
                    label: Text(t.label),
                    selected: _scanType == t,
                    onSelected: (_) => setState(() {
                      _scanType = t;
                      _scanResult = null;
                      _disposeEditableTeams();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _scanning ? null : _pickImage,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(_imageBytes == null
                  ? '2. Chọn ảnh từ thư viện'
                  : 'Đổi ảnh khác'),
            ),
            if (_imageBytes != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _imageBytes!,
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _scanning ? null : _analyzeImage,
                icon: const Icon(Icons.auto_awesome),
                label: Text(_scanning
                    ? 'Đang trích xuất bằng Gemini Free...'
                    : '3. Phân tích ảnh'),
              ),
            ],
            if (_scanning) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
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
            if (_scanResult != null && _editableTeams.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildEnemyMappingCard(
                scheme,
                allGeneralNames,
                allTacticNames,
                {
                  for (final t in dbTactics)
                    t.name.trim(): DynamicTacticSpec.fromDb(
                      name: t.name.trim(),
                      type: t.type,
                      category: t.category,
                      rate: t.rate,
                      effect: t.effect,
                    ),
                },
              ),
            ] else if (_scanResult != null && _scanResult!.tactic != null) ...[
              const SizedBox(height: 14),
              _buildEditableTacticCard(scheme),
            ] else if (_scanResult != null) ...[
              const SizedBox(height: 14),
              Card(
                color: scheme.primaryContainer.withValues(alpha: 0.4),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Xem trước & Xác nhận lưu',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 6),
                      Text('Loại: ${_scanResult!.type.label}'),
                      Text('Nội dung: ${_scanResult!.summary}'),
                      if (_scanResult!.battleReport != null)
                        Text('Bài học: ${_scanResult!.battleReport!.lesson}'),
                      if (_scanResult!.note != null)
                        Text(_scanResult!.note!.content),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  setState(() => _scanResult = null),
                              child: const Text('Hủy'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _saving ? null : _confirmAndSaveScan,
                              icon: const Icon(Icons.save_outlined),
                              label: const Text('Lưu vào máy'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ghi nhanh Chiến báo PvP (Offline)',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _myTeamCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Đội hình của bạn'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _enemyTeamCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Đội hình địch (vd: Tào-Viên-Mã Siêu)'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _enemyPlayerCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Tên đối thủ'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _manualResult,
                            decoration:
                                const InputDecoration(labelText: 'Kết quả'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'win', child: Text('Thắng')),
                              DropdownMenuItem(
                                  value: 'draw', child: Text('Hòa')),
                              DropdownMenuItem(
                                  value: 'loss', child: Text('Thua')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _manualResult = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _myTroopsCtrl,
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'Quân ta còn'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _enemyTroopsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Quân địch còn'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _meritCtrl,
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'Chiến tích'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _lessonCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText: 'Bài học chiến thuật'),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _saveManualReport,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Lưu Chiến báo'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditableTacticCard(ColorScheme scheme) {
    final effectLen = _tacticEffectCtrl.text.trim().length;
    final hasEnoughEffect = effectLen >= 15;
    return Card(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_stories_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '4. Kiểm tra & Chốt Chiến pháp trước khi lưu',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tacticNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên chiến pháp',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _tacticRarity,
                    decoration: const InputDecoration(
                      labelText: 'Phẩm chất',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Cam', child: Text('Cam')),
                      DropdownMenuItem(value: 'Tím', child: Text('Tím')),
                      DropdownMenuItem(value: 'Địch', child: Text('Địch')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _tacticRarity = v;
                          if (v == 'Địch') _tacticOwned = false;
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _tacticType,
                    decoration: const InputDecoration(
                      labelText: 'Loại',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'Chủ Động', child: Text('Chủ Động')),
                      DropdownMenuItem(
                          value: 'Chỉ Huy', child: Text('Chỉ Huy')),
                      DropdownMenuItem(
                          value: 'Bị Động', child: Text('Bị Động')),
                      DropdownMenuItem(
                          value: 'Truy Kích', child: Text('Truy Kích')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _tacticType = v);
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
                    initialValue: _tacticCategory,
                    decoration: const InputDecoration(
                      labelText: 'Nhóm',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'Binh Đao', child: Text('Binh Đao')),
                      DropdownMenuItem(
                          value: 'Mưu Lược', child: Text('Mưu Lược')),
                      DropdownMenuItem(
                          value: 'Trị Liệu', child: Text('Trị Liệu')),
                      DropdownMenuItem(
                          value: 'Phòng Thủ', child: Text('Phòng Thủ')),
                      DropdownMenuItem(value: 'Hỗ Trợ', child: Text('Hỗ Trợ')),
                      DropdownMenuItem(value: 'Văn Võ', child: Text('Văn Võ')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _tacticCategory = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _tacticRateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tỷ lệ (vd 50%)',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _tacticEffectCtrl,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Nội dung hiệu ứng Lv10 (bắt buộc để mô phỏng)',
                hintText:
                    'VD: Gây 220% ST Mưu Lược lên 2 địch ngẫu nhiên + Hỏa Công 2 hiệp...',
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Đang sở hữu trong kho cá nhân',
                  style: TextStyle(fontSize: 13)),
              value: _tacticOwned,
              onChanged: (v) => setState(() => _tacticOwned = v),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: hasEnoughEffect
                    ? const Color(0xFF16A34A).withValues(alpha: 0.12)
                    : Colors.amber.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                hasEnoughEffect
                    ? '✓ Đủ nội dung hiệu ứng — lưu xong tab Mô phỏng sẽ nhận diện và chạy được ngay!'
                    : '⚠ AI chưa đọc được nội dung hiệu ứng (hoặc quá ngắn). Hãy kiểm tra/bổ sung mô tả ở ô trên để tab Mô phỏng có thể chạy được chiến pháp này.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: hasEnoughEffect
                      ? const Color(0xFF15803D)
                      : Colors.amber.shade900,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                        _saving ? null : () => setState(() => _scanResult = null),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _confirmAndSaveScan,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Đang lưu...' : 'Chốt & Lưu chiến pháp'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnemyMappingCard(
    ColorScheme scheme,
    List<String> allGeneralNames,
    List<String> allTacticNames,
    Map<String, DynamicTacticSpec> customTactics,
  ) {
    final safeIdx = _activeTeamIdx.clamp(0, _editableTeams.length - 1);
    final activeTeam = _editableTeams[safeIdx];
    final previewMeta = _buildEditedMetaTeam(activeTeam);
    final validation = validateSimulationInputs(
      previewMeta.toSimTeamSpec(),
      const [],
      customTactics: customTactics,
    );
    final selectedCount = _editableTeams.where((t) => t.selected).length;

    return Card(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.fact_check_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '4. Bảng Mapping — Kiểm tra & Chốt trước khi lưu',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _editableTeams.length == 2
                  ? 'Phát hiện chiến báo 2 đội! Chọn đội muốn xem/sửa bên dưới và tích chọn đội cần lưu (Trái, Phải hoặc cả 2).'
                  : 'Chạm vào từng ô Tướng hoặc Chiến pháp để đổi nhanh nếu AI nhận nhầm dấu hoặc bị xuống dòng.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            if (_editableTeams.length == 2) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  for (var idx = 0; idx < _editableTeams.length; idx++) ...[
                    if (idx > 0) const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _activeTeamIdx = idx),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 8),
                          decoration: BoxDecoration(
                            color: safeIdx == idx
                                ? scheme.primaryContainer
                                : scheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: safeIdx == idx
                                  ? scheme.primary
                                  : scheme.outlineVariant,
                              width: safeIdx == idx ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 24,
                                height: 24,
                                child: Checkbox(
                                  value: _editableTeams[idx].selected,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => setState(() {
                                    _editableTeams[idx].selected = v ?? false;
                                  }),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _editableTeams[idx].side == 'left'
                                          ? 'Đội Trái'
                                          : 'Đội Phải',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5,
                                        color: safeIdx == idx
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurface,
                                      ),
                                    ),
                                    Text(
                                      _editableTeams[idx].playerName.isNotEmpty
                                          ? _editableTeams[idx].playerName
                                          : _editableTeams[idx]
                                              .units
                                              .map((u) => u.generalName)
                                              .join('-'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: activeTeam.nameCtrl,
              decoration: InputDecoration(
                labelText: _editableTeams.length == 2
                    ? 'Tên đội (${activeTeam.side == 'left' ? 'Bên Trái' : 'Bên Phải'})'
                    : 'Tên đội đối thủ',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('form_${safeIdx}_${activeTeam.formation}'),
              initialValue: activeTeam.formation,
              decoration: const InputDecoration(
                labelText: 'Trận hình',
                isDense: true,
              ),
              items: [
                for (final f in kFormationNames)
                  DropdownMenuItem(value: f, child: Text(f)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => activeTeam.formation = v);
              },
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < activeTeam.units.length; i++) ...[
              _buildUnitMappingTile(
                index: i,
                unit: activeTeam.units[i],
                scheme: scheme,
                allGeneralNames: allGeneralNames,
                allTacticNames: allTacticNames,
                customTactics: customTactics,
              ),
              const SizedBox(height: 10),
            ],
            if (validation.isStrictlyValid)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  '✓ Đủ 100% thông tin tướng & chiến pháp Lv10 — lưu xong mô phỏng được ngay!',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF15803D),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.amber.shade700.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Vẫn lưu được bình thường (chỉ chặn ở bước Mô phỏng):',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (validation.missingGenerals.isNotEmpty)
                      Text(
                        '• Tướng chưa có chỉ số mô phỏng: ${validation.missingGenerals.join(', ')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    if (validation.unknownTactics.isNotEmpty)
                      Text(
                        '• Chiến pháp chưa có thông số Lv10: ${validation.unknownTactics.join(', ')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    if (validation.estimatedOnlyTactics.isNotEmpty)
                      Text(
                        '• Chiến pháp ước lượng: ${validation.estimatedOnlyTactics.join(', ')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _scanResult = null;
                              _disposeEditableTeams();
                            }),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed:
                        (_saving || selectedCount == 0) ? null : _confirmAndSaveScan,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(
                      _saving
                          ? 'Đang lưu...'
                          : (_editableTeams.length == 2
                              ? 'Chốt & Lưu ($selectedCount đội)'
                              : 'Chốt & Lưu đối thủ'),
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

  Widget _buildUnitMappingTile({
    required int index,
    required _EditableUnitDraft unit,
    required ColorScheme scheme,
    required List<String> allGeneralNames,
    required List<String> allTacticNames,
    required Map<String, DynamicTacticSpec> customTactics,
  }) {
    final genVerified = kSimGenerals.containsKey(unit.generalName.trim());
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _pickMappedName(
                    title: 'Chọn Tướng ${index + 1}',
                    currentValue: unit.generalName,
                    options: allGeneralNames,
                    isTactic: false,
                    onSelected: (v) {
                      unit.generalName = v;
                      unit.rawGeneral = null;
                    },
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          genVerified
                              ? Icons.check_circle
                              : Icons.warning_amber_rounded,
                          size: 16,
                          color: genVerified
                              ? const Color(0xFF16A34A)
                              : Colors.amber.shade700,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                unit.generalName.isEmpty
                                    ? 'Chạm để chọn Tướng ${index + 1}'
                                    : unit.generalName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              if (unit.rawGeneral != null)
                                Text(
                                  'OCR gốc: "${unit.rawGeneral}" → đã tự khớp',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.primary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Icon(Icons.edit_outlined,
                            size: 16, color: scheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(unit.pos == 'front' ? 'Trước' : 'Sau',
                    style: const TextStyle(fontSize: 12)),
                selected: unit.pos == 'front',
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() {
                  unit.pos = unit.pos == 'front' ? 'back' : 'front';
                }),
              ),
            ],
          ),
          const Divider(height: 12),
          for (var slot = 0; slot < 2; slot++)
            _buildTacticMappingRow(
              slot: slot,
              unit: unit,
              scheme: scheme,
              allTacticNames: allTacticNames,
              customTactics: customTactics,
            ),
        ],
      ),
    );
  }

  Widget _buildTacticMappingRow({
    required int slot,
    required _EditableUnitDraft unit,
    required ColorScheme scheme,
    required List<String> allTacticNames,
    required Map<String, DynamicTacticSpec> customTactics,
  }) {
    final name = unit.tactics[slot].trim();
    final raw = unit.rawTactics[slot];
    final customSpec = customTactics[name];
    final isVerified = kVerifiedSimTactics.contains(name) ||
        (customSpec != null && customSpec.isUsable);
    final isEstimated = !isVerified && kEstimatedEnemyTactics.contains(name);

    final Color badgeColor;
    final String badgeLabel;
    if (name.isEmpty) {
      badgeColor = scheme.error;
      badgeLabel = 'Trống';
    } else if (isVerified) {
      badgeColor = const Color(0xFF16A34A);
      badgeLabel = 'Đủ thông số';
    } else if (isEstimated) {
      badgeColor = Colors.blue.shade700;
      badgeLabel = 'Ước lượng';
    } else {
      badgeColor = Colors.amber.shade800;
      badgeLabel = 'Chưa có thông số';
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _pickMappedName(
        title: 'Mapping Chiến pháp ${slot + 1} (${unit.generalName})',
        currentValue: unit.tactics[slot],
        options: allTacticNames,
        isTactic: true,
        onSelected: (v) {
          unit.tactics[slot] = v;
          unit.rawTactics[slot] = null;
        },
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          children: [
            SizedBox(
              width: 38,
              child: Text(
                'CP ${slot + 1}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? '(Chưa nhận diện — chạm để chọn)' : name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color:
                          name.isEmpty ? scheme.error : scheme.onSurface,
                    ),
                  ),
                  if (raw != null)
                    Text(
                      'OCR gốc: "$raw" → tự khớp',
                      style: TextStyle(fontSize: 11, color: scheme.primary),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badgeLabel,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: badgeColor,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _EditableTeamDraft {
  final String side; // 'single' | 'left' | 'right'
  final String playerName;
  bool selected;
  final TextEditingController nameCtrl;
  String formation;
  final List<_EditableUnitDraft> units;

  _EditableTeamDraft({
    required this.side,
    required this.playerName,
    required this.selected,
    required this.nameCtrl,
    required this.formation,
    required this.units,
  });
}

class _EditableUnitDraft {
  String generalName;
  String? rawGeneral;
  String pos;
  String statFocus;
  List<String> tactics;
  List<String?> rawTactics;

  _EditableUnitDraft({
    required this.generalName,
    this.rawGeneral,
    required this.pos,
    required this.statFocus,
    required this.tactics,
    required this.rawTactics,
  });
}

class _SearchableNamePickerSheet extends StatefulWidget {
  final String title;
  final String initialValue;
  final List<String> options;
  final bool isTactic;

  const _SearchableNamePickerSheet({
    required this.title,
    required this.initialValue,
    required this.options,
    required this.isTactic,
  });

  @override
  State<_SearchableNamePickerSheet> createState() =>
      _SearchableNamePickerSheetState();
}

class _SearchableNamePickerSheetState
    extends State<_SearchableNamePickerSheet> {
  late final TextEditingController _searchCtrl;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.initialValue);
    _query = widget.initialValue;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = widget.options
        .where((o) => normalizedContains(o, _query))
        .toList();
    final trimmed = _query.trim();
    final hasExact = widget.options.any(
      (o) => removeVietnameseDiacritics(o) == removeVietnameseDiacritics(trimmed),
    );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Gõ tên (không cần dấu) để tìm hoặc tự nhập...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              if (trimmed.isNotEmpty && !hasExact) ...[
                const SizedBox(height: 8),
                ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(color: scheme.primary),
                  ),
                  leading: Icon(Icons.add_circle_outline, color: scheme.primary),
                  title: Text('Dùng tên tự nhập: "$trimmed"'),
                  subtitle: const Text(
                    'Vẫn lưu được; chỉ nhắc bổ sung thông số khi mô phỏng',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  onTap: () => Navigator.pop(context, trimmed),
                ),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final item = filtered[idx];
                    final verified = widget.isTactic
                        ? kVerifiedSimTactics.contains(item)
                        : kSimGenerals.containsKey(item);
                    final estimated = widget.isTactic &&
                        !verified &&
                        kEstimatedEnemyTactics.contains(item);
                    return ListTile(
                      dense: true,
                      title: Text(item),
                      trailing: verified
                          ? const Text(
                              '✓ Đủ thông số',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF16A34A),
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : estimated
                              ? Text(
                                  '~ Ước lượng',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.blue.shade700,
                                  ),
                                )
                              : Text(
                                  'Chưa có thông số',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.amber.shade800,
                                  ),
                                ),
                      onTap: () => Navigator.pop(context, item),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
