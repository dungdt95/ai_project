import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../progress_db/progress_database.dart';

/// Kind của `activity_records` dùng ở M9 (khớp kế hoạch §2.1).
abstract final class ActivityKind {
  static const speedMatch = 'speed_match';
  static const conjBlitz = 'conj_blitz';
  static const boss = 'boss';
}

/// Kết quả ghi một lượt chơi: điểm cũ cao nhất (null = chưa có) và có phá kỷ lục không.
class RecordOutcome {
  const RecordOutcome({required this.previousBest, required this.isNewRecord});

  final int? previousBest;
  final bool isNewRecord;
}

/// Kỷ lục mới khi điểm > 0 và cao hơn mọi lượt trước cùng (kind, scope). Lượt đầu tiên có điểm > 0 cũng là kỷ lục.
bool isNewRecord({required int? previousBest, required int score}) => score > 0 && score > (previousBest ?? 0);

/// `activity_records` (M6 đã tạo bảng): kỷ lục = max `score` theo (kind, scope_key). Không đụng `srs_cards` (§8.1).
class ActivityRepository {
  ActivityRepository({required this.progress, required this.clock});

  final ProgressDatabase progress;
  final Clock clock;

  /// Điểm cao nhất của [kind]; [scopeKey] null = mọi phạm vi. `null` khi chưa chơi.
  Future<int?> bestScore(String kind, {String? scopeKey}) async {
    final t = progress.activityRecords;
    final best = t.score.max();
    final q = progress.selectOnly(t)
      ..addColumns([best])
      ..where(t.kind.equals(kind) & (scopeKey == null ? const Constant(true) : t.scopeKey.equals(scopeKey)));
    return (await q.getSingle()).read(best);
  }

  /// Các lượt đã lưu của [kind] có scope bắt đầu bằng [scopePrefix] (null = mọi scope), cũ trước.
  Future<List<ActivityRecordRow>> records(String kind, {String? scopePrefix}) async {
    final rows =
        await (progress.select(progress.activityRecords)
              ..where((t) => t.kind.equals(kind))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
    return [
      for (final r in rows)
        if (scopePrefix == null || r.scopeKey.startsWith(scopePrefix)) r,
    ];
  }

  /// Ghi một lượt và cho biết có phá kỷ lục không (so với các lượt TRƯỚC lượt này).
  Future<RecordOutcome> record({
    required String kind,
    required String scopeKey,
    required int score,
    required int maxScore,
    required int durationMs,
  }) => progress.transaction(() async {
    final previous = await bestScore(kind, scopeKey: scopeKey);
    await progress
        .into(progress.activityRecords)
        .insert(
          ActivityRecordsCompanion.insert(
            kind: kind,
            scopeKey: scopeKey,
            score: score,
            maxScore: maxScore,
            durationMs: durationMs,
            at: clock.nowMs(),
          ),
        );
    return RecordOutcome(
      previousBest: previous,
      isNewRecord: isNewRecord(previousBest: previous, score: score),
    );
  });
}
