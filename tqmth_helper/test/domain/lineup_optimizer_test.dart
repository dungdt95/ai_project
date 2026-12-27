import 'package:flutter_test/flutter_test.dart';
import 'package:tqmth_helper/domain/simulator/lineup_optimizer.dart';
import 'package:tqmth_helper/domain/simulator/sim_models.dart';

void main() {
  const sampleGenerals = [
    OptimizerGeneralInput(
        name: 'Lưu Bị',
        faction: 'Thục',
        troopType: 'Thuẫn',
        role: 'Trị Liệu / Trước',
        statFocus: 'tri'),
    OptimizerGeneralInput(
        name: 'Trương Phi',
        faction: 'Thục',
        troopType: 'Thương',
        role: 'Binh Đao / Sau',
        statFocus: 'vo_cd'),
    OptimizerGeneralInput(
        name: 'Quan Vũ',
        faction: 'Thục',
        troopType: 'Kỵ',
        role: 'Binh Đao / Sau',
        statFocus: 'vo'),
    OptimizerGeneralInput(
        name: 'Hoàng Trung',
        faction: 'Thục',
        troopType: 'Cung',
        role: 'Binh Đao / Sau',
        statFocus: 'vo'),
    OptimizerGeneralInput(
        name: 'Từ Thịnh',
        faction: 'Ngô',
        troopType: 'Thương',
        role: 'Phòng Thủ / Trước',
        statFocus: 'thong'),
    OptimizerGeneralInput(
        name: 'Đại Kiều',
        faction: 'Ngô',
        troopType: 'Thương',
        role: 'Hỗ Trợ',
        statFocus: 'tri'),
    OptimizerGeneralInput(
        name: 'Tôn Sách',
        faction: 'Ngô',
        troopType: 'Kỵ',
        role: 'Binh Đao',
        statFocus: 'vo'),
    OptimizerGeneralInput(
        name: 'Tôn Kiên',
        faction: 'Ngô',
        troopType: 'Thuẫn',
        role: 'Trước',
        statFocus: 'thong'),
    OptimizerGeneralInput(
        name: 'Lã Mông',
        faction: 'Ngô',
        troopType: 'Thương',
        role: 'Mưu Lược',
        statFocus: 'tri'),
    OptimizerGeneralInput(
        name: 'Thái Sử Từ',
        faction: 'Ngô',
        troopType: 'Cung',
        role: 'Binh Đao',
        statFocus: 'vo'),
    OptimizerGeneralInput(
        name: 'Thái Văn Cơ',
        faction: 'Quần',
        troopType: 'Cung',
        role: 'Trị Liệu',
        statFocus: 'tri'),
    OptimizerGeneralInput(
        name: 'Hoa Đà',
        faction: 'Quần',
        troopType: 'Cung',
        role: 'Trị Liệu',
        statFocus: 'tri'),
    OptimizerGeneralInput(
        name: 'Lã Bố',
        faction: 'Quần',
        troopType: 'Kỵ',
        role: 'Binh Đao',
        statFocus: 'vo'),
    OptimizerGeneralInput(
        name: 'Điển Vi',
        faction: 'Ngụy',
        troopType: 'Thương',
        role: 'Trước',
        statFocus: 'vo_thong'),
    OptimizerGeneralInput(
        name: 'Đặng Ngải',
        faction: 'Ngụy',
        troopType: 'Thương',
        role: 'Trị Liệu',
        statFocus: 'tri'),
    OptimizerGeneralInput(
        name: 'Hạ Hầu Uyển',
        faction: 'Ngụy',
        troopType: 'Kỵ',
        role: 'Binh Đao',
        statFocus: 'cd'),
  ];

  const sampleTactics = [
    'Mặc Giáp Cầm Binh',
    'Né Tránh Nhuệ Khí',
    'Uy Danh Hiển Hách',
    'Trảm Tướng Đoạt Cờ',
    'Phá Trận Giải Vây',
    'Nước Dìm Bảy Quân',
    'Hết Lòng Tương Trợ',
    'Đúc Giáp Hạ Khiên',
    'Thanh Nang Cấp Cứu',
    'Cuồng Phong Nổi Lên',
    'Phá Quân Đánh Địch',
    'Dũng Quán Tam Quân',
    'Chí Lớn Vượt Khó',
    'Uống Rượu Ca Hát',
    'Thu Quân Nghỉ Ngơi',
    'Bày Mưu Tính Kế',
    'Binh Quý Thần Tốc',
    'Quét Sạch Quân Thù',
    'Lâm Nguy Dũng Mãnh',
    'Chiến Dưỡng Chiến',
    'Dùng Mưu Ly Gián',
    'Bó Tay Bất Lực',
    'Lâm Trận Đột Kích',
    'Tập Kích Đêm',
    'Hỏa Vũ',
    'Như Tắm Gió Xuân',
    'Mượn Gió Bẻ Măng',
    'Hiền Tài Phò Tá',
    'Bắn Kích Viên Môn',
    'Cường Tập',
  ];

  test('Hybrid mode builds 5 teams with 0 duplicate generals or tactics', () {
    final out = optimizeLineups(
      ownedGenerals: sampleGenerals,
      ownedTactics: sampleTactics,
      mode: OptimizeMode.hybrid,
      simRuns: 20,
    );
    expect(out.teams.length, 5);
    expect(out.duplicateIssues, isEmpty);
  });

  test('Respects BAN generals and LOCK teams strictly', () {
    const lockedTeam = SimTeamSpec(
      name: 'Đội Khóa Riêng',
      formation: 'Cánh Cung',
      units: [
        SimUnitSpec(
            name: 'Từ Thịnh',
            pos: 'front',
            tactics: ['Hết Lòng Tương Trợ', 'Đúc Giáp Hạ Khiên']),
        SimUnitSpec(
            name: 'Đại Kiều',
            pos: 'back',
            tactics: ['Thanh Nang Cấp Cứu', 'Cuồng Phong Nổi Lên']),
        SimUnitSpec(
            name: 'Tôn Sách',
            pos: 'back',
            tactics: ['Phá Quân Đánh Địch', 'Dũng Quán Tam Quân']),
      ],
    );
    final out = optimizeLineups(
      ownedGenerals: sampleGenerals,
      ownedTactics: sampleTactics,
      mode: OptimizeMode.pvp,
      bannedGenerals: const {'Quan Vũ', 'Lã Bố'},
      lockedTeams: const [lockedTeam],
      simRuns: 20,
    );

    expect(out.duplicateIssues, isEmpty);
    expect(out.teams.first.isLocked, isTrue);
    expect(out.teams.first.team.name, 'Đội Khóa Riêng');

    final allPickedGenerals = [
      for (final r in out.teams)
        for (final u in r.team.units) u.name,
    ];
    expect(allPickedGenerals, isNot(contains('Quan Vũ')));
    expect(allPickedGenerals, isNot(contains('Lã Bố')));
  });
}
