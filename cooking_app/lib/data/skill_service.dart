import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/skill.dart';
import '../models/skill_validator.dart';
import 'skill_repository.dart';

/// Nạp nội dung lộ trình từ asset và nối với tiến độ học.
class SkillService {
  SkillService({
    required this.repository,
    required this.prefs,
    required this.loadAsset,
  });

  static const String assetPath = 'assets/data/skills_vi.json';
  static const String backfillPrefsKey = 'skill_backfill_done';

  final SkillRepository repository;
  final SharedPreferences prefs;
  final Future<String> Function() loadAsset;

  SkillContent? _cached;

  /// Nội dung đã kiểm tra; nạp 1 lần. Lỗi → ném [SkillFormatException] (không cache lỗi).
  Future<SkillContent> content() async {
    final cached = _cached;
    if (cached != null) return cached;
    final loaded = await _load();
    _cached = loaded;
    return loaded;
  }

  Future<SkillContent> _load() async {
    final text = await loadAsset();
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const SkillFormatException('skills', 'File lộ trình học bị hỏng.');
    }
    return SkillContentValidator.parse(decoded);
  }

  /// Gọi sau khi ghi `cooking_logs`: trả các kỹ năng vừa tự hoàn thành.
  Future<List<Skill>> onCooked(String recipeId) async =>
      repository.completeForRecipe(await content(), recipeId);

  /// Lần đầu mở bản Phase 3: backfill từ lịch sử nấu cũ, đúng 1 lần.
  /// Trả true nếu lần này có chạy.
  Future<bool> backfillOnce() async {
    if (prefs.getBool(backfillPrefsKey) ?? false) return false;
    await repository.backfill(await content());
    await prefs.setBool(backfillPrefsKey, true);
    return true;
  }

  /// Backfill không phụ thuộc cờ (sau khi khôi phục sao lưu). Idempotent.
  Future<int> backfill() async => repository.backfill(await content());
}
