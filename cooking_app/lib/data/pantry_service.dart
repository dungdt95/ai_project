import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/services/timer_notification_service.dart';
import '../core/utils/clock.dart';
import '../core/utils/grocery_category.dart';
import '../core/utils/pantry_logic.dart';
import '../core/utils/vn_text.dart';
import '../models/pantry_item.dart';
import 'pantry_repository.dart';

/// Kết quả "Lưu vào tủ lạnh" từ Quét AI.
class AddNamesResult {
  const AddNamesResult({required this.added, required this.skipped});
  final int added;
  final int skipped;
}

/// Nghiệp vụ tủ lạnh: ghi DB + đặt/huỷ thông báo hạn dùng (PLAN_PHASE2 §3.1).
class PantryService {
  PantryService({
    required this._repo,
    required this._notifications,
    required this._prefs,
    required this._clock,
  });

  static const String remindersPrefsKey = 'pantry_reminders_enabled';

  final PantryRepository _repo;
  final TimerNotificationService _notifications;
  final SharedPreferences _prefs;
  final Clock _clock;

  bool get remindersEnabled => _prefs.getBool(remindersPrefsKey) ?? true;

  Future<List<PantryItem>> list() => _repo.list();

  /// Bật → đặt lại mọi nhắc; tắt → huỷ toàn bộ thông báo hạn dùng.
  Future<void> setRemindersEnabled(bool value) async {
    await _prefs.setBool(remindersPrefsKey, value);
    if (value) {
      await _notifications.requestPermission();
      await rescheduleAll();
    } else {
      await cancelAll();
    }
  }

  /// Trả null nếu tên rỗng.
  Future<PantryItem?> add({
    required String name,
    double? quantity,
    String unit = '',
    GroceryCategory? category,
    int? expiresAtMs,
    bool requestPermission = false,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final item = PantryItem(
      id: const Uuid().v4(),
      name: trimmed,
      nameKey: normalizeSearch(trimmed),
      quantity: quantity,
      unit: unit.trim(),
      category: category ?? categorizeIngredient(trimmed),
      addedAtMs: _clock.nowMs(),
      expiresAtMs: expiresAtMs,
    );
    await _repo.insert(item);
    if (requestPermission &&
        remindersEnabled &&
        expiryNotificationTime(expiresAtMs, _clock.now()) != null) {
      await _notifications.requestPermission();
    }
    return _applyReminder(item);
  }

  Future<PantryItem> update(PantryItem edited) async {
    final fixed = edited.copyWith(nameKey: normalizeSearch(edited.name));
    await _repo.update(fixed);
    return _applyReminder(fixed);
  }

  /// Xoá và "Đã dùng hết" đều huỷ nhắc.
  Future<void> remove(String id) async {
    final item = await _repo.getById(id);
    if (item == null) return;
    final nid = item.notificationId;
    if (nid != null) await _notifications.cancel(nid);
    await _repo.delete(id);
  }

  /// Thêm nhiều tên (từ Quét AI); trùng `name_key` (trong tủ hoặc trong danh sách) thì bỏ qua.
  /// Hạn mặc định theo nhóm.
  Future<AddNamesResult> addNames(List<String> names) async {
    final keys = {for (final i in await _repo.list()) i.nameKey};
    var added = 0;
    var skipped = 0;
    final now = _clock.now();
    for (final raw in names) {
      final name = raw.trim();
      final key = normalizeSearch(name);
      if (key.isEmpty) continue;
      if (!keys.add(key)) {
        skipped++;
        continue;
      }
      final category = categorizeIngredient(name);
      final days = defaultExpiryDays(category);
      await add(
        name: name,
        category: category,
        expiresAtMs: days == null ? null : expiryMsFromDays(days, now),
      );
      added++;
    }
    return AddNamesResult(added: added, skipped: skipped);
  }

  /// Đặt lại nhắc của mọi món (sau khi bật công tắc / nhập sao lưu).
  Future<void> rescheduleAll() async {
    for (final item in await _repo.list()) {
      await _applyReminder(item);
    }
  }

  /// Sau khi khôi phục sao lưu: huỷ nhắc cũ của máy trước ([oldIds]) rồi đặt lại
  /// nhắc cho mọi món vừa nhập (nếu công tắc nhắc đang bật).
  Future<void> afterRestore(Iterable<int> oldIds) async {
    for (final id in oldIds) {
      await _notifications.cancel(id);
    }
    await rescheduleAll();
  }

  Future<void> cancelAll() async {
    for (final item in await _repo.list()) {
      final nid = item.notificationId;
      if (nid == null) continue;
      await _notifications.cancel(nid);
      await _repo.update(item.copyWith(notificationId: null));
    }
  }

  /// Huỷ nhắc cũ rồi đặt nhắc mới nếu còn hợp lệ; ghi `notification_id` vào DB.
  Future<PantryItem> _applyReminder(PantryItem item) async {
    final old = item.notificationId;
    if (old != null) await _notifications.cancel(old);
    final at = remindersEnabled
        ? expiryNotificationTime(item.expiresAtMs, _clock.now())
        : null;
    if (at == null) {
      if (old == null) return item;
      final cleared = item.copyWith(notificationId: null);
      await _repo.update(cleared);
      return cleared;
    }
    final id = old ?? await _freeNotificationId();
    final outcome = await _notifications.schedule(
      id: id,
      title: 'Sắp hết hạn: ${item.name}',
      body: 'Hạn dùng của ${item.name} là ngày mai, hãy dùng sớm nhé.',
      atMs: at.millisecondsSinceEpoch,
      channel: NotificationChannelKind.pantryExpiry,
    );
    final saved = item.copyWith(
      notificationId: outcome == ScheduleOutcome.failed ? null : id,
    );
    await _repo.update(saved);
    return saved;
  }

  Future<int> _freeNotificationId() async {
    final used = await _repo.usedNotificationIds();
    var id = pantryNotificationIdBase + 1;
    while (used.contains(id)) {
      id++;
    }
    return id;
  }
}
