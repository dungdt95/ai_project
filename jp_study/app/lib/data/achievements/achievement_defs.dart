/// Số liệu đã có sẵn dùng để xét huy hiệu (M11.3). Chỉ là ảnh chụp đọc từ dữ liệu gốc, KHÔNG lưu lại
/// (DEV_RULES §8.2); mọi hàm xét huy hiệu là hàm thuần trên lớp này.
class AchievementStats {
  const AchievementStats({
    this.goalStreakDays = 0,
    this.longTermCards = 0,
    this.kanjiRemembered = 0,
    this.kanjiTotal = 0,
    this.strictPasses = 0,
    this.listeningBestPercent = 0,
    this.bossesConquered = 0,
    this.conjBlitzBest = 0,
  });

  /// Chuỗi ngày đạt mục tiêu dài nhất (gồm ngày dùng băng) từ `HabitService`.
  final int goalStreakDays;

  /// Số thẻ SRS ở trạng thái ôn tập có stability > 30 ngày.
  final int longTermCards;

  /// Của gói có tỷ lệ phủ cao nhất: số chữ Kanji "đã nhớ" / tổng số chữ.
  final int kanjiRemembered, kanjiTotal;

  /// Số lượt thi ở chế độ Thi thật và ĐỖ.
  final int strictPasses;

  /// Tỷ lệ cao nhất (0–100) của nhóm điểm Nghe trong một lượt thi.
  final int listeningBestPercent;

  /// Số Boss (cụm bài) đã chinh phục (đạt ≥ 80% ít nhất một lượt).
  final int bossesConquered;

  /// Kỷ lục Chia thể 60 giây.
  final int conjBlitzBest;
}

/// Tiến độ x/y của một huy hiệu; [current] đã được kẹp trong [0, target].
class AchievementProgress {
  AchievementProgress(int current, this.target) : current = current < 0 ? 0 : (current > target ? target : current);

  final int current, target;

  bool get isDone => current >= target;

  double get fraction => target <= 0 ? 0 : current / target;
}

/// Định nghĩa tĩnh của một huy hiệu.
class AchievementDef {
  const AchievementDef({required this.id, required this.title, required this.description, required this.progress});

  /// Khoá lưu trong `achievements.achievement_id` — không được đổi sau khi phát hành.
  final String id, title, description;
  final AchievementProgress Function(AchievementStats) progress;

  bool isMet(AchievementStats s) => progress(s).isDone;
}

const streakDaysTarget = 7;
const longTermCardsTarget = 100;
const listeningPercentTarget = 80;
const bossesTarget = 5;
const conjBlitzTarget = 20;

/// 7 huy hiệu của kế hoạch M11.3, theo thứ tự hiển thị.
final List<AchievementDef> achievementDefs = [
  AchievementDef(
    id: 'streak_7',
    title: 'Chuỗi 7 ngày',
    description: 'Đạt mục tiêu học mỗi ngày liên tục 7 ngày.',
    progress: (s) => AchievementProgress(s.goalStreakDays, streakDaysTarget),
  ),
  AchievementDef(
    id: 'long_term_100',
    title: 'Trí nhớ bền',
    description: 'Có 100 thẻ nhớ lâu (stability trên 30 ngày).',
    progress: (s) => AchievementProgress(s.longTermCards, longTermCardsTarget),
  ),
  AchievementDef(
    id: 'kanji_wall_full',
    title: 'Bức tường xanh',
    description: 'Phủ xanh 100% Bức tường Kanji của một gói.',
    // Chưa có Kanji nào (tổng 0) thì mục tiêu là 1 để không bao giờ "đạt" khi chưa có dữ liệu.
    progress: (s) => AchievementProgress(s.kanjiRemembered, s.kanjiTotal > 0 ? s.kanjiTotal : 1),
  ),
  AchievementDef(
    id: 'strict_pass',
    title: 'Thí sinh thực thụ',
    description: 'Đỗ một đề ở chế độ Thi thật.',
    progress: (s) => AchievementProgress(s.strictPasses, 1),
  ),
  AchievementDef(
    id: 'listening_80',
    title: 'Đôi tai vàng',
    description: 'Đạt từ 80% ở nhóm Nghe hiểu trong một lượt thi.',
    progress: (s) => AchievementProgress(s.listeningBestPercent, listeningPercentTarget),
  ),
  AchievementDef(
    id: 'boss_5',
    title: 'Thợ săn Boss',
    description: 'Chinh phục 5 Boss.',
    progress: (s) => AchievementProgress(s.bossesConquered, bossesTarget),
  ),
  AchievementDef(
    id: 'conj_20',
    title: 'Bậc thầy chia thể',
    description: 'Đạt kỷ lục Chia thể 60 giây từ 20 câu đúng.',
    progress: (s) => AchievementProgress(s.conjBlitzBest, conjBlitzTarget),
  ),
];

AchievementDef? achievementById(String id) {
  for (final d in achievementDefs) {
    if (d.id == id) return d;
  }
  return null;
}
