import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/database/app_database.dart';
import '../../data/models/battle_report.dart';
import '../../data/models/gear_item.dart';
import '../../data/models/general.dart';
import '../../data/models/horse_item.dart';
import '../../data/models/meta_team.dart';
import '../../data/models/tactic.dart';
import '../../data/models/tactical_note.dart';
import '../../data/models/team_lineup.dart';
import '../../data/repositories/intel_repository.dart';
import '../../data/repositories/inventory_repository.dart';
import '../../data/repositories/seed_loader.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/team_repository.dart';
import '../../services/ai/ai_config_service.dart';
import '../../services/backup_service.dart';
import '../../services/pc_sync_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase());

final inventoryRepoProvider = Provider<InventoryRepository>(
  (ref) => InventoryRepository(appDb: ref.watch(appDatabaseProvider)),
);

final teamRepoProvider = Provider<TeamRepository>(
  (ref) => TeamRepository(appDb: ref.watch(appDatabaseProvider)),
);

final intelRepoProvider = Provider<IntelRepository>(
  (ref) => IntelRepository(appDb: ref.watch(appDatabaseProvider)),
);

final settingsRepoProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(appDb: ref.watch(appDatabaseProvider)),
);

final seedLoaderProvider = Provider<SeedLoader>(
  (ref) => SeedLoader(appDb: ref.watch(appDatabaseProvider)),
);

final aiConfigServiceProvider = Provider<AiConfigService>(
  (ref) => AiConfigService(settings: ref.watch(settingsRepoProvider)),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    inventory: ref.watch(inventoryRepoProvider),
    teams: ref.watch(teamRepoProvider),
    intel: ref.watch(intelRepoProvider),
    seedLoader: ref.watch(seedLoaderProvider),
  ),
);

final pcSyncServiceProvider = Provider<PcSyncService>(
  (ref) => PcSyncService(
    backup: ref.watch(backupServiceProvider),
    settings: ref.watch(settingsRepoProvider),
  ),
);

/// Tăng biến này sau mọi thao tác ghi DB để đồng bộ toàn bộ provider dữ liệu.
final dataVersionProvider = StateProvider<int>((ref) => 0);

void bumpDataVersion(WidgetRef ref) {
  ref.read(dataVersionProvider.notifier).state++;
}

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  static const _themeKey = 'app_theme_mode';
  final SettingsRepository _settings;

  ThemeModeNotifier(this._settings) : super(ThemeMode.system) {
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = await _settings.get(_themeKey);
      if (saved == 'dark') {
        state = ThemeMode.dark;
      } else if (saved == 'light') {
        state = ThemeMode.light;
      } else {
        state = ThemeMode.system;
      }
    } catch (_) {
      // Giữ mặc định ThemeMode.system nếu DB chưa mở
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final val = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };
    await _settings.set(_themeKey, val);
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(ref.watch(settingsRepoProvider)),
);

final teamsProvider = FutureProvider<List<TeamLineup>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(teamRepoProvider).getAllTeams();
});

final allGeneralsProvider = FutureProvider<List<General>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(inventoryRepoProvider).getGenerals();
});

final ownedGeneralsProvider = FutureProvider<List<General>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(inventoryRepoProvider).getGenerals(isOwned: true);
});

final allTacticsProvider = FutureProvider<List<Tactic>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(inventoryRepoProvider).getTactics();
});

final ownedTacticsProvider = FutureProvider<List<Tactic>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(inventoryRepoProvider).getTactics(isOwned: true);
});

final gearsProvider = FutureProvider<List<GearItem>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(inventoryRepoProvider).getGears();
});

final horsesProvider = FutureProvider<List<HorseItem>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(inventoryRepoProvider).getHorses();
});

final metaTeamsProvider = FutureProvider<List<MetaTeam>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(intelRepoProvider).getMetaTeams();
});

final tacticalNotesProvider = FutureProvider<List<TacticalNote>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(intelRepoProvider).getNotes();
});

final battleReportsProvider = FutureProvider<List<BattleReport>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(intelRepoProvider).getBattleReports();
});

class AiStatusSnapshot {
  final bool enabled;
  final bool hasKey;
  final String model;

  const AiStatusSnapshot({
    required this.enabled,
    required this.hasKey,
    required this.model,
  });

  bool get isReady => enabled && hasKey;
}

final aiStatusProvider = FutureProvider<AiStatusSnapshot>((ref) async {
  ref.watch(dataVersionProvider);
  final cfg = ref.watch(aiConfigServiceProvider);
  return AiStatusSnapshot(
    enabled: await cfg.isEnabled(),
    hasKey: await cfg.hasApiKey(),
    model: await cfg.getModel(),
  );
});
