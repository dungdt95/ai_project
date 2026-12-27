import 'dart:convert';
import '../../core/constants/app_info.dart';
import '../../data/repositories/intel_repository.dart';
import '../../data/repositories/inventory_repository.dart';
import '../../data/repositories/seed_loader.dart';
import '../../data/repositories/team_repository.dart';

/// Sao lưu & khôi phục toàn bộ dữ liệu game dạng JSON.
/// TUYỆT ĐỐI không xuất bảng `settings` hay API key.
class BackupService {
  final InventoryRepository _inventory;
  final TeamRepository _teams;
  final IntelRepository _intel;
  final SeedLoader _seedLoader;

  BackupService({
    InventoryRepository? inventory,
    TeamRepository? teams,
    IntelRepository? intel,
    SeedLoader? seedLoader,
  })  : _inventory = inventory ?? InventoryRepository(),
        _teams = teams ?? TeamRepository(),
        _intel = intel ?? IntelRepository(),
        _seedLoader = seedLoader ?? SeedLoader();

  Future<String> exportBackupJson() async {
    final generals = await _inventory.getGenerals();
    final tactics = await _inventory.getTactics();
    final gears = await _inventory.getGears();
    final horses = await _inventory.getHorses();
    final teams = await _teams.getAllTeams();
    final metaTeams = await _intel.getMetaTeams();
    final notes = await _intel.getNotes();
    final reports = await _intel.getBattleReports();

    final payload = {
      'version': 1,
      'app': kAppName,
      'exportedAt': DateTime.now().toIso8601String(),
      'generals': [for (final g in generals) g.toJson()],
      'tactics': [for (final t in tactics) t.toJson()],
      'gears': [for (final g in gears) g.toJson()],
      'horses': [for (final h in horses) h.toJson()],
      'teams': [for (final t in teams) t.toJson()],
      'meta_teams': [for (final m in metaTeams) m.toJson()],
      'tactical_notes': [for (final n in notes) n.toJson()],
      'battle_reports': [for (final r in reports) r.toJson()],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> importBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map || !decoded.containsKey('teams')) {
      throw const FormatException(
          'Tệp sao lưu không đúng định dạng Trợ Lý TQMĐTH.');
    }
    await _seedLoader.loadFromJsonString(rawJson, replaceExisting: true);
  }
}
