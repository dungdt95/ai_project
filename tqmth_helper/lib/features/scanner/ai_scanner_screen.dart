import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/providers/app_providers.dart';
import '../../data/models/battle_report.dart';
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
  String? _error;
  AiScanResult? _scanResult;

  // Manual battle report form controllers (Offline mode)
  final _myTeamCtrl = TextEditingController(text: 'Đội 1 — Đào Viên');
  final _enemyTeamCtrl = TextEditingController();
  final _enemyPlayerCtrl = TextEditingController();
  final _myTroopsCtrl = TextEditingController(text: '20000');
  final _enemyTroopsCtrl = TextEditingController(text: '0');
  final _meritCtrl = TextEditingController(text: '2500');
  final _lessonCtrl = TextEditingController();
  String _manualResult = 'win';

  @override
  void dispose() {
    _myTeamCtrl.dispose();
    _enemyTeamCtrl.dispose();
    _enemyPlayerCtrl.dispose();
    _myTroopsCtrl.dispose();
    _enemyTroopsCtrl.dispose();
    _meritCtrl.dispose();
    _lessonCtrl.dispose();
    super.dispose();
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
    });
    try {
      final client = await ref.read(aiConfigServiceProvider).createClient();
      final assistant = AiGameAssistant(client);
      final result = await assistant.scanScreenshot(
        bytes,
        _scanType,
        mimeType: _mimeType,
      );
      if (!mounted) return;
      setState(() => _scanResult = result);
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

  Future<void> _confirmAndSaveScan() async {
    final res = _scanResult;
    if (res == null) return;
    final inv = ref.read(inventoryRepoProvider);
    final intel = ref.read(intelRepoProvider);

    if (res.metaTeam != null) {
      await intel.saveMetaTeam(res.metaTeam!);
    } else if (res.battleReport != null) {
      await intel.addBattleReport(res.battleReport!);
    } else if (res.general != null) {
      await inv.upsertGeneral(res.general!);
    } else if (res.tactic != null) {
      await inv.upsertTactic(res.tactic!);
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
      SnackBar(content: Text('Đã lưu: ${res.summary}')),
    );
    setState(() {
      _scanResult = null;
      _imageBytes = null;
    });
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
            if (_scanResult != null) ...[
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
                      if (_scanResult!.metaTeam != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Trận hình: ${_scanResult!.metaTeam!.formation}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        for (final u in _scanResult!.metaTeam!.units)
                          Text(
                            '• ${u.pos == 'front' ? 'Trước' : 'Sau'}: ${u.generalName} (${u.tactics.join(', ')})',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        Builder(
                          builder: (_) {
                            final v = validateSimulationInputs(
                              _scanResult!.metaTeam!.toSimTeamSpec(),
                              const [],
                            );
                            if (v.isStrictlyValid) {
                              return const Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Text(
                                  '✓ Đủ thông tin chiến pháp — mô phỏng được ngay!',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF16A34A),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }
                            final missing = [
                              ...v.missingGenerals.map((g) => 'Tướng: $g'),
                              ...v.unknownTactics.map((t) => 'Chưa có: $t'),
                              ...v.estimatedOnlyTactics
                                  .map((t) => 'Ước lượng: $t'),
                            ];
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Lưu ý: Cần bổ sung tooltip trước khi mô phỏng (${missing.join(', ')}).',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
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
                              onPressed: _confirmAndSaveScan,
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
}
