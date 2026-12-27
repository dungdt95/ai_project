import 'package:flutter_test/flutter_test.dart';
import 'package:tqmth_helper/domain/simulator/combat_engine.dart';
import 'package:tqmth_helper/domain/simulator/sim_models.dart';

void main() {
  const daoVien = SimTeamSpec(
    name: 'Đào Viên V2',
    formation: 'Cánh Cung',
    units: [
      SimUnitSpec(
        name: 'Lưu Bị',
        pos: 'front',
        statFocus: 'tri',
        tactics: ['Mặc Giáp Cầm Binh', 'Né Tránh Nhuệ Khí'],
        thaoLuoc: ['Nhân Nghĩa Luận', 'Binh Giáo', 'Viện Đạo'],
        specials: ['Cứu Viện', 'Cứu Chủ'],
      ),
      SimUnitSpec(
        name: 'Trương Phi',
        pos: 'back',
        statFocus: 'vo_cd',
        tactics: ['Uy Danh Hiển Hách', 'Trảm Tướng Đoạt Cờ'],
        thaoLuoc: ['Tân Đình Hầu Đao Minh', 'Quỷ Mưu', 'Thời Lợi'],
        specials: ['Xuyên Mây', 'Linh Tâm'],
      ),
      SimUnitSpec(
        name: 'Quan Vũ',
        pos: 'back',
        statFocus: 'vo',
        tactics: ['Phá Trận Giải Vây', 'Nước Dìm Bảy Quân'],
        thaoLuoc: ['Ngạo Thượng', 'Quỷ Mưu', 'Cơ Động'],
        specials: ['Bay Nhanh', 'Linh Tâm'],
      ),
    ],
  );

  test('simulateMatchup is deterministic for identical seed', () {
    final r1 = simulateMatchup(
      daoVien,
      kDefaultPvpBenchmarks.first,
      runs: 80,
      seed: 123,
    );
    final r2 = simulateMatchup(
      daoVien,
      kDefaultPvpBenchmarks.first,
      runs: 80,
      seed: 123,
    );
    expect(r1.winRate, r2.winRate);
    expect(r1.avgRemA, r2.avgRemA);
    expect(r1.avgRemB, r2.avgRemB);
  });

  test('Dao Vien achieves strong PvP win rate against default benchmarks', () {
    final report = simulateAgainstBenchmarks(
      daoVien,
      kDefaultPvpBenchmarks,
      runs: 80,
      seed: 42,
      mode: 'PVP',
      gauntletLen: 3,
    );
    expect(report.matchups.length, kDefaultPvpBenchmarks.length);
    expect(report.avgWinRate, greaterThan(45.0));
    expect(report.gauntlet, isNotNull);
    expect(report.gauntlet!.avgStreak, greaterThanOrEqualTo(0.5));
    expect(report.gauntlet!.avgEnemyKilled, greaterThan(10000));
  });

  test('runTacticGridSearch ranks candidates in descending win rate order', () {
    final grid = runTacticGridSearch(
      baseTeam: daoVien,
      unitIndex: 2,
      tacticSlotIndex: 1,
      candidates: const ['Nước Dìm Bảy Quân', 'Thần Linh Giúp Sức', 'Hỏa Vũ'],
      benchmarks: kDefaultPvpBenchmarks.take(2).toList(),
      runs: 40,
      seed: 7,
    );
    expect(grid.length, 3);
    expect(grid[0].avgWinRate, greaterThanOrEqualTo(grid[1].avgWinRate));
    expect(grid[1].avgWinRate, greaterThanOrEqualTo(grid[2].avgWinRate));
  });
}
