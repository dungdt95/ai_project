import 'dart:math' as math;
import '../../core/constants/formations.dart';
import 'sim_models.dart';

class GeneralBaseStats {
  final String faction;
  final String troopType;
  final String gender;
  final double vo;
  final double tri;
  final double thong;
  final double cd;
  final String signature;

  const GeneralBaseStats(
    this.faction,
    this.troopType,
    this.gender,
    this.vo,
    this.tri,
    this.thong,
    this.cd,
    this.signature,
  );
}

const Map<String, GeneralBaseStats> kSimGenerals = {
  // Ngô
  'Từ Thịnh': GeneralBaseStats(
      'Ngô', 'Thương', 'M', 165, 130, 215, 135, 'Bách Lý Nghi Thành'),
  'Đại Kiều':
      GeneralBaseStats('Ngô', 'Thương', 'F', 95, 212, 160, 155, 'Quốc Sắc'),
  'Tôn Sách': GeneralBaseStats(
      'Ngô', 'Kỵ', 'M', 238, 125, 185, 195, 'Xưng Bá Giang Đông'),
  'Tôn Kiên': GeneralBaseStats(
      'Ngô', 'Thuẫn', 'M', 210, 135, 222, 165, 'Vũ Liệt Phá Lỗ'),
  'Lã Mông': GeneralBaseStats(
      'Ngô', 'Thương', 'M', 195, 224, 185, 175, 'Áo Trắng Qua Sông'),
  'Tôn Thượng Hương':
      GeneralBaseStats('Ngô', 'Cung', 'F', 220, 125, 175, 185, 'Cung Yêu Cơ'),
  'Thái Sử Từ': GeneralBaseStats(
      'Ngô', 'Cung', 'M', 235, 150, 198, 202, 'Bách Phát Bách Trúng'),
  'Lỗ Túc': GeneralBaseStats(
      'Ngô', 'Thương', 'M', 88, 222, 175, 178, 'Chia Tương Kinh'),
  'Chu Du': GeneralBaseStats(
      'Ngô', 'Cung', 'M', 120, 238, 194, 140, 'Ứng Biến Thắng Địch'),
  'Tôn Quyền': GeneralBaseStats(
      'Ngô', 'Thương', 'M', 176, 190, 195, 179, 'Mãnh Hổ Giang Đông'),
  'Hoàng Cái': GeneralBaseStats(
      'Ngô', 'Thương', 'M', 165, 165, 211, 169, 'Khổ Nhục Kế'),
  'Tiểu Kiều': GeneralBaseStats(
      'Ngô', 'Cung', 'F', 39, 190, 162, 181, 'Hương Trời'),
  'Cam Ninh': GeneralBaseStats(
      'Ngô', 'Kỵ', 'M', 225, 143, 186, 188, 'Thủ Lĩnh Thuyền Gấm'),
  'Trình Phổ': GeneralBaseStats(
      'Ngô', 'Thương', 'M', 150, 150, 195, 136, 'Phò Vương Xưng Bá'),
  // Ngụy
  'Vu Cấm': GeneralBaseStats(
      'Ngụy', 'Thuẫn', 'M', 175, 130, 210, 145, 'Cấm Quân Thận Trọng'),
  'Đặng Ngải': GeneralBaseStats(
      'Ngụy', 'Thương', 'M', 180, 205, 185, 155, 'Lệnh Đồn Điền'),
  'Điển Vi': GeneralBaseStats(
      'Ngụy', 'Thương', 'M', 248, 85, 192, 160, 'Cái Ác Thuở Xưa'),
  'Từ Hoàng': GeneralBaseStats(
      'Ngụy', 'Thuẫn', 'M', 232, 120, 190, 165, 'Thẳng Đường Tiến Đánh'),
  'Từ Hoảng': GeneralBaseStats(
      'Ngụy', 'Thuẫn', 'M', 232, 120, 190, 165, 'Thẳng Đường Tiến Đánh'),
  'Hạ Hầu Uyển': GeneralBaseStats(
      'Ngụy', 'Kỵ', 'M', 218, 115, 170, 238, 'Tập Kích Thần Tốc (Gốc)'),
  'Hạ Hầu Uyên': GeneralBaseStats(
      'Ngụy', 'Kỵ', 'M', 218, 115, 170, 238, 'Tập Kích Thần Tốc (Gốc)'),
  'Tào Tháo': GeneralBaseStats(
      'Ngụy', 'Thuẫn', 'M', 135, 206, 220, 134, 'Gian Hùng Loạn Thế'),
  'Tuân Úc': GeneralBaseStats(
      'Ngụy', 'Cung', 'M', 46, 242, 150, 131, 'Bày Mưu Tiến Cử'),
  'Quách Gia': GeneralBaseStats(
      'Ngụy', 'Cung', 'M', 45, 241, 169, 134, 'Tính Toán Hoàn Hảo'),
  'Hứa Chử': GeneralBaseStats(
      'Ngụy', 'Thương', 'M', 238, 64, 169, 186, 'Cởi Áo Huyết Chiến'),
  'Hạ Hầu Đôn': GeneralBaseStats(
      'Ngụy', 'Kỵ', 'M', 210, 118, 204, 151, 'Cương Liệt'),
  'Chân Lạc': GeneralBaseStats(
      'Ngụy', 'Cung', 'F', 32, 200, 176, 126, 'Gió Thổi Tuyết Bay'),
  'Tào Nhân': GeneralBaseStats(
      'Ngụy', 'Thuẫn', 'M', 142, 148, 219, 114, 'Cố Thủ Tương Phàn'),
  'Trương Cáp': GeneralBaseStats(
      'Ngụy', 'Thương', 'M', 221, 116, 187, 154, 'Đại Phá Nhai Đình'),
  'Trình Dục': GeneralBaseStats(
      'Ngụy', 'Cung', 'M', 73, 222, 162, 174, 'Anh Dũng Xuất Chúng'),
  // Quần
  'Thái Văn Cơ':
      GeneralBaseStats('Quần', 'Cung', 'F', 60, 218, 140, 145, 'Thơ Bi Phẫn'),
  'Lã Bố': GeneralBaseStats(
      'Quần', 'Kỵ', 'M', 272, 82, 185, 198, 'Dũng Mãnh Vô Địch'),
  'Nhan Lương': GeneralBaseStats(
      'Quần', 'Thương', 'M', 230, 95, 175, 170, 'Sức Mạnh Phi Thường'),
  'Văn Xú': GeneralBaseStats(
      'Quần', 'Thương', 'M', 228, 95, 175, 172, 'Giao Chiến Hiển Uy'),
  'Trương Lương':
      GeneralBaseStats('Quần', 'Thuẫn', 'M', 205, 70, 202, 170, 'Yêu Vũ'),
  'Trâu Thị': GeneralBaseStats(
      'Quần', 'Thuẫn', 'F', 35, 185, 168, 145, 'Dáng Vẻ Kiều Diễm'),
  'Hoa Đà':
      GeneralBaseStats('Quần', 'Cung', 'M', 35, 220, 145, 138, 'Ma Phí Tán'),
  'Viên Thiệu': GeneralBaseStats(
      'Quần', 'Cung', 'M', 170, 173, 196, 169, 'Quần Hùng Hội Tụ'),
  'Lý Nho': GeneralBaseStats(
      'Quần', 'Kỵ', 'M', 43, 217, 155, 150, 'Rượu Độc Đoạt Mệnh'),
  'Điêu Thuyền':
      GeneralBaseStats('Quần', 'Kỵ', 'F', 38, 204, 176, 146, 'Bế Nguyệt'),
  'Đổng Trác': GeneralBaseStats(
      'Quần', 'Thuẫn', 'M', 200, 151, 205, 172, 'Quyền Lực Tột Đỉnh'),
  'Trương Giác': GeneralBaseStats(
      'Quần', 'Thuẫn', 'M', 54, 228, 195, 131, 'Trời Vàng Hiển Thánh'),
  'Bàng Đức': GeneralBaseStats(
      'Quần', 'Kỵ', 'M', 214, 106, 169, 194, 'Vượt Khó Xông Pha'),
  'Trương Bảo': GeneralBaseStats(
      'Quần', 'Thuẫn', 'M', 77, 202, 177, 144, 'Yêu Phong Nổi Lên'),
  'Hoa Hùng': GeneralBaseStats(
      'Quần', 'Kỵ', 'M', 213, 72, 168, 195, 'Diễu Võ Dương Oai'),
  // Thục
  'Trương Phi': GeneralBaseStats(
      'Thục', 'Thương', 'M', 252, 98, 200, 185, 'Địch Lại Vạn Người'),
  'Quan Vũ': GeneralBaseStats('Thục', 'Kỵ', 'M', 248, 145, 205, 180, 'Chấn Uy'),
  'Hoàng Trung': GeneralBaseStats(
      'Thục', 'Cung', 'M', 232, 115, 175, 175, 'Định Quân Dương Uy'),
  'Từ Thứ': GeneralBaseStats(
      'Thục', 'Kỵ', 'M', 202, 232, 175, 188, 'Khiêm Nhường Học Hỏi'),
  'Lưu Bị': GeneralBaseStats(
      'Thục', 'Thuẫn', 'M', 150, 215, 212, 138, 'Đưa Dân Vượt Sông'),
  'Hoàng Nguyệt Anh': GeneralBaseStats(
      'Thục', 'Cung', 'F', 46, 212, 166, 136, 'Mộc Ngưu Lưu Mã'),
  'Gia Cát Lượng': GeneralBaseStats(
      'Thục', 'Cung', 'M', 73, 260, 215, 131, 'Thuyền Cỏ Mượn Tên'),
  'Mã Siêu': GeneralBaseStats(
      'Thục', 'Kỵ', 'M', 243, 103, 180, 189, 'Phi Ngựa Múa Thương'),
  'Triệu Vân': GeneralBaseStats(
      'Thục', 'Kỵ', 'M', 236, 145, 204, 169, 'Bảy Vào Bảy Ra'),
  'Quan Bình': GeneralBaseStats(
      'Thục', 'Thương', 'M', 217, 97, 175, 181, 'Long Ngâm Tứ Hải'),
  'Chu Thương': GeneralBaseStats(
      'Thục', 'Kỵ', 'M', 166, 116, 201, 157, 'Trung Liệt Dũng Cảm'),
};

const List<SimTeamSpec> kDefaultPvpBenchmarks = [
  SimTeamSpec(
    name: 'Meta #1: Tào-Viên-Mã Siêu (Vảy Cá)',
    formation: 'Vảy Cá',
    units: [
      SimUnitSpec(
          name: 'Tào Tháo',
          pos: 'front',
          statFocus: 'thong',
          tactics: ['Dồn Sức Chờ', 'Thanh Nang Cấp Cứu']),
      SimUnitSpec(
          name: 'Viên Thiệu',
          pos: 'back',
          statFocus: 'tri',
          tactics: ['Đúc Giáp Hạ Khiên', 'Văn Trị Võ Công']),
      SimUnitSpec(
          name: 'Mã Siêu',
          pos: 'back',
          statFocus: 'vo',
          tactics: ['Bát Chiến', 'Thiết Kỵ Càn Quét']),
    ],
  ),
  SimTeamSpec(
    name: 'Meta #2: Gia Cát-Từ Thứ-HNA (Cánh Cung)',
    formation: 'Cánh Cung',
    units: [
      SimUnitSpec(
          name: 'Hoàng Nguyệt Anh',
          pos: 'front',
          statFocus: 'tri',
          tactics: ['Quan Sát Tinh Tường', 'Đúc Giáp Hạ Khiên']),
      SimUnitSpec(
          name: 'Gia Cát Lượng',
          pos: 'back',
          statFocus: 'tri',
          tactics: ['Cuồng Phong Nổi Lên', 'Đánh Bất Ngờ']),
      SimUnitSpec(
          name: 'Từ Thứ',
          pos: 'back',
          statFocus: 'tri',
          tactics: ['Văn Trị Võ Công', 'Bó Tay Bất Lực']),
    ],
  ),
  SimTeamSpec(
    name: 'Meta #3: Ngô Chu Du-Tôn Sách-Từ Thịnh (Cánh Nhạn)',
    formation: 'Cánh Nhạn',
    units: [
      SimUnitSpec(
          name: 'Từ Thịnh',
          pos: 'front',
          statFocus: 'thong',
          tactics: ['Đúc Giáp Hạ Khiên', 'Né Tránh Nhuệ Khí'],
          thaoLuoc: ['Nghi Thành']),
      SimUnitSpec(
          name: 'Tôn Sách',
          pos: 'front',
          statFocus: 'vo',
          tactics: ['Tập Kích Thần Tốc', 'Lâm Nguy Dũng Mãnh'],
          thaoLuoc: ['Vô Cụ']),
      SimUnitSpec(
          name: 'Chu Du',
          pos: 'back',
          statFocus: 'tri',
          tactics: ['Sét Đánh Trên Đầu', 'Kế Hay Liên Tiếp']),
    ],
  ),
  SimTeamSpec(
    name: 'Meta #4: Thục Vuông Tròn Hoàng Trung',
    formation: 'Vuông Tròn',
    units: [
      SimUnitSpec(
          name: 'Lưu Bị',
          pos: 'front',
          statFocus: 'tri',
          tactics: ['Mặc Giáp Cầm Binh', 'Né Tránh Nhuệ Khí'],
          thaoLuoc: ['Nhân Nghĩa Luận']),
      SimUnitSpec(
          name: 'Trương Phi',
          pos: 'front',
          statFocus: 'vo',
          tactics: ['Uy Danh Hiển Hách', 'Trảm Tướng Đoạt Cờ'],
          thaoLuoc: ['Tân Đình Hầu Đao Minh']),
      SimUnitSpec(
          name: 'Hoàng Trung',
          pos: 'back',
          statFocus: 'vo',
          tactics: ['Dáng Vẻ Dũng Mãnh', 'Dũng Quán Tam Quân']),
    ],
  ),
];

const List<SimTeamSpec> kDefaultNpcBenchmarks = [
  SimTeamSpec(
    name: 'NPC #1: Đạo 2 Healer + Chống Cự (33k)',
    formation: 'Vuông Tròn',
    troopsPerUnit: 11000,
    units: [
      SimUnitSpec(
          name: 'Thái Văn Cơ',
          pos: 'front',
          statFocus: 'tri',
          tactics: ['Đúc Giáp Hạ Khiên', 'Uống Rượu Ca Hát']),
      SimUnitSpec(
          name: 'Hoa Đà',
          pos: 'front',
          statFocus: 'tri',
          tactics: ['Bày Mưu Tính Kế', 'Né Tránh Nhuệ Khí']),
      SimUnitSpec(
          name: 'Hoàng Trung',
          pos: 'back',
          statFocus: 'vo',
          tactics: ['Dáng Vẻ Dũng Mãnh', 'Tập Kích Đêm']),
    ],
  ),
  SimTeamSpec(
    name: 'NPC #2: Đạo Full Mưu Lược + Cạn Lương (36k)',
    formation: 'Cánh Cung',
    troopsPerUnit: 12000,
    units: [
      SimUnitSpec(
          name: 'Tôn Kiên',
          pos: 'front',
          statFocus: 'thong',
          tactics: ['Đúc Giáp Hạ Khiên', 'Dựng Cờ Khởi Nghĩa']),
      SimUnitSpec(
          name: 'Lã Mông',
          pos: 'back',
          statFocus: 'tri',
          tactics: ['Phá Đê Diệt Địch', 'Bày Mưu Tính Kế']),
      SimUnitSpec(
          name: 'Từ Thứ',
          pos: 'back',
          statFocus: 'tri',
          tactics: ['Nói Cười Diệt Địch', 'Bó Tay Bất Lực']),
    ],
  ),
  SimTeamSpec(
    name: 'NPC #3: Đạo Binh Đao Đất 12 (45k)',
    formation: 'Cánh Nhạn',
    troopsPerUnit: 15000,
    units: [
      SimUnitSpec(
          name: 'Từ Thịnh',
          pos: 'front',
          statFocus: 'thong',
          tactics: ['Đúc Giáp Hạ Khiên', 'Né Tránh Nhuệ Khí']),
      SimUnitSpec(
          name: 'Tôn Sách',
          pos: 'front',
          statFocus: 'vo',
          tactics: ['Trảm Tướng Đoạt Cờ', 'Uy Danh Hiển Hách']),
      SimUnitSpec(
          name: 'Thái Sử Từ',
          pos: 'back',
          statFocus: 'vo',
          tactics: ['Binh Quý Thần Tốc', 'Tập Kích Đêm']),
    ],
  ),
];

class _UnitState {
  final String name;
  final int teamId;
  final String pos;
  final String faction;
  final String troopType;
  final String gender;
  double vo;
  double tri;
  double thong;
  double cd;
  final String sig;
  final List<String> tactics;
  final List<String> thaoLuoc;
  final List<String> specials;
  final double maxTroops;
  double troops;

  double dmgRed = 0;
  double binhDaoRed = 0;
  double muuLuocRed = 0;
  double pursuitRed = 0;
  double dmgInc = 0;
  double activeProbBonus = 0;
  double activeDmgBonus = 0;
  double pursuitDmgBonus = 0;
  double normalDmgBonus = 0;
  double penetration = 0;
  double comboRate = 0;
  double counterRate = 0;
  double counterDmgBonus = 0;
  double evadeRate = 0;
  double critRate = 0;
  double magicCritRate = 0;
  double critDmgMult = 1.50;
  double lifestealPhys = 0;
  double lifestealMagic = 0;
  double healMult = 1.0;

  int chongCu = 0;
  int tinhTao = 0;
  int kinhSo = 0;
  int tuocVuKhi = 0;
  int hetKe = 0;
  int honLoan = 0;
  int canLuong = 0;
  int soHai = 0;
  int luLut = 0;
  int baoTo = 0;
  int hoaCong = 0;
  int suyYeu = 0;
  _UnitState? khieuKhichBy;
  int khieuKhichTurns = 0;
  double extraDmgTaken = 0;
  int extraDmgTakenTurns = 0;
  int neTranhTurns = 0;
  int khinhTrangTurns = 0;
  int vienDaoTurns = 0;
  int cuuChuTurns = 0;
  bool cuuChuUsed = false;
  int bayNhanhTurns = 0;
  int xuyenMayTurns = 0;
  int vanTuongTurns = 0;
  bool khoacGiap = false;
  bool chapDue = false;
  int kieuDiemStacks = 0;

  int tichLuc = 0;
  int dqStacks = 0;
  int dqAttacks = 0;
  int qsStacks = 0;
  int dvStacks = 0;
  int htStacks = 0;
  int cuuChienStacks = 0;
  int tapKhiStacks = 0;
  int healCountAlly = 0;
  final List<String> prepSkills = [];
  int counterUsedThisTurn = 0;
  int noicuoiUsedThisTurn = 0;
  int thuyenCoUsedThisTurn = 0;
  bool duoiGiacUsed = false;

  int khoNhucRedTurns = 0;
  int vungNhuRedTurns = 0;
  int bocLotStacks = 0;
  int bocLotTurns = 0;
  int cuongLietDebuffTurns = 0;
  int troiVangTurns = 0;
  int layTinhTurns = 0;
  _UnitState? hoaCongSrc;
  _UnitState? baoToSrc;
  _UnitState? luLutSrc;

  int deathTurn = 0;
  double totalDmg = 0;
  double totalHeal = 0;
  int activeProcs = 0;

  _UnitState({
    required this.name,
    required this.teamId,
    required this.pos,
    required this.faction,
    required this.troopType,
    required this.gender,
    required this.vo,
    required this.tri,
    required this.thong,
    required this.cd,
    required this.sig,
    required this.tactics,
    required this.thaoLuoc,
    required this.specials,
    required this.maxTroops,
    required this.troops,
  });

  bool get alive => troops > 0.5;

  List<String> get allSkills => [sig, ...tactics];

  bool hasDebuff() =>
      kinhSo > 0 ||
      tuocVuKhi > 0 ||
      hetKe > 0 ||
      honLoan > 0 ||
      canLuong > 0 ||
      soHai > 0 ||
      luLut > 0 ||
      baoTo > 0 ||
      hoaCong > 0 ||
      suyYeu > 0 ||
      extraDmgTakenTurns > 0;

  bool hasControl() =>
      kinhSo > 0 ||
      tuocVuKhi > 0 ||
      hetKe > 0 ||
      honLoan > 0 ||
      canLuong > 0 ||
      suyYeu > 0 ||
      khieuKhichTurns > 0;

  bool isControlled(String flag) {
    if (tinhTao > 0) return false;
    switch (flag) {
      case 'kinh_so':
        return kinhSo > 0;
      case 'tuoc_vu_khi':
        return tuocVuKhi > 0;
      case 'het_ke':
        return hetKe > 0;
      case 'hon_loan':
        return honLoan > 0;
      case 'can_luong':
        return canLuong > 0;
      case 'suy_yeu':
        return suyYeu > 0;
      default:
        return false;
    }
  }

  int cleanse(int count) {
    var cleared = 0;
    if (cleared < count && kinhSo > 0) {
      kinhSo = 0;
      cleared++;
    }
    if (cleared < count && hetKe > 0) {
      hetKe = 0;
      cleared++;
    }
    if (cleared < count && tuocVuKhi > 0) {
      tuocVuKhi = 0;
      cleared++;
    }
    if (cleared < count && honLoan > 0) {
      honLoan = 0;
      cleared++;
    }
    if (cleared < count && canLuong > 0) {
      canLuong = 0;
      cleared++;
    }
    if (cleared < count && suyYeu > 0) {
      suyYeu = 0;
      cleared++;
    }
    if (cleared < count && soHai > 0) {
      soHai = 0;
      cleared++;
    }
    if (cleared < count && hoaCong > 0) {
      hoaCong = 0;
      cleared++;
    }
    if (cleared < count && luLut > 0) {
      luLut = 0;
      cleared++;
    }
    if (cleared < count && baoTo > 0) {
      baoTo = 0;
      cleared++;
    }
    if (cleared < count && extraDmgTakenTurns > 0) {
      extraDmgTakenTurns = 0;
      extraDmgTaken = 0;
      cleared++;
    }
    return cleared;
  }
}

List<_UnitState> _buildTeam(
  SimTeamSpec spec,
  int teamId,
  String mode,
  List<double>? initialTroops,
) {
  final form = kFormations[spec.formation] ?? kFormations['Cánh Cung']!;
  final troopsEach = spec.troopsPerUnit;
  final units = <_UnitState>[];
  final factions = <String>[];
  final troopTypes = <String>{};

  for (var i = 0; i < spec.units.length; i++) {
    final us = spec.units[i];
    final base = kSimGenerals[us.name] ??
        const GeneralBaseStats('Quần', 'Thương', 'M', 180, 150, 175, 160, '');
    factions.add(base.faction);
    troopTypes.add(base.troopType);

    final lvlScale = math.max(0.55, 1.0 - (50 - us.level) * 0.012);
    var vo = base.vo * lvlScale;
    var tri = base.tri * lvlScale;
    var thong = base.thong * lvlScale;
    var cd = base.cd * lvlScale;

    final freePts = 50.0 + 10.0 * us.stars;
    switch (us.statFocus) {
      case 'vo':
        vo += freePts;
      case 'tri':
        tri += freePts;
      case 'thong':
        thong += freePts;
      case 'cd':
        cd += freePts * 0.75;
        vo += freePts * 0.25;
      case 'vo_thong':
        vo += freePts * 0.50;
        thong += freePts * 0.50;
      case 'vo_cd':
        vo += freePts * 0.65;
        cd += freePts * 0.35;
      default:
        vo += freePts;
    }

    if (us.hasCustomGear) {
      vo += us.bonusVo;
      tri += us.bonusTri;
      thong += us.bonusThong;
      cd += us.bonusCd;
    } else {
      if (us.statFocus == 'vo' || us.statFocus == 'vo_cd') {
        vo += 14;
        cd += 12;
        thong += 8;
      } else if (us.statFocus == 'tri') {
        tri += 14;
        thong += 10;
        cd += 10;
      } else if (us.statFocus == 'thong') {
        thong += 14;
        tri += 10;
        vo += 8;
      } else {
        vo += 10;
        thong += 10;
        cd += 10;
      }
    }

    final curTroops = (initialTroops != null && i < initialTroops.length)
        ? initialTroops[i]
        : troopsEach;
    final tl = List<String>.from(us.thaoLuoc);
    if (tl.isEmpty) {
      if (us.name == 'Trương Phi') tl.add('Tân Đình Hầu Đao Minh');
      if (us.name == 'Lã Bố') tl.add('Khiêu Chiến');
      if (us.name == 'Lưu Bị') tl.add('Nhân Nghĩa Luận');
      if (us.name == 'Từ Thịnh') tl.add('Nghi Thành');
      if (us.name == 'Quan Vũ') tl.add('Ngạo Thượng');
    }

    units.add(
      _UnitState(
        name: us.name,
        teamId: teamId,
        pos: us.pos,
        faction: base.faction,
        troopType: base.troopType,
        gender: base.gender,
        vo: vo,
        tri: tri,
        thong: thong,
        cd: cd,
        sig: base.signature,
        tactics: List<String>.from(us.tactics),
        thaoLuoc: tl,
        specials: List<String>.from(us.specials),
        maxTroops: troopsEach,
        troops: curTroops,
      ),
    );
  }

  // 3/3 cùng phe: +10% toàn bộ thuộc tính lõi
  if (factions.length == 3 && factions.toSet().length == 1) {
    for (final u in units) {
      u.vo *= 1.10;
      u.tri *= 1.10;
      u.thong *= 1.10;
      u.cd *= 1.10;
    }
  }

  final distinctTypes = troopTypes.length == 3;

  for (final u in units) {
    if (u.pos == 'front') {
      u.dmgRed += form.frontDmgRed;
      u.thong += form.frontThong;
      u.dmgInc += form.frontDmgInc;
      u.evadeRate += form.frontEvade;
    } else {
      u.dmgInc += form.backDmgInc;
      u.comboRate += form.backCombo;
      u.dmgRed += form.backDmgRed;
      u.critRate += form.backCrit;
      u.magicCritRate += form.backCrit;
    }
    if (distinctTypes) {
      u.dmgRed += 0.05;
    }

    final allS = u.allSkills;
    if (allS.contains('Cấm Quân Thận Trọng')) u.thong += 30;
    if (allS.contains('Cái Ác Thuở Xưa')) u.counterRate += 0.60;
    if (allS.contains('Dũng Quán Tam Quân')) u.lifestealPhys += 0.30;
    if (allS.contains('Dáng Vẻ Dũng Mãnh')) {
      u.comboRate += 0.60;
      u.dmgInc += 0.10;
    }
    if (allS.contains('Hiền Tài Phò Tá')) u.magicCritRate += 0.24;
    if (allS.contains('Chiến Dưỡng Chiến')) u.vo += 20;
    if (allS.contains('Thần Linh Giúp Sức')) {
      u.activeProbBonus += 0.08;
      u.activeDmgBonus += 0.15;
    }
    if (allS.contains('Lâm Nguy Dũng Mãnh')) {
      u.counterRate += 0.40;
      u.binhDaoRed += 0.10;
    }
    if (allS.contains('Dáng Vẻ Kiều Diễm')) u.kieuDiemStacks = 8;
    if (allS.contains('Không Thể Ngăn Chặn')) {
      u.penetration += 0.16;
      u.dmgInc += 0.35;
    }

    // Thao lược cá nhân
    final tl = u.thaoLuoc.toSet();
    if (tl.contains('Tân Đình Hầu Đao Minh')) u.activeProbBonus += 0.45;
    if (tl.contains('Khiêu Chiến')) u.binhDaoRed += 0.07;
    if (tl.contains('Nhân Nghĩa Luận')) u.healMult += 0.12;
    if (tl.contains('Thái Bình')) {
      u.activeProbBonus += 0.12;
      u.activeDmgBonus += 0.12;
      u.troiVangTurns = 4;
    }
    if (tl.contains('Chiết Võ')) {
      u.vo += 10;
      u.counterDmgBonus += 0.20;
    }
    if (tl.contains('Khuyến Học')) u.muuLuocRed += 0.06;
    if (tl.contains('Quỷ Mưu')) u.activeDmgBonus += 0.08;
    if (tl.contains('Cơ Động')) u.activeProbBonus += 0.03;
    if (tl.contains('Động Viên')) u.healMult += 0.06;
    if (tl.contains('Luyện Sĩ')) u.thong += 15;
    if (tl.contains('Giữ Đất') && u.pos == 'front') u.dmgRed += 0.05;
    if (tl.contains('Trị Quốc Luận')) u.dmgRed += 0.07;
    if (tl.contains('Võ Nữ Truyện')) {
      u.dmgInc += 0.05;
      u.comboRate += 0.12;
    }

    // Đặc kỹ trang bị & ngựa
    final sp = u.specials.toSet();
    if (sp.contains('Thủ Tâm')) u.critDmgMult += 0.05;
    if (sp.contains('Linh Tâm')) u.critDmgMult += 0.05;
    if (sp.contains('Tĩnh Lặng')) u.pursuitRed += 0.05;
    if (sp.contains('Linh Xảo')) u.evadeRate += 0.02;
    if (sp.contains('Chiếu Ảnh')) u.dmgInc += 0.02;
    if (sp.contains('Toái Nham')) u.penetration += 0.02;
    if (sp.contains('Phá Lỗ') && mode == 'NPC') u.dmgInc += 0.07;
    if (sp.contains('Bay Nhanh')) {
      u.cd += 10;
      u.bayNhanhTurns = 2;
    }
  }

  for (final u in units) {
    if (u.thaoLuoc.contains('Đại Phá')) {
      final backs = units.where((a) => a.pos == 'back').toList();
      if (backs.isNotEmpty) backs.first.dmgInc += 0.055;
    }
    if (u.thaoLuoc.contains('Tiên Dũng') && units.isNotEmpty) {
      final bestVo = units.reduce((a, b) => a.vo >= b.vo ? a : b);
      bestVo.dmgInc += 0.05;
    }
  }

  return units;
}

class _BattleOutcome {
  final String result; // 'win' | 'draw' | 'loss'
  final double remA;
  final double remB;
  final List<double> troopsAList;
  final double killedB;
  final bool frontEarlyDeath;
  final int fedJiacat;
  final int fedZhouyu;

  const _BattleOutcome({
    required this.result,
    required this.remA,
    required this.remB,
    required this.troopsAList,
    required this.killedB,
    required this.frontEarlyDeath,
    required this.fedJiacat,
    required this.fedZhouyu,
  });
}

class _BattleRunner {
  final math.Random rng;
  final String mode;
  late final List<_UnitState> teamA;
  late final List<_UnitState> teamB;
  late final List<List<_UnitState>> teams;
  int turn = 0;
  double globalDmgRed = 0;
  final List<int> jiacatProcs = [0, 0];
  final List<int> zhouyuProcs = [0, 0];
  final List<int> machaoProcs = [0, 0];
  final Map<String, DynamicTacticSpec> customTactics;

  _BattleRunner(
    SimTeamSpec specA,
    SimTeamSpec specB,
    this.rng, {
    this.mode = 'PVP',
    List<double>? initialTroopsA,
    this.customTactics = const {},
  }) {
    teamA = _buildTeam(specA, 0, mode, initialTroopsA);
    teamB = _buildTeam(specB, 1, mode, null);
    teams = [teamA, teamB];
  }

  DynamicTacticSpec? _customSpec(String skill) {
    if (kVerifiedSimTactics.contains(skill) ||
        kEstimatedEnemyTactics.contains(skill)) {
      return null;
    }
    final spec = customTactics[skill];
    if (spec == null || !spec.isUsable) return null;
    return spec;
  }

  void _executeDynamicEffect(
    _UnitState u,
    DynamicTacticSpec spec, {
    required bool isActive,
    required bool isPursuit,
  }) {
    final allies = alliesOf(u);
    final enemies = enemiesOf(u);
    if (enemies.isEmpty && allies.isEmpty) return;

    if (spec.cleanse && allies.isNotEmpty) {
      final low = allies.reduce((a, b) => a.troops <= b.troops ? a : b);
      low.cleanse(2);
    }
    if (spec.chongCu && allies.isNotEmpty) {
      for (final a
          in _sample(allies, math.min(spec.targetCount, allies.length))) {
        a.chongCu = math.min(2, a.chongCu + 1);
      }
    }
    if (spec.healCoeff > 0 && allies.isNotEmpty) {
      if (spec.targetCount == 1) {
        final low = allies.reduce((a, b) => a.troops <= b.troops ? a : b);
        _heal(u, low, spec.healCoeff);
      } else {
        for (final a
            in _sample(allies, math.min(spec.targetCount, allies.length))) {
          _heal(u, a, spec.healCoeff);
        }
      }
    }
    if (spec.dmgCoeff > 0 && enemies.isNotEmpty) {
      final picked =
          _sample(enemies, math.min(spec.targetCount, enemies.length));
      for (final e in picked) {
        if (spec.isHybrid) {
          _dealDamage(u, e, spec.dmgCoeff, 'phys',
              isActive: isActive, isPursuit: isPursuit);
          _dealDamage(u, e, spec.dmgCoeff, 'magic',
              isActive: isActive, isPursuit: isPursuit);
        } else {
          _dealDamage(
            u,
            e,
            spec.dmgCoeff,
            spec.isMagic ? 'magic' : 'phys',
            isActive: isActive,
            isPursuit: isPursuit,
          );
        }
        for (final deb in spec.debuffs) {
          _applyDebuff(u, e, deb, 2);
        }
      }
    } else if (spec.debuffs.isNotEmpty && enemies.isNotEmpty) {
      final picked =
          _sample(enemies, math.min(spec.targetCount, enemies.length));
      for (final e in picked) {
        for (final deb in spec.debuffs) {
          _applyDebuff(u, e, deb, 2);
        }
      }
    }
  }

  List<_UnitState> alliesOf(_UnitState u) =>
      teams[u.teamId].where((x) => x.alive).toList();

  List<_UnitState> enemiesOf(_UnitState u) =>
      teams[1 - u.teamId].where((x) => x.alive).toList();

  T _choice<T>(List<T> items) => items[rng.nextInt(items.length)];

  List<T> _sample<T>(List<T> items, int k) {
    if (items.length <= k) return List<T>.from(items);
    final copy = List<T>.from(items);
    for (var i = 0; i < k; i++) {
      final j = i + rng.nextInt(copy.length - i);
      final tmp = copy[i];
      copy[i] = copy[j];
      copy[j] = tmp;
    }
    return copy.sublist(0, k);
  }

  _UnitState? _pickTarget(
    _UnitState attacker, {
    double preferBack = 0.0,
    bool lowestHp = false,
    bool lowestThong = false,
  }) {
    if (attacker.isControlled('hon_loan') && rng.nextDouble() < 0.50) {
      final pool = [...teamA, ...teamB]
          .where((x) => x.alive && !identical(x, attacker))
          .toList();
      return pool.isEmpty ? null : _choice(pool);
    }
    final enemies = enemiesOf(attacker);
    if (enemies.isEmpty) return null;
    if (lowestHp) {
      return enemies.reduce((a, b) => a.troops <= b.troops ? a : b);
    }
    if (lowestThong) {
      return enemies.reduce((a, b) => a.thong <= b.thong ? a : b);
    }
    if (preferBack > 0 && rng.nextDouble() < preferBack) {
      final backs = enemies.where((e) => e.pos == 'back').toList();
      if (backs.isNotEmpty) return _choice(backs);
    }
    final frontsCount = enemies.where((e) => e.pos == 'front').length;
    var totalW = 0.0;
    final weights = <double>[];
    for (final e in enemies) {
      final baseW = e.pos == 'front' ? (frontsCount == 1 ? 0.60 : 0.40) : 0.20;
      final w = math.max(0.05, baseW * (0.4 + 0.6 * (e.troops / e.maxTroops)));
      weights.add(w);
      totalW += w;
    }
    var r = rng.nextDouble() * totalW;
    for (var i = 0; i < enemies.length; i++) {
      r -= weights[i];
      if (r <= 0) return enemies[i];
    }
    return enemies.last;
  }

  void _applyDebuff(
      _UnitState source, _UnitState target, String attr, int turns) {
    if (!target.alive) return;
    if (attr == 'tuoc_vu_khi' &&
        turn == 1 &&
        target.specials.contains('Bạo Dạn')) {
      return;
    }
    switch (attr) {
      case 'kinh_so':
        target.kinhSo = math.max(target.kinhSo, turns);
      case 'tuoc_vu_khi':
        target.tuocVuKhi = math.max(target.tuocVuKhi, turns);
      case 'het_ke':
        target.hetKe = math.max(target.hetKe, turns);
      case 'hon_loan':
        target.honLoan = math.max(target.honLoan, turns);
      case 'can_luong':
        target.canLuong = math.max(target.canLuong, turns);
      case 'so_hai':
        target.soHai = math.max(target.soHai, turns);
      case 'lu_lut':
        target.luLut = math.max(target.luLut, turns);
        target.luLutSrc = source;
      case 'bao_to':
        target.baoTo = math.max(target.baoTo, turns);
        target.baoToSrc = source;
      case 'hoa_cong':
        target.hoaCong = math.max(target.hoaCong, turns);
        target.hoaCongSrc = source;
      case 'suy_yeu':
        target.suyYeu = math.max(target.suyYeu, turns);
    }

    if (source.tactics.contains('Bóc Lột Tàn Nhẫn')) {
      _heal(source, source, 0.40, statVal: (source.tri + source.thong) * 0.55);
      source.bocLotStacks = math.min(4, source.bocLotStacks + 1);
      source.bocLotTurns = 2;
    }

    for (final ally in alliesOf(source)) {
      if (ally.sig == 'Ứng Biến Thắng Địch' && rng.nextDouble() < 0.75) {
        zhouyuProcs[ally.teamId]++;
        _dealDamage(ally, target, 1.15, 'magic');
        if (rng.nextDouble() < 0.35) {
          _heal(ally, ally, 0.75, statVal: ally.tri);
        }
      }
      if (ally.tactics.contains('Nói Cười Diệt Địch') &&
          ally.noicuoiUsedThisTurn < 2 &&
          rng.nextDouble() < 0.60) {
        ally.noicuoiUsedThisTurn++;
        final t2 = _pickTarget(ally);
        if (t2 != null) _dealDamage(ally, t2, 1.10, 'magic');
      }
    }
  }

  double _heal(_UnitState source, _UnitState target, double coeff,
      {double? statVal}) {
    if (!target.alive || target.isControlled('can_luong')) return 0.0;
    final s = statVal ?? source.tri;
    final troopScale =
        0.35 + 0.65 * math.sqrt(math.max(0.0, source.troops) / 10000.0);
    final diBonus =
        (source.thaoLuoc.contains('Diên Khí') && target.pos == 'front')
            ? 1.08
            : 1.0;
    final amount = 420.0 *
        coeff *
        (s / 200.0) *
        troopScale *
        source.healMult *
        target.healMult *
        diBonus;
    final actual =
        math.min(target.maxTroops - target.troops, math.max(0.0, amount));
    target.troops += actual;
    source.totalHeal += actual;

    if (source.thaoLuoc.contains('Nhân Nghĩa Luận') && actual > 0) {
      source.healCountAlly++;
      if (source.healCountAlly % 4 == 0) {
        final allies = alliesOf(source);
        if (allies.isNotEmpty) {
          final picked = _choice(allies);
          picked.tinhTao = math.max(1, picked.tinhTao);
        }
      }
    }
    if (source.thaoLuoc.contains('Viện Đạo') && actual > 0) {
      final allies = alliesOf(source);
      if (allies.isNotEmpty) {
        final low = allies.reduce((a, b) => a.troops <= b.troops ? a : b);
        if (identical(target, low)) {
          target.vienDaoTurns = math.max(target.vienDaoTurns, 1);
        }
      }
    }
    return actual;
  }

  double _dealDamage(
    _UnitState attacker,
    _UnitState target,
    double coeff,
    String dmgType, {
    bool isActive = false,
    bool isPursuit = false,
    bool isNormal = false,
    bool isThuyenCo = false,
  }) {
    if (!attacker.alive || !target.alive) return 0.0;

    if (target.teamId != attacker.teamId) {
      for (final ally in alliesOf(target)) {
        if (ally.sig == 'Bách Lý Nghi Thành' && turn <= 4) {
          final prob = math.min(0.42, 0.25 + (ally.thong - 180) * 0.0012);
          if (rng.nextDouble() < prob) {
            target.chongCu = math.min(2, target.chongCu + 1);
          }
        }
      }
      if (target.tactics.contains('Hết Lòng Tương Trợ') &&
          rng.nextDouble() < 0.50) {
        final others =
            alliesOf(target).where((a) => !identical(a, target)).toList();
        for (final a in _sample(others, math.min(2, others.length))) {
          _heal(target, a, 0.50, statVal: (target.tri + target.thong) * 0.55);
        }
      }
    }

    final evade = target.evadeRate +
        ((target.sig == 'Yêu Vũ' && target.activeProcs > 0) ? 0.25 : 0.0);
    if (evade > 0 && rng.nextDouble() < math.min(0.60, evade)) {
      return 0.0;
    }

    final pen =
        attacker.penetration + (attacker.xuyenMayTurns > 0 ? 0.05 : 0.0);
    final troopScale =
        0.25 + 0.75 * math.sqrt(math.max(0.0, attacker.troops) / 10000.0);
    final double base;
    if (dmgType == 'phys') {
      final effThong = math.max(50.0, target.thong * (1.0 - pen));
      final ratio =
          math.max(0.32, math.pow(attacker.vo / effThong, 1.05).toDouble());
      base = 475.0 * coeff * ratio * troopScale;
    } else {
      final effTri = math.max(48.0, target.tri * (1.0 - pen));
      final ratio =
          math.max(0.35, math.pow(attacker.tri / effTri, 1.15).toDouble());
      base = 550.0 * coeff * ratio * troopScale;
    }

    var mult = 1.0 + attacker.dmgInc;
    if (isActive) mult += attacker.activeDmgBonus;
    if (isPursuit) mult += attacker.pursuitDmgBonus;
    if (isNormal) mult += attacker.normalDmgBonus;
    if (attacker.thaoLuoc.contains('Thời Lợi') && target.hasDebuff()) {
      mult += 0.08;
    }
    if (attacker.thaoLuoc.contains('Ngạo Thượng') &&
        target.troops > attacker.troops) {
      mult += 0.10;
    }
    if (attacker.isControlled('suy_yeu')) mult *= 0.65;
    if (attacker.cuongLietDebuffTurns > 0) mult *= 0.70;
    if (turn <= 3 && globalDmgRed > 0) mult *= (1.0 - globalDmgRed);

    if (dmgType == 'phys' && rng.nextDouble() < attacker.critRate) {
      mult *= attacker.critDmgMult;
    } else if (dmgType == 'magic' &&
        rng.nextDouble() < attacker.magicCritRate) {
      mult *= attacker.critDmgMult;
    }

    var red = target.dmgRed;
    if (target.neTranhTurns > 0) red += 0.26;
    if (target.khinhTrangTurns > 0) red += 0.206;
    if (target.vienDaoTurns > 0) red += 0.065;
    if (target.khoNhucRedTurns > 0) red += 0.38;
    if (target.vungNhuRedTurns > 0) red += 0.30;
    if (target.bocLotTurns > 0 && target.bocLotStacks > 0) {
      red += 0.10 * target.bocLotStacks;
    }
    if (target.sig == 'Cố Thủ Tương Phàn' && turn.isOdd) {
      red += (attacker.pos == 'back' ? 0.30 : 0.15);
    }
    if (target.layTinhTurns > 0 &&
        ((turn.isOdd && dmgType == 'phys') ||
            (turn.isEven && dmgType == 'magic'))) {
      red += 0.22;
    }
    if (dmgType == 'phys') {
      red += target.binhDaoRed + (target.khoacGiap ? 0.20 : 0.0);
    } else {
      red += target.muuLuocRed;
    }
    if (isPursuit) red += target.pursuitRed;
    if (attacker.luLut > 0 &&
        alliesOf(target).any((a) => a.thaoLuoc.contains('Nghi Thành'))) {
      red += 0.08;
    }
    for (final ally in alliesOf(target)) {
      if (ally.sig == 'Dáng Vẻ Kiều Diễm' && ally.kieuDiemStacks > 0) {
        red += ally.kieuDiemStacks * 0.02;
        break;
      }
    }

    var takenMult = math.max(0.18, 1.0 - math.min(0.80, red));
    if (target.soHai > 0) takenMult *= 1.10;
    if (target.extraDmgTakenTurns > 0) {
      takenMult *= (1.0 + target.extraDmgTaken);
    }

    var dmg = base * mult * takenMult;
    if (target.chongCu > 0) {
      target.chongCu--;
      dmg *= 0.20;
    }

    final preTroops = target.troops;
    final actual = math.min(target.troops, math.max(0.0, dmg));
    target.troops -= actual;
    attacker.totalDmg += actual;

    if (!target.cuuChuUsed &&
        target.specials.contains('Cứu Chủ') &&
        preTroops > 0 &&
        actual > 0.10 * preTroops) {
      target.cuuChuUsed = true;
      target.thong += 20;
      target.cuuChuTurns = 2;
    }

    if (dmgType == 'phys' &&
        attacker.thaoLuoc.contains('Cửu Chiến') &&
        attacker.cuuChienStacks < 5) {
      attacker.cuuChienStacks++;
      attacker.dmgInc += 0.018;
    }

    if (dmgType == 'phys' && attacker.lifestealPhys > 0 && actual > 0) {
      final lsHeal = actual *
          attacker.lifestealPhys *
          (attacker.isControlled('can_luong') ? 0.30 : 1.0);
      final actH = math.min(attacker.maxTroops - attacker.troops, lsHeal);
      attacker.troops += actH;
      attacker.totalHeal += actH;
    } else if (dmgType == 'magic' &&
        attacker.lifestealMagic > 0 &&
        actual > 0) {
      final lsHeal = actual *
          attacker.lifestealMagic *
          (attacker.isControlled('can_luong') ? 0.30 : 1.0);
      final actH = math.min(attacker.maxTroops - attacker.troops, lsHeal);
      attacker.troops += actH;
      attacker.totalHeal += actH;
    }

    if (target.troops <= 0.5 && target.deathTurn == 0) {
      target.troops = 0;
      target.deathTurn = turn;
    }

    if (!isThuyenCo && actual > 0) {
      for (final cand in [attacker, target]) {
        if (cand.alive &&
            cand.sig == 'Thuyền Cỏ Mượn Tên' &&
            cand.thuyenCoUsedThisTurn < 5) {
          if (rng.nextDouble() < 0.50) {
            cand.thuyenCoUsedThisTurn++;
            jiacatProcs[cand.teamId]++;
            final en = enemiesOf(cand);
            if (en.isNotEmpty) {
              _dealDamage(cand, _choice(en), 0.80, 'magic', isThuyenCo: true);
            }
          }
        }
      }
    }

    if (target.alive) {
      if (target.sig == 'Cương Liệt' &&
          target.teamId != attacker.teamId &&
          rng.nextDouble() < 0.40) {
        attacker.cuongLietDebuffTurns = 2;
        _dealDamage(target, attacker, 0.80, 'phys');
      }
      if (target.sig == 'Cái Ác Thuở Xưa' && target.dvStacks < 5) {
        target.dvStacks++;
        target.counterDmgBonus += 0.20;
        target.thong += 20;
      }
      if (target.sig == 'Dáng Vẻ Kiều Diễm' && target.kieuDiemStacks > 0) {
        target.kieuDiemStacks--;
      }
      if (target.sig == 'Cấm Quân Thận Trọng' && rng.nextDouble() < 0.35) {
        _applyDebuff(target, attacker, 'tuoc_vu_khi', 2);
      }
      if (isNormal &&
          target.counterRate > 0 &&
          target.counterUsedThisTurn < 5) {
        if (!target.isControlled('kinh_so') &&
            !target.isControlled('tuoc_vu_khi')) {
          if (rng.nextDouble() < math.min(0.95, target.counterRate)) {
            target.counterUsedThisTurn++;
            _dealDamage(target, attacker, 1.0 + target.counterDmgBonus, 'phys');
          }
        }
      }
    }

    if (dmgType == 'magic' &&
        attacker.tactics.contains('Hiền Tài Phò Tá') &&
        attacker.htStacks < 4 &&
        rng.nextDouble() < 0.50) {
      attacker.htStacks++;
      attacker.tri += 10;
    }
    if (dmgType == 'magic' &&
        attacker.tactics.contains('Đuổi Giặc Cùng Đường') &&
        !attacker.duoiGiacUsed &&
        rng.nextDouble() < 0.60) {
      attacker.duoiGiacUsed = true;
      final t2 = _pickTarget(attacker);
      if (t2 != null) _dealDamage(attacker, t2, 1.0, 'phys');
    }

    return actual;
  }

  void _startBattle() {
    for (final team in teams) {
      for (final u in team) {
        if (!u.alive) continue;
        final allS = u.allSkills;
        if (allS.contains('Lệnh Đồn Điền')) {
          globalDmgRed = math.max(globalDmgRed, 0.35);
        }
        if (allS.contains('Đưa Dân Vượt Sông')) {
          for (final a in team) {
            a.thong += 18;
          }
        }
        if (allS.contains('Né Tránh Nhuệ Khí')) {
          u.neTranhTurns = 4;
          final others =
              team.where((a) => !identical(a, u) && a.alive).toList();
          if (others.isNotEmpty) _choice(others).neTranhTurns = 4;
        }
        if (allS.contains('Mặc Giáp Cầm Binh')) {
          final fronts =
              team.where((a) => a.pos == 'front' && a.alive).toList();
          final frontT = fronts.isNotEmpty ? fronts.first : u;
          frontT.khoacGiap = true;
          final aliveTeam = team.where((a) => a.alive).toList();
          if (aliveTeam.isNotEmpty) {
            aliveTeam.reduce((a, b) => a.vo >= b.vo ? a : b).chapDue = true;
          }
        }
        if (allS.contains('Gian Hùng Loạn Thế')) {
          for (final a in team) {
            a.dmgRed += 0.18;
            a.lifestealPhys += 0.12;
          }
        }
        if (allS.contains('Thuyền Cỏ Mượn Tên')) {
          u.lifestealMagic = math.max(u.lifestealMagic, 0.24);
        }
        if (allS.contains('Bế Nguyệt')) {
          u.dmgRed += 0.25;
        }
        if (allS.contains('Bảy Vào Bảy Ra')) {
          u.evadeRate = math.min(0.85, u.evadeRate + 0.35);
        }
        if (allS.contains('Thủ Lĩnh Thuyền Gấm')) {
          u.normalDmgBonus += 1.50;
        }
        if (allS.contains('Cởi Áo Huyết Chiến')) {
          u.cd += 20;
          u.vo += 20;
          u.thong = math.max(20, u.thong - 15);
          u.comboRate = math.min(1.0, u.comboRate + 1.0);
        }
        if (allS.contains('Tính Toán Hoàn Hảo')) {
          u.activeProbBonus += 0.06;
          final topTri = team.reduce((a, b) => a.tri >= b.tri ? a : b);
          if (!identical(topTri, u)) topTri.activeProbBonus += 0.06;
        }
        if (allS.contains('Bày Mưu Tiến Cử')) {
          for (final a in team) {
            a.magicCritRate = math.min(0.95, a.magicCritRate + 0.25);
          }
        }
        if (allS.contains('Mãnh Hổ Giang Đông')) {
          for (final a in team) {
            a.activeProbBonus += 0.07;
            a.comboRate = math.min(0.95, a.comboRate + 0.28);
            a.dmgRed += 0.05;
          }
        }
        if (allS.contains('Cố Thủ Tương Phàn')) {
          u.dmgRed += 0.20;
        }
        if (allS.contains('Phò Vương Xưng Bá')) {
          for (final a in team) {
            a.dmgRed += 0.10;
          }
        }
        if (u.thaoLuoc.contains('Binh Lệnh')) {
          final aliveTeam = team.where((x) => x.alive).toList();
          for (final a in _sample(aliveTeam, math.min(2, aliveTeam.length))) {
            a.chongCu = math.min(2, a.chongCu + 1);
          }
        }
        // Áp dụng các chiến pháp Chỉ Huy / Bị Động đã lưu trong DB người dùng
        for (final sk in allS) {
          final dyn = _customSpec(sk);
          if (dyn == null) continue;
          if (dyn.isPassiveOrCommand) {
            final targets = dyn.targetCount >= 2 ? team : [u];
            for (final a in targets) {
              if (dyn.dmgRed > 0) a.dmgRed += dyn.dmgRed;
              if (dyn.dmgInc > 0) a.dmgInc += dyn.dmgInc;
              if (dyn.critBonus > 0) a.critRate += dyn.critBonus;
              if (dyn.magicCritBonus > 0) a.magicCritRate += dyn.magicCritBonus;
              if (dyn.comboBonus > 0) a.comboRate += dyn.comboBonus;
              if (dyn.lifestealBonus > 0) a.lifestealPhys += dyn.lifestealBonus;
              if (dyn.chongCu) a.chongCu = math.min(2, a.chongCu + 1);
            }
          }
        }
      }
    }
  }

  void _startTurn() {
    for (final team in teams) {
      for (final u in team) {
        if (!u.alive) continue;
        u.counterUsedThisTurn = 0;
        u.noicuoiUsedThisTurn = 0;
        u.thuyenCoUsedThisTurn = 0;
        u.duoiGiacUsed = false;
        if (u.sig == 'Dáng Vẻ Kiều Diễm') u.kieuDiemStacks = 8;

        if (turn == 1 && u.thaoLuoc.contains('Nghi Thành')) {
          final enemies = enemiesOf(u);
          for (final e in _sample(enemies, math.min(2, enemies.length))) {
            _applyDebuff(u, e, 'lu_lut', 2);
          }
        }

        if (turn == 2) {
          if (u.specials.contains('Tiên Ngự')) {
            u.chongCu = math.min(2, u.chongCu + 1);
          }
          if (u.specials.contains('Cứu Viện')) {
            final allies = alliesOf(u);
            if (allies.isNotEmpty) _heal(u, _choice(allies), 0.60);
          }
          if (u.specials.contains('Xuyên Mây')) u.xuyenMayTurns = 2;
          if (u.specials.contains('Gió Rít')) {
            final enemies = enemiesOf(u);
            if (enemies.isNotEmpty) {
              _applyDebuff(u, _choice(enemies), 'bao_to', 2);
            }
          }
          if (u.specials.contains('Vạn Tượng')) {
            final allies = alliesOf(u);
            if (allies.isNotEmpty) {
              final a = _choice(allies);
              a.vo *= 1.02;
              a.tri *= 1.02;
              a.thong *= 1.02;
              a.cd *= 1.02;
              a.vanTuongTurns = 2;
            }
          }
        }

        if (turn >= 4 && u.thaoLuoc.contains('Ngũ Cầm Hí')) {
          for (final a in alliesOf(u)) {
            if (rng.nextDouble() < 0.25) a.chongCu = math.min(2, a.chongCu + 1);
          }
        }
        if (turn == 4 && u.thaoLuoc.contains('Khuyến Học')) u.tri += 30;
        if (turn == 4 && u.specials.contains('Quỷ Thuật')) {
          final enemies = enemiesOf(u);
          if (enemies.isNotEmpty) {
            _applyDebuff(
              u,
              _choice(enemies),
              rng.nextBool() ? 'tuoc_vu_khi' : 'het_ke',
              1,
            );
          }
        }

        final allS = u.allSkills;
        if (allS.contains('Đúc Giáp Hạ Khiên') && turn <= 3) {
          for (final a in alliesOf(u)) {
            if (rng.nextDouble() < 0.65) a.chongCu = math.min(2, a.chongCu + 1);
          }
        }
        if (allS.contains('Bách Lý Nghi Thành') && turn == 4) {
          u.thong += 40;
          for (final e in enemiesOf(u)) {
            _applyDebuff(u, e, 'lu_lut', 2);
          }
        }
        if (allS.contains('Quốc Sắc')) {
          final enemies = enemiesOf(u);
          final hasTtvp = u.thaoLuoc.contains('Tương Tư Văn Phú');
          final targets =
              hasTtvp ? enemies : _sample(enemies, math.min(2, enemies.length));
          for (final e in targets) {
            e.extraDmgTaken = math.max(e.extraDmgTaken, 0.20);
            e.extraDmgTakenTurns = math.max(e.extraDmgTakenTurns, 1);
            if (u.tactics.contains('Bóc Lột Tàn Nhẫn')) {
              _heal(u, u, 0.40, statVal: (u.tri + u.thong) * 0.55);
              u.bocLotStacks = math.min(4, u.bocLotStacks + 1);
              u.bocLotTurns = 2;
            }
          }
          final allies = alliesOf(u);
          for (final a in _sample(allies, math.min(2, allies.length))) {
            _heal(u, a, hasTtvp ? 0.90 : 1.80);
          }
        }
        if (allS.contains('Dồn Sức Chờ')) {
          final allies = alliesOf(u);
          for (final a in _sample(allies, math.min(2, allies.length))) {
            a.dmgInc += 0.07;
          }
        }
        if (allS.contains('Chặn Đường Lương Địch')) {
          final enemies = enemiesOf(u);
          for (final e in _sample(enemies, math.min(2, enemies.length))) {
            _applyDebuff(u, e, 'can_luong', 2);
          }
        }
        if (allS.contains('Lấy Tĩnh Chế Động')) {
          final allies = alliesOf(u);
          u.layTinhTurns = math.max(u.layTinhTurns, 1);
          final others = allies.where((a) => !identical(a, u)).toList();
          if (others.isNotEmpty) {
            final a2 = _choice(others);
            a2.layTinhTurns = math.max(a2.layTinhTurns, 1);
          }
          final enemies = enemiesOf(u);
          if (enemies.isNotEmpty) {
            _applyDebuff(
                u, _choice(enemies), turn.isOdd ? 'tuoc_vu_khi' : 'het_ke', 1);
          }
        }
        if (allS.contains('Lệnh Đồn Điền')) {
          for (final a in alliesOf(u)) {
            a.healMult += 0.10;
            _heal(u, a, 1.00);
          }
        }
        if (allS.contains('Cuồng Phong Nổi Lên')) {
          if (turn == 2 || turn == 4) {
            for (final e in enemiesOf(u)) {
              _applyDebuff(u, e, 'bao_to', 2);
            }
          }
          if (rng.nextDouble() < 0.60) {
            final c = (turn % 2 == 1) ? 1.00 : 2.80;
            for (final e in enemiesOf(u)) {
              _dealDamage(u, e, c, 'magic');
            }
          }
        }
        if (allS.contains('Dùng Mưu Chiến Thắng')) {
          final t = _pickTarget(u);
          if (t != null) _dealDamage(u, t, 1.20 * (1.0 + 0.10 * turn), 'magic');
        }
        if (allS.contains('Bách Phát Bách Trúng') && rng.nextDouble() < 0.90) {
          u.tichLuc = math.min(10, u.tichLuc + 1);
        }
        if (allS.contains('Mộc Ngưu Lưu Mã')) {
          for (final a in alliesOf(u)) {
            _heal(u, a, 0.75);
            a.dmgInc += 0.03;
          }
        }
        if (allS.contains('Quần Hùng Hội Tụ')) {
          for (final e in enemiesOf(u)) {
            _dealDamage(u, e, 1.45, 'phys');
          }
          for (final a in alliesOf(u)) {
            if (!identical(a, u)) {
              a.comboRate = math.min(0.95, a.comboRate + 0.12);
            }
          }
        }
        if (u.thaoLuoc.contains('Khiêu Chiến') && turn >= 2) {
          final enemies = enemiesOf(u);
          if (enemies.isNotEmpty) {
            final duelT = enemies.reduce((a, b) => a.vo >= b.vo ? a : b);
            _performNormalAttack(u,
                target: duelT, allowCombo: false, ignoreDisarm: true);
          }
        }
      }
    }
  }

  void _triggerEnemyActiveReactions(_UnitState caster) {
    if (caster.thaoLuoc.contains('Vô Cụ') && rng.nextDouble() < 0.40) {
      final enemies = enemiesOf(caster);
      if (enemies.isNotEmpty) {
        _applyDebuff(caster, _choice(enemies), 'so_hai', 2);
      }
    }
  }

  void _castActiveSkill(_UnitState u, String skill) {
    u.activeProcs++;
    _triggerEnemyActiveReactions(u);
    final enemies = enemiesOf(u);
    final allies = alliesOf(u);
    if (!u.alive || enemies.isEmpty || allies.isEmpty) return;

    switch (skill) {
      case 'Xưng Bá Giang Đông':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 2.50, 'phys', isActive: true);
        }
        _heal(u, u, 0.65, statVal: u.vo);
        _heal(u, _choice(allies), 0.65, statVal: u.vo);
      case 'Vũ Liệt Phá Lỗ':
        final t = _pickTarget(u);
        if (t != null) {
          t.thong = math.max(40.0, t.thong - 40.0);
          _dealDamage(u, t, 2.50, 'phys', isActive: true);
          _applyDebuff(u, t, 'kinh_so', 1);
        }
      case 'Áo Trắng Qua Sông':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          final bonus = e.canLuong > 0 ? 0.80 : 0.0;
          _dealDamage(u, e, 1.80 + bonus, 'magic', isActive: true);
          _applyDebuff(u, e, 'can_luong', 2);
        }
      case 'Chia Tương Kinh':
        final pool = [...allies, ...enemies];
        for (final target in _sample(pool, math.min(4, pool.length))) {
          _applyDebuff(u, target, 'tuoc_vu_khi', 1);
          if (target.teamId != u.teamId) {
            target.extraDmgTaken = math.max(target.extraDmgTaken, 0.20);
            target.extraDmgTakenTurns = math.max(target.extraDmgTakenTurns, 1);
          }
        }
      case 'Thẳng Đường Tiến Đánh':
        final t = _pickTarget(u);
        if (t != null) {
          final low = enemies.reduce((a, b) => a.troops <= b.troops ? a : b);
          final mult = (t.hetKe > 0 || identical(t, low)) ? 1.30 : 1.0;
          _dealDamage(u, t, 3.50 * mult, 'phys', isActive: true);
          _applyDebuff(u, t, 'het_ke', 1);
        }
      case 'Thơ Bi Phẫn':
        final hm = u.thaoLuoc.contains('Hồ Già Thập Bát Phách') ? 0.80 : 1.0;
        for (final a in allies) {
          _heal(u, a, (a.pos == 'front' ? 1.70 : 1.20) * hm);
          a.chongCu = math.min(2, a.chongCu + 1);
        }
      case 'Dũng Mãnh Vô Địch':
        for (final e in List<_UnitState>.from(enemies)) {
          if (!u.alive) break;
          final extra = u.vo > e.vo ? 1.00 : 0.0;
          _performNormalAttack(
            u,
            target: e,
            allowCombo: false,
            ignoreDisarm: true,
            extraCoeff: extra,
          );
        }
      case 'Yêu Vũ':
        u.lifestealPhys = math.max(u.lifestealPhys, 0.25);
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 2.20, 'phys', isActive: true);
        }
      case 'Địch Lại Vạn Người':
        final hasTdh = u.thaoLuoc.contains('Tân Đình Hầu Đao Minh');
        for (final e in List<_UnitState>.from(enemies)) {
          final hadSoHai = e.soHai > 0;
          _dealDamage(u, e, hasTdh ? 1.25 : 1.40, 'phys', isActive: true);
          _applyDebuff(u, e, 'so_hai', 2);
          if (hadSoHai && rng.nextDouble() < (hasTdh ? 0.12 : 0.30)) {
            _applyDebuff(u, e, 'kinh_so', 1);
          }
        }
      case 'Chấn Uy':
        final soHaiCnt = enemies.where((e) => e.soHai > 0).length;
        u.activeProbBonus =
            math.min(0.30, u.activeProbBonus + 0.08 + 0.03 * soHaiCnt);
        final ngaoMult = u.thaoLuoc.contains('Ngạo Thượng') ? 1.30 : 1.0;
        for (final e in List<_UnitState>.from(enemies)) {
          final bonus = e.hasControl() ? 0.85 * ngaoMult : 0.0;
          _dealDamage(u, e, 1.80 + bonus, 'phys', isActive: true);
        }
      case 'Khiêm Nhường Học Hỏi':
        final t = _pickTarget(u);
        if (t != null) {
          _dealDamage(u, t, 2.20, 'magic', isActive: true);
          _dealDamage(u, t, 2.20, 'phys', isActive: true);
          _applyDebuff(u, t, t.vo > t.tri ? 'tuoc_vu_khi' : 'het_ke', 1);
        }
      case 'Rượu Độc Đoạt Mệnh':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 1.90, 'magic', isActive: true);
          _applyDebuff(u, e, 'suy_yeu', 2);
        }
      case 'Nước Dìm Bảy Quân':
        for (final e in List<_UnitState>.from(enemies)) {
          _dealDamage(u, e, 2.60, 'phys', isActive: true);
          _applyDebuff(u, e, 'lu_lut', 2);
          if (rng.nextDouble() < 0.65) _applyDebuff(u, e, 'het_ke', 1);
          if (rng.nextDouble() < 0.65) _applyDebuff(u, e, 'tuoc_vu_khi', 1);
        }
      case 'Trảm Tướng Đoạt Cờ':
        final t = _pickTarget(u, lowestThong: true);
        if (t != null) {
          final bonus = t.canLuong > 0 ? 0.80 : 0.0;
          _dealDamage(u, t, 2.20 + bonus, 'phys', isActive: true);
          _applyDebuff(u, t, 'can_luong', 2);
        }
      case 'Chí Lớn Vượt Khó':
        for (final a in _sample(allies, math.min(2, allies.length))) {
          a.comboRate = math.min(0.95, a.comboRate + 0.30);
          a.lifestealPhys = math.max(a.lifestealPhys, 0.20);
        }
      case 'Uy Danh Hiển Hách':
        u.lifestealPhys = math.max(u.lifestealPhys, 0.30);
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 2.20, 'phys', isActive: true);
        }
      case 'Phá Quân Đánh Địch':
        for (final e in List<_UnitState>.from(enemies)) {
          _dealDamage(u, e, 3.00, 'phys', isActive: true);
        }
      case 'Thanh Nang Cấp Cứu':
        final low = allies.reduce((a, b) => a.troops <= b.troops ? a : b);
        low.cleanse(3);
        _heal(u, low, 2.60);
      case 'Dùng Mưu Ly Gián':
        final t = _pickTarget(u);
        if (t != null) {
          final hadHl = t.honLoan > 0;
          _applyDebuff(u, t, 'hon_loan', 1);
          _dealDamage(u, t, hadHl ? 4.50 : 3.00, 'magic', isActive: true);
        }
      case 'Phá Trận Giải Vây':
        final t = _pickTarget(u);
        if (t != null) {
          t.extraDmgTaken = math.max(t.extraDmgTaken, 0.30);
          t.extraDmgTakenTurns = math.max(t.extraDmgTakenTurns, 2);
          _dealDamage(u, t, 4.40, 'phys', isActive: true);
        }
      case 'Mượn Gió Bẻ Măng':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 2.20, 'magic', isActive: true);
          _dealDamage(u, e, 2.20, 'phys', isActive: true);
          if (e.hoaCong > 0) _applyDebuff(u, e, 'hon_loan', 2);
        }
      case 'Phá Đê Diệt Địch':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          final bonus = e.luLut > 0 ? 0.60 : 0.0;
          _dealDamage(u, e, 1.00 + bonus, 'magic', isActive: true);
          _applyDebuff(u, e, 'lu_lut', 2);
        }
      case 'Vườn Không Nhà Trống':
        u.thong += 18;
        for (final e in List<_UnitState>.from(enemies)) {
          e.khieuKhichBy = u;
          e.khieuKhichTurns = 2;
        }
      case 'Uống Rượu Ca Hát':
        for (final a in _sample(allies, math.min(2, allies.length))) {
          _heal(u, a, 1.30);
        }
      case 'Tập Kích Thần Tốc':
        for (var i = 0; i < 2; i++) {
          final t = _pickTarget(u);
          if (t != null) {
            _dealDamage(u, t, 1.50, 'phys', isActive: true);
            _applyDebuff(u, t, 'so_hai', 2);
          }
        }
      case 'Cuồng Phong Diệt Địch':
        final t = _pickTarget(u, preferBack: 0.75);
        if (t != null) {
          _dealDamage(u, t, 2.40, 'phys', isActive: true);
          _applyDebuff(u, t, 'bao_to', 2);
        }
      case 'Hỏa Vũ':
        for (final e in List<_UnitState>.from(enemies)) {
          _dealDamage(u, e, 1.50, 'phys', isActive: true);
          _applyDebuff(u, e, 'hoa_cong', 2);
        }
      case 'Nghênh Địch':
        final t = _pickTarget(u);
        if (t != null) _dealDamage(u, t, 4.40, 'phys', isActive: true);
      case 'Dựng Cờ Khởi Nghĩa':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 1.50, 'phys', isActive: true);
          _applyDebuff(u, e, 'can_luong', 1);
        }
      case 'Bày Mưu Tính Kế':
        u.tri += 10;
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 1.60, 'magic', isActive: true);
        }
      case 'Khuất Phục Quân Thù':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _applyDebuff(u, e, 'tuoc_vu_khi', 1);
        }
      case 'Bó Tay Bất Lực':
        final t = _pickTarget(u);
        if (t != null) {
          _dealDamage(u, t, 2.00, 'magic', isActive: true);
          _applyDebuff(u, t, 'het_ke', 1);
        }
      case 'Đánh Bất Ngờ':
        final t = _pickTarget(u);
        if (t != null) {
          final coeff = t.hasDebuff() ? 3.50 * 1.25 : 3.50;
          _dealDamage(u, t, coeff, 'magic', isActive: true);
        }
      case 'Sét Đánh Trên Đầu':
        for (var i = 0; i < 5; i++) {
          final curEnemies = enemiesOf(u);
          if (curEnemies.isEmpty) break;
          final e = _choice(curEnemies);
          final coeff = e.luLut > 0 ? 1.60 * 1.40 : 1.60;
          _dealDamage(u, e, coeff, 'magic', isActive: true);
          _applyDebuff(u, e, 'hoa_cong', 2);
        }
      case 'Quan Sát Tinh Tường':
        final low = allies.reduce((a, b) => a.troops <= b.troops ? a : b);
        low.cleanse(2);
        _heal(u, low, 1.90);
      case 'Gió Lành Trừ Bệnh':
        for (final a in _sample(allies, math.min(2, allies.length))) {
          a.cleanse(1);
          _heal(u, a, 1.80);
        }
      case 'Thế Chẻ Tre':
        u.critRate = math.min(0.95, u.critRate + 0.20);
        for (final e in List<_UnitState>.from(enemies)) {
          _dealDamage(u, e, 1.40, 'phys', isActive: true);
        }
      case 'Khổ Nhục Kế':
        u.khoNhucRedTurns = 2;
        final topTri = allies.reduce((a, b) => a.tri >= b.tri ? a : b);
        _dealDamage(topTri, u, 0.60, 'phys');
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(
            topTri,
            e,
            2.20 * (1.0 + u.activeDmgBonus),
            'magic',
            isActive: true,
          );
          _applyDebuff(topTri, e, 'hoa_cong', 2);
        }
      case 'Vững Như Bàn Thạch':
        u.vungNhuRedTurns = 2;
        for (final e in List<_UnitState>.from(enemies)) {
          e.khieuKhichBy = u;
          e.khieuKhichTurns = 2;
        }
      case 'Vạch Đường Chỉ Lối':
        final topVo = allies.reduce((a, b) => a.vo >= b.vo ? a : b);
        final topTri = allies.reduce((a, b) => a.tri >= b.tri ? a : b);
        for (final e in List<_UnitState>.from(enemies)) {
          _dealDamage(topVo, e, 0.80, 'phys', isActive: true);
          _dealDamage(topTri, e, 0.80, 'magic', isActive: true);
        }
      case 'Lửa Rực Đốt Doanh':
        for (final e in List<_UnitState>.from(enemies)) {
          _dealDamage(u, e, 0.80, 'magic', isActive: true);
          _applyDebuff(u, e, 'hoa_cong', 2);
        }
        for (var i = 0; i < 3; i++) {
          final curEnemies = enemiesOf(u);
          if (curEnemies.isEmpty) break;
          final e = _choice(curEnemies);
          final coeff = e.baoTo > 0 ? 0.80 * 1.30 : 0.80;
          _dealDamage(u, e, coeff, 'magic', isActive: true);
        }
      case 'Liệu Sự Như Thần':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 1.80, 'magic', isActive: true);
          if (rng.nextDouble() < 0.50) _applyDebuff(u, e, 'het_ke', 1);
        }
      case 'Kỳ Môn Độn Giáp':
        for (final e in List<_UnitState>.from(enemies)) {
          final debCnt = [
            e.kinhSo,
            e.tuocVuKhi,
            e.hetKe,
            e.honLoan,
            e.canLuong,
            e.soHai,
            e.luLut,
            e.baoTo,
            e.hoaCong,
            e.suyYeu,
          ].where((x) => x > 0).length;
          _dealDamage(
            u,
            e,
            2.50 + 0.25 * math.min(5, debCnt),
            'magic',
            isActive: true,
          );
          if (rng.nextDouble() < math.min(0.95, 0.25 + 0.08 * debCnt)) {
            _applyDebuff(u, e, 'kinh_so', 1);
          }
        }
      case 'Một Kế Quyết Thắng':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          final coeff = e.suyYeu > 0 ? 2.70 : 2.20;
          _dealDamage(u, e, coeff, 'magic', isActive: true);
          _applyDebuff(u, e, 'suy_yeu', 2);
        }
      case 'Bát Chiến':
        for (final e in List<_UnitState>.from(enemies)) {
          _dealDamage(u, e, 1.30, 'phys', isActive: true);
          _applyDebuff(u, e, 'so_hai', 2);
        }
      case 'Phục Binh Tứ Bề':
        final prevCrit = u.critRate;
        u.critRate = math.min(0.95, u.critRate + 0.25);
        for (var i = 0; i < 4; i++) {
          final t = _pickTarget(u);
          if (t != null) _dealDamage(u, t, 1.10, 'phys', isActive: true);
        }
        u.critRate = prevCrit;
      case 'Hương Trời':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _applyDebuff(u, e, 'suy_yeu', 1);
        }
        for (final a in _sample(allies, math.min(2, allies.length))) {
          _heal(u, a, 2.50);
        }
      case 'Trời Vàng Hiển Thánh':
        u.troiVangTurns = 4;
        for (final e in List<_UnitState>.from(enemies)) {
          final debCnt = [
            e.kinhSo,
            e.tuocVuKhi,
            e.hetKe,
            e.honLoan,
            e.canLuong,
            e.soHai,
            e.luLut,
            e.baoTo,
            e.hoaCong,
            e.suyYeu,
          ].where((x) => x > 0).length;
          _dealDamage(
            u,
            e,
            3.00 + 0.30 * math.min(3, debCnt),
            'magic',
            isActive: true,
          );
        }
      case 'Yêu Phong Nổi Lên':
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          _dealDamage(u, e, 2.80, 'magic', isActive: true);
          _applyDebuff(u, e, 'bao_to', 2);
        }
      case 'Đại Phá Nhai Đình':
        u.penetration = math.min(0.60, u.penetration + 0.05);
        for (final e in _sample(enemies, math.min(2, enemies.length))) {
          final bonus = e.tuocVuKhi > 0 ? 1.30 : 1.0;
          _dealDamage(u, e, 2.20 * bonus, 'phys', isActive: true);
          if (rng.nextDouble() < 0.65) _applyDebuff(u, e, 'tuoc_vu_khi', 1);
        }
      case 'Anh Dũng Xuất Chúng':
        final t = _pickTarget(u);
        if (t != null) {
          final coeff = t.pos == 'front' ? 4.40 : 3.60;
          _dealDamage(u, t, coeff, 'magic', isActive: true);
        }
      case 'Diễu Võ Dương Oai':
        final t = _pickTarget(u);
        if (t != null) {
          _dealDamage(u, t, 2.50, 'phys', isActive: true);
          _dealDamage(u, t, 1.00, 'phys', isNormal: true);
        }
      default:
        final dyn = _customSpec(skill);
        if (dyn != null) {
          _executeDynamicEffect(u, dyn, isActive: true, isPursuit: false);
        }
    }
  }

  void _performPursuits(_UnitState u, _UnitState target) {
    final allS = u.allSkills;
    final enemies = enemiesOf(u);
    if (enemies.isEmpty) return;

    if (u.thaoLuoc.contains('Tập Khí') && u.tapKhiStacks < 5) {
      u.tapKhiStacks++;
      u.normalDmgBonus += 0.045;
    }
    if (allS.contains('Khinh Trang Chi Viện') && rng.nextDouble() < 0.50) {
      final allies = alliesOf(u);
      for (final a in _sample(allies, math.min(2, allies.length))) {
        a.chongCu = math.min(2, a.chongCu + 1);
        a.khinhTrangTurns = math.max(a.khinhTrangTurns, 2);
      }
    }
    if (u.chapDue && rng.nextDouble() < 0.50) {
      final t = _pickTarget(u);
      if (t != null) _dealDamage(u, t, 1.00, 'phys', isPursuit: true);
    }
    if (allS.contains('Cung Yêu Cơ') && rng.nextDouble() < 0.65) {
      final t = _pickTarget(u, preferBack: 0.75);
      if (t != null) {
        final diffGender = enemies.where((e) => e.gender != u.gender).length;
        _dealDamage(u, t, 3.20 + 0.50 * diffGender, 'phys', isPursuit: true);
      }
    }
    // Thực thi chiến pháp Truy Kích động đã lưu trong DB người dùng
    for (final sk in allS) {
      final dyn = _customSpec(sk);
      if (dyn != null && dyn.isPursuit && rng.nextDouble() < dyn.rate) {
        _executeDynamicEffect(u, dyn, isActive: false, isPursuit: true);
      }
    }
    if (allS.contains('Định Quân Dương Uy') && rng.nextDouble() < 0.55) {
      final debuffed = enemies.where((e) => e.hasDebuff()).toList();
      final t = debuffed.isNotEmpty ? _choice(debuffed) : target;
      _dealDamage(u, t, 1.80, 'phys', isPursuit: true);
    }
    if (allS.contains('Sức Mạnh Phi Thường')) {
      final bonus = u.vo > target.vo ? 0.70 : 0.0;
      _dealDamage(u, target, 1.50 + bonus, 'phys', isPursuit: true);
    }
    if (allS.contains('Giao Chiến Hiển Uy') && rng.nextDouble() < 0.55) {
      final t = _pickTarget(u, lowestHp: true);
      if (t != null) _dealDamage(u, t, 2.80, 'phys', isPursuit: true);
    }
    if (allS.contains('Binh Quý Thần Tốc') && rng.nextDouble() < 0.40) {
      u.cd += 15;
      for (final e in _sample(enemies, math.min(2, enemies.length))) {
        _dealDamage(u, e, 1.80, 'phys', isPursuit: true);
      }
    }
    if (allS.contains('Bắn Kích Viên Môn') && rng.nextDouble() < 0.70) {
      _dealDamage(u, target, 2.20, 'phys', isPursuit: true);
      if (u.pos == 'back' && rng.nextDouble() < 0.75) {
        u.activeProbBonus = math.min(0.30, u.activeProbBonus + 0.10);
      }
    }
    if (allS.contains('Quét Sạch Quân Thù') && rng.nextDouble() < 0.45) {
      for (final e in List<_UnitState>.from(enemies)) {
        _dealDamage(u, e, 1.20, 'phys', isPursuit: true);
      }
      if (u.qsStacks < 5) {
        u.qsStacks++;
        u.pursuitDmgBonus += 0.08;
      }
    }
    if (allS.contains('Tập Kích Đêm') && rng.nextDouble() < 0.45) {
      for (final e in _sample(enemies, math.min(2, enemies.length))) {
        final bonus = u.cd > e.cd ? 0.50 : 0.0;
        _dealDamage(u, e, 1.20 + bonus, 'phys', isPursuit: true);
      }
    }
    if (allS.contains('Lâm Trận Đột Kích') && rng.nextDouble() < 0.40) {
      target.thong = math.max(40.0, target.thong - 30.0);
      _dealDamage(u, target, 2.50, 'phys', isPursuit: true);
    }
    if (allS.contains('Kế Hay Liên Tiếp') && rng.nextDouble() < 0.40) {
      final t = _pickTarget(u, preferBack: 0.75);
      if (t != null) _dealDamage(u, t, 2.50, 'magic', isPursuit: true);
    }
    if (allS.contains('Phi Ngựa Múa Thương')) {
      u.critRate = math.max(u.critRate, 0.45);
      for (var i = 0; i < 3; i++) {
        if (rng.nextDouble() < 0.72) {
          machaoProcs[u.teamId]++;
          final t = _pickTarget(u);
          if (t != null) _dealDamage(u, t, 1.85, 'phys', isPursuit: true);
        }
      }
    }
    if (allS.contains('Tập Kích Bất Ngờ') && rng.nextDouble() < 0.40) {
      final hadHetKe = target.hetKe > 0;
      _dealDamage(u, target, 2.80, 'phys', isPursuit: true);
      _applyDebuff(u, target, 'het_ke', 1);
      if (hadHetKe && rng.nextDouble() < 0.50) {
        _applyDebuff(u, target, 'kinh_so', 1);
      }
    }
    if (allS.contains('Đột Kích Ngàn Dặm') && rng.nextDouble() < 0.40) {
      final slowT = enemies.reduce((a, b) => a.cd <= b.cd ? a : b);
      final cdBonus = ((u.cd - slowT.cd) * 0.005).clamp(0.0, 0.60);
      final backBonus = slowT.pos == 'back' ? 1.00 : 0.0;
      _dealDamage(u, slowT, 2.80 + cdBonus + backBonus, 'phys',
          isPursuit: true);
    }
    if (allS.contains('Thiết Kỵ Càn Quét') && rng.nextDouble() < 0.50) {
      for (final e in _sample(enemies, math.min(2, enemies.length))) {
        _dealDamage(u, e, 1.45, 'phys', isPursuit: true);
      }
    }
    if (allS.contains('Chiến Dưỡng Chiến')) {
      _heal(u, u, 1.10, statVal: (u.vo + u.tri) * 0.55);
    }
    if (allS.contains('Cường Tập')) {
      final t = _pickTarget(u);
      if (t != null) _dealDamage(u, t, 0.80, 'phys');
    }
    if (allS.contains('Dũng Quán Tam Quân')) {
      if (u.dqStacks < 6) {
        u.dqStacks++;
        u.dmgInc += 0.06;
      }
      u.dqAttacks++;
      if (u.dqAttacks % 3 == 0) {
        final t = _pickTarget(u);
        if (t != null) _dealDamage(u, t, 2.00, 'phys');
      }
    }
  }

  void _performNormalAttack(
    _UnitState u, {
    _UnitState? target,
    bool allowCombo = true,
    bool ignoreDisarm = false,
    double extraCoeff = 0.0,
  }) {
    if (!u.alive) return;
    if (!ignoreDisarm &&
        (u.isControlled('kinh_so') || u.isControlled('tuoc_vu_khi'))) {
      if (u.sig == 'Bách Phát Bách Trúng' && rng.nextDouble() < 0.90) {
        u.tichLuc = math.min(10, u.tichLuc + 1);
      }
      return;
    }
    var t = target;
    if (t == null) {
      if (u.khieuKhichTurns > 0 &&
          u.khieuKhichBy != null &&
          u.khieuKhichBy!.alive &&
          u.tinhTao == 0) {
        t = u.khieuKhichBy;
      } else {
        t = _pickTarget(u);
      }
    }
    if (t == null || !t.alive) return;

    _dealDamage(u, t, 1.0 + extraCoeff, 'phys', isNormal: true);
    if (u.alive && t.alive) _performPursuits(u, t);

    if (u.sig == 'Bách Phát Bách Trúng' && u.tichLuc > 0 && allowCombo) {
      final stacks = u.tichLuc;
      u.tichLuc = 0;
      for (var i = 0; i < stacks; i++) {
        if (!u.alive) break;
        final t2 = _pickTarget(u);
        if (t2 != null) {
          _dealDamage(u, t2, 1.0, 'phys', isNormal: true);
          _performPursuits(u, t2);
        }
      }
    }

    if (allowCombo &&
        u.alive &&
        u.comboRate > 0 &&
        rng.nextDouble() < math.min(0.95, u.comboRate)) {
      _performNormalAttack(u, allowCombo: false, ignoreDisarm: ignoreDisarm);
    }
  }

  void _actUnit(_UnitState u) {
    if (!u.alive) return;
    if (u.hoaCong > 0 && u.hoaCongSrc != null) {
      _dealDamage(u.hoaCongSrc!, u, 0.75, 'magic');
    }
    if (u.alive && u.baoTo > 0 && u.baoToSrc != null) {
      _dealDamage(u.baoToSrc!, u, 0.75, 'magic');
    }
    if (u.alive && u.luLut > 0 && u.luLutSrc != null) {
      _dealDamage(u.luLutSrc!, u, 0.75, 'magic');
    }
    if (!u.alive) return;
    final allS = u.allSkills;
    if (u.khoacGiap) {
      _heal(u, u, 0.80, statVal: (u.tri + u.thong) * 0.55);
    }
    if (allS.contains('Như Tắm Gió Xuân')) {
      _heal(u, u, 1.40, statVal: (u.tri + u.thong) * 0.55);
    }
    if (allS.contains('Dáng Vẻ Kiều Diễm') && turn >= 4) {
      final allies = alliesOf(u);
      for (final a in _sample(allies, math.min(2, allies.length))) {
        _heal(u, a, 1.40);
      }
    }
    if (allS.contains('Tập Kích Thần Tốc (Gốc)')) {
      final enemies = enemiesOf(u);
      final faster = enemies.where((e) => u.cd > e.cd).length;
      if (faster > 0) {
        u.dmgInc += 0.02 * faster;
        for (final e in enemies) {
          if (u.cd > e.cd) _dealDamage(u, e, 0.30, 'phys');
        }
      }
    }
    if (allS.contains('Văn Trị Võ Công') && rng.nextDouble() < 0.60) {
      final enemies = enemiesOf(u);
      for (final e in _sample(enemies, math.min(2, enemies.length))) {
        _dealDamage(u, e, 1.00, 'phys');
        _dealDamage(u, e, 1.00, 'magic');
      }
    }
    if (allS.contains('Quyền Lực Tột Đỉnh')) {
      for (final e in List<_UnitState>.from(enemiesOf(u))) {
        _dealDamage(u, e, 0.60, 'phys');
        _dealDamage(u, e, 0.60, 'magic');
      }
    }
    if (allS.contains('Vượt Khó Xông Pha') && (turn == 3 || turn == 5)) {
      for (final e in List<_UnitState>.from(enemiesOf(u))) {
        e.thong = math.max(20, e.thong - 30);
        _dealDamage(u, e, 3.40, 'phys');
      }
    }
    if (allS.contains('Gió Thổi Tuyết Bay')) {
      _heal(u, u, 1.40);
      final allies = alliesOf(u);
      if (allies.isNotEmpty) {
        final backs = allies.where((a) => a.pos == 'back').toList();
        final tgt = backs.isNotEmpty ? _choice(backs) : _choice(allies);
        _heal(u, tgt, 1.40);
        tgt.dmgInc = math.max(tgt.dmgInc, 0.25);
        tgt.critRate = math.max(tgt.critRate, 0.70);
      }
    }
    if (allS.contains('Trung Liệt Dũng Cảm')) {
      _heal(u, u, 2.00, statVal: (u.tri + u.thong) * 0.55);
      if (rng.nextDouble() < 0.45) {
        for (final e
            in _sample(enemiesOf(u), math.min(2, enemiesOf(u).length))) {
          _applyDebuff(u, e, 'so_hai', 2);
        }
      }
    }
    if (allS.contains('Cố Thủ Tương Phàn') && turn.isEven) {
      for (final e in _sample(enemiesOf(u), math.min(2, enemiesOf(u).length))) {
        if (rng.nextDouble() < 0.75) _applyDebuff(u, e, 'het_ke', 1);
      }
    }
    if (allS.contains('Long Ngâm Tứ Hải')) {
      final t = _pickTarget(u);
      if (t != null && rng.nextDouble() < 0.75) {
        if (t.soHai > 0) {
          _dealDamage(u, t, 1.00, 'phys');
        } else {
          _applyDebuff(u, t, 'so_hai', 2);
        }
      }
    }
    // Thực thi hiệu ứng mỗi hiệp của chiến pháp Chỉ Huy / Bị Động đã lưu trong DB
    for (final sk in allS) {
      final dyn = _customSpec(sk);
      if (dyn != null &&
          dyn.isPassiveOrCommand &&
          (dyn.dmgCoeff > 0 || dyn.healCoeff > 0) &&
          rng.nextDouble() < dyn.rate) {
        _executeDynamicEffect(u, dyn, isActive: false, isPursuit: false);
      }
    }

    final activeProbs = <String, (double, bool)>{
      'Xưng Bá Giang Đông': (0.65, false),
      'Vũ Liệt Phá Lỗ': (0.55, false),
      'Áo Trắng Qua Sông': (0.70, false),
      'Chia Tương Kinh': (0.45, false),
      'Thẳng Đường Tiến Đánh': (0.60, false),
      'Thơ Bi Phẫn': (
        u.thaoLuoc.contains('Hồ Già Thập Bát Phách') ? 0.75 : 0.65,
        false
      ),
      'Dũng Mãnh Vô Địch': (0.40, false),
      'Yêu Vũ': (0.65, false),
      'Địch Lại Vạn Người': (0.55, false),
      'Chấn Uy': (0.50, false),
      'Khiêm Nhường Học Hỏi': (0.65, false),
      'Rượu Độc Đoạt Mệnh': (0.55, false),
      'Nước Dìm Bảy Quân': (0.40, true),
      'Trảm Tướng Đoạt Cờ': (0.55, false),
      'Chí Lớn Vượt Khó': (0.70, false),
      'Uy Danh Hiển Hách': (0.50, false),
      'Phá Quân Đánh Địch': (0.50, true),
      'Thanh Nang Cấp Cứu': (0.55, false),
      'Dùng Mưu Ly Gián': (0.45, false),
      'Phá Trận Giải Vây': (0.55, true),
      'Mượn Gió Bẻ Măng': (0.50, true),
      'Phá Đê Diệt Địch': (0.60, false),
      'Vườn Không Nhà Trống': (0.50, false),
      'Uống Rượu Ca Hát': (0.65, false),
      'Tập Kích Thần Tốc': (0.60, false),
      'Cuồng Phong Diệt Địch': (0.50, false),
      'Hỏa Vũ': (0.40, false),
      'Nghênh Địch': (0.50, true),
      'Dựng Cờ Khởi Nghĩa': (0.45, false),
      'Bày Mưu Tính Kế': (0.50, false),
      'Khuất Phục Quân Thù': (0.40, false),
      'Bó Tay Bất Lực': (0.45, false),
      'Đánh Bất Ngờ': (0.55, false),
      'Sét Đánh Trên Đầu': (0.50, true),
      'Quan Sát Tinh Tường': (0.55, false),
      'Gió Lành Trừ Bệnh': (0.60, false),
      'Thế Chẻ Tre': (0.50, false),
      'Khổ Nhục Kế': (0.50, false),
      'Vững Như Bàn Thạch': (0.55, false),
      'Vạch Đường Chỉ Lối': (0.50, false),
      'Lửa Rực Đốt Doanh': (0.45, false),
      'Liệu Sự Như Thần': (0.45, false),
      'Kỳ Môn Độn Giáp': (0.40, true),
      'Một Kế Quyết Thắng': (0.35, true),
      'Bát Chiến': (0.55, false),
      'Phục Binh Tứ Bề': (0.50, false),
      'Hương Trời': (0.40, false),
      'Trời Vàng Hiển Thánh': (0.60, true),
      'Yêu Phong Nổi Lên': (0.60, false),
      'Đại Phá Nhai Đình': (0.60, false),
      'Anh Dũng Xuất Chúng': (0.60, false),
      'Diễu Võ Dương Oai': (1.00, false),
    };

    if (!u.isControlled('kinh_so') && !u.isControlled('het_ke')) {
      if (u.prepSkills.isNotEmpty) {
        final ready = List<String>.from(u.prepSkills);
        u.prepSkills.clear();
        for (final sk in ready) {
          if (!u.alive) break;
          _castActiveSkill(u, sk);
          if (u.alive &&
              u.sig == 'Tính Toán Hoàn Hảo' &&
              rng.nextDouble() < 0.70) {
            _castActiveSkill(u, sk);
          }
        }
      }
      for (final sk in allS) {
        if (!u.alive) break;
        final spec = activeProbs[sk];
        if (spec != null) {
          final p = math.min(1.0, spec.$1 + u.activeProbBonus);
          if (rng.nextDouble() < p) {
            final skipPrep =
                u.troiVangTurns > 0 && rng.nextDouble() < 0.50;
            if (spec.$2 &&
                !skipPrep &&
                !(sk == 'Phá Trận Giải Vây' && turn == 1)) {
              if (!u.prepSkills.contains(sk)) u.prepSkills.add(sk);
            } else {
              _castActiveSkill(u, sk);
              if (u.alive &&
                  u.sig == 'Tính Toán Hoàn Hảo' &&
                  rng.nextDouble() < 0.70) {
                _castActiveSkill(u, sk);
              }
            }
          }
        } else {
          final dyn = _customSpec(sk);
          if (dyn != null && dyn.isActive) {
            final p = math.min(1.0, dyn.rate + u.activeProbBonus);
            if (rng.nextDouble() < p) {
              final skipPrep =
                  u.troiVangTurns > 0 && rng.nextDouble() < 0.50;
              if (dyn.hasPrep && !skipPrep) {
                if (!u.prepSkills.contains(sk)) u.prepSkills.add(sk);
              } else {
                _castActiveSkill(u, sk);
              }
            }
          }
        }
      }
    }

    if (u.alive) _performNormalAttack(u);
  }

  void _endTurn() {
    for (final team in teams) {
      for (final u in team) {
        if (!u.alive) continue;
        final allS = u.allSkills;
        if (allS.contains('Đưa Dân Vượt Sông')) {
          final allies = alliesOf(u);
          for (final a in allies) {
            _heal(u, a, 1.00);
          }
          if (allies.isNotEmpty) {
            final low = allies.reduce((a, b) => a.troops <= b.troops ? a : b);
            low.cleanse(1);
            _heal(u, low, 0.90);
          }
        }
        if (allS.contains('Ma Phí Tán')) {
          final allies = alliesOf(u);
          if (allies.isNotEmpty) {
            final low = allies.reduce((a, b) => a.troops <= b.troops ? a : b);
            low.tinhTao = math.max(low.tinhTao, 1);
            _heal(u, low, 2.40);
          }
        }
        if (allS.contains('Thu Quân Nghỉ Ngơi')) {
          for (final a in alliesOf(u)) {
            if (a.pos == 'front') _heal(u, a, 0.90);
          }
        }
        if (allS.contains('Chặn Đường Lương Địch')) {
          for (final e in List<_UnitState>.from(enemiesOf(u))) {
            if (e.canLuong > 0) _dealDamage(u, e, 1.10, 'magic');
          }
        }

        if (u.tinhTao > 0) u.tinhTao--;
        if (u.kinhSo > 0) u.kinhSo--;
        if (u.tuocVuKhi > 0) u.tuocVuKhi--;
        if (u.hetKe > 0) u.hetKe--;
        if (u.honLoan > 0) u.honLoan--;
        if (u.canLuong > 0) u.canLuong--;
        if (u.soHai > 0) u.soHai--;
        if (u.luLut > 0) u.luLut--;
        if (u.baoTo > 0) u.baoTo--;
        if (u.hoaCong > 0) u.hoaCong--;
        if (u.suyYeu > 0) u.suyYeu--;
        if (u.khieuKhichTurns > 0) u.khieuKhichTurns--;
        if (u.extraDmgTakenTurns > 0) {
          u.extraDmgTakenTurns--;
          if (u.extraDmgTakenTurns == 0) u.extraDmgTaken = 0;
        }
        if (u.neTranhTurns > 0) u.neTranhTurns--;
        if (u.khinhTrangTurns > 0) u.khinhTrangTurns--;
        if (u.vienDaoTurns > 0) u.vienDaoTurns--;
        if (u.xuyenMayTurns > 0) u.xuyenMayTurns--;
        if (u.khoNhucRedTurns > 0) u.khoNhucRedTurns--;
        if (u.vungNhuRedTurns > 0) u.vungNhuRedTurns--;
        if (u.bocLotTurns > 0) {
          u.bocLotTurns--;
          if (u.bocLotTurns == 0) u.bocLotStacks = 0;
        }
        if (u.cuongLietDebuffTurns > 0) u.cuongLietDebuffTurns--;
        if (u.troiVangTurns > 0) u.troiVangTurns--;
        if (u.layTinhTurns > 0) u.layTinhTurns--;

        if (u.cuuChuTurns > 0) {
          u.cuuChuTurns--;
          if (u.cuuChuTurns == 0) u.thong = math.max(40.0, u.thong - 20);
        }
        if (u.bayNhanhTurns > 0) {
          u.bayNhanhTurns--;
          if (u.bayNhanhTurns == 0) u.cd = math.max(40.0, u.cd - 10);
        }
        if (u.vanTuongTurns > 0) {
          u.vanTuongTurns--;
          if (u.vanTuongTurns == 0) {
            u.vo /= 1.02;
            u.tri /= 1.02;
            u.thong /= 1.02;
            u.cd /= 1.02;
          }
        }
      }
    }
  }

  _BattleOutcome run() {
    _startBattle();
    for (var t = 1; t <= 8; t++) {
      turn = t;
      _startTurn();
      final active = [...teamA, ...teamB].where((u) => u.alive).toList();
      final scores = <int, double>{
        for (var i = 0; i < active.length; i++)
          i: active[i].cd + (rng.nextDouble() * 2 - 1),
      };
      final indices = List<int>.generate(active.length, (i) => i)
        ..sort((a, b) => scores[b]!.compareTo(scores[a]!));
      for (final idx in indices) {
        final u = active[idx];
        if (u.alive) _actUnit(u);
        if (!teamA.any((x) => x.alive) || !teamB.any((x) => x.alive)) break;
      }
      _endTurn();
      if (!teamA.any((x) => x.alive) || !teamB.any((x) => x.alive)) break;
    }

    final remA = teamA.fold<double>(0, (s, u) => s + u.troops);
    final remB = teamB.fold<double>(0, (s, u) => s + u.troops);
    final maxB = teamB.fold<double>(0, (s, u) => s + u.maxTroops);
    final String result;
    if (remB <= 0.5 && remA > 0.5) {
      result = 'win';
    } else if (remA <= 0.5 && remB > 0.5) {
      result = 'loss';
    } else {
      result = 'draw';
    }
    final frontEarlyDeath = teamA
        .any((u) => u.pos == 'front' && u.deathTurn > 0 && u.deathTurn <= 3);
    return _BattleOutcome(
      result: result,
      remA: remA,
      remB: remB,
      troopsAList: teamA.map((u) => u.troops).toList(),
      killedB: maxB - remB,
      frontEarlyDeath: frontEarlyDeath,
      fedJiacat: jiacatProcs[1],
      fedZhouyu: zhouyuProcs[1],
    );
  }
}

double _round1(double v) => (v * 10).round() / 10.0;
double _round2(double v) => (v * 100).round() / 100.0;

/// Mô phỏng 1v1 Monte Carlo giữa [teamA] và [teamB].
SimMatchupResult simulateMatchup(
  SimTeamSpec teamA,
  SimTeamSpec teamB, {
  int runs = 300,
  int seed = 42,
  String mode = 'PVP',
  Map<String, DynamicTacticSpec> customTactics = const {},
}) {
  final safeRuns = math.max(1, runs);
  final rng = math.Random(seed);
  var wins = 0;
  var draws = 0;
  var losses = 0;
  var sumRemA = 0.0;
  var sumRemB = 0.0;
  var earlyDeaths = 0;
  var sumJiacat = 0;
  var sumZhouyu = 0;

  for (var i = 0; i < safeRuns; i++) {
    final res = _BattleRunner(
      teamA,
      teamB,
      rng,
      mode: mode,
      customTactics: customTactics,
    ).run();
    if (res.result == 'win') {
      wins++;
    } else if (res.result == 'loss') {
      losses++;
    } else {
      draws++;
    }
    sumRemA += res.remA;
    sumRemB += res.remB;
    if (res.frontEarlyDeath) earlyDeaths++;
    sumJiacat += res.fedJiacat;
    sumZhouyu += res.fedZhouyu;
  }

  return SimMatchupResult(
    opponent: teamB.name,
    winRate: _round1(100.0 * wins / safeRuns),
    drawRate: _round1(100.0 * draws / safeRuns),
    lossRate: _round1(100.0 * losses / safeRuns),
    avgRemA: (sumRemA / safeRuns).round(),
    avgRemB: (sumRemB / safeRuns).round(),
    frontEarlyDeathPct: _round1(100.0 * earlyDeaths / safeRuns),
    avgJiacatProcs: _round1(sumJiacat / safeRuns),
    avgZhouyuProcs: _round1(sumZhouyu / safeRuns),
  );
}

/// Mô phỏng Liên chiến Gauntlet (giữ quân còn lại qua N trận liên tiếp, hồi nhẹ 15% thương binh).
GauntletResult simulateGauntlet(
  SimTeamSpec teamA,
  List<SimTeamSpec> opponents, {
  int streakLen = 3,
  int runs = 300,
  int seed = 42,
  String mode = 'PVP',
  Map<String, DynamicTacticSpec> customTactics = const {},
}) {
  if (opponents.isEmpty) {
    return GauntletResult(
      streakLen: streakLen,
      avgStreak: 0,
      fullSweepPct: 0,
      avgEnemyKilled: 0,
    );
  }
  final safeRuns = math.max(1, runs);
  final rng = math.Random(seed);
  var totalWins = 0;
  var fullSweeps = 0;
  var totalKilled = 0.0;

  for (var r = 0; r < safeRuns; r++) {
    var curTroops =
        List<double>.filled(teamA.units.length, teamA.troopsPerUnit);
    var winsThisRun = 0;
    for (var step = 0; step < streakLen; step++) {
      final sumCur = curTroops.fold<double>(0, (s, v) => s + v);
      if (sumCur <= 1.0) break;
      final opp = opponents[rng.nextInt(opponents.length)];
      final res = _BattleRunner(
        teamA,
        opp,
        rng,
        mode: mode,
        initialTroopsA: curTroops,
        customTactics: customTactics,
      ).run();
      totalKilled += res.killedB;
      if (res.result == 'win') {
        winsThisRun++;
        curTroops = [
          for (final t in res.troopsAList)
            t > 0
                ? math.min(
                    teamA.troopsPerUnit, t + (teamA.troopsPerUnit - t) * 0.15)
                : 0.0,
        ];
      } else {
        break;
      }
    }
    totalWins += winsThisRun;
    if (winsThisRun == streakLen) fullSweeps++;
  }

  return GauntletResult(
    streakLen: streakLen,
    avgStreak: _round2(totalWins / safeRuns),
    fullSweepPct: _round1(100.0 * fullSweeps / safeRuns),
    avgEnemyKilled: (totalKilled / safeRuns).round(),
  );
}

/// Tập chiến pháp đã xác nhận 100% tooltip VN Lv10 & đã cài đặt chính xác trong engine.
const Set<String> kVerifiedSimTactics = {
  // 17 Chiến pháp Cam sở hữu (đã xác nhận VN)
  'Nước Dìm Bảy Quân',
  'Trảm Tướng Đoạt Cờ',
  'Hết Lòng Tương Trợ',
  'Cuồng Phong Nổi Lên',
  'Binh Quý Thần Tốc',
  'Chí Lớn Vượt Khó',
  'Mặc Giáp Cầm Binh',
  'Uy Danh Hiển Hách',
  'Dũng Quán Tam Quân',
  'Phá Quân Đánh Địch',
  'Bắn Kích Viên Môn',
  'Quét Sạch Quân Thù',
  'Thanh Nang Cấp Cứu',
  'Hiền Tài Phò Tá',
  'Dùng Mưu Ly Gián',
  'Phá Trận Giải Vây',
  'Mượn Gió Bẻ Măng',
  // 28 Chiến pháp Tím sở hữu (đã xác nhận VN)
  'Đúc Giáp Hạ Khiên',
  'Phá Đê Diệt Địch',
  'Né Tránh Nhuệ Khí',
  'Vườn Không Nhà Trống',
  'Uống Rượu Ca Hát',
  'Nói Cười Diệt Địch',
  'Tập Kích Đêm',
  'Dáng Vẻ Dũng Mãnh',
  'Lâm Trận Đột Kích',
  'Tập Kích Thần Tốc',
  'Cuồng Phong Diệt Địch',
  'Kế Hay Liên Tiếp',
  'Thu Quân Nghỉ Ngơi',
  'Hỏa Vũ',
  'Chiến Dưỡng Chiến',
  'Dùng Mưu Chiến Thắng',
  'Nghênh Địch',
  'Dựng Cờ Khởi Nghĩa',
  'Văn Trị Võ Công',
  'Bày Mưu Tính Kế',
  'Khuất Phục Quân Thù',
  'Như Tắm Gió Xuân',
  'Cường Tập',
  'Một Kế Quyết Thắng',
  'Bó Tay Bất Lực',
  'Đuổi Giặc Cùng Đường',
  'Thần Linh Giúp Sức',
  'Lâm Nguy Dũng Mãnh',
  // Chiến pháp địch đã xác nhận tooltip VN & cài đặt chuẩn trong engine v3.0
  'Khinh Trang Chi Viện',
  'Thế Chẻ Tre',
  'Gió Lành Trừ Bệnh',
  'Lửa Rực Đốt Doanh',
  'Bóc Lột Tàn Nhẫn',
  'Chặn Đường Lương Địch',
  'Vạch Đường Chỉ Lối',
  'Vững Như Bàn Thạch',
  'Lấy Tĩnh Chế Động',
  'Liệu Sự Như Thần',
  'Kỳ Môn Độn Giáp',
  'Sét Đánh Trên Đầu',
  'Đánh Bất Ngờ',
  'Dồn Sức Chờ',
  'Bát Chiến',
  'Phục Binh Tứ Bề',
  'Tập Kích Bất Ngờ',
  'Đột Kích Ngàn Dặm',
  'Không Thể Ngăn Chặn',
  'Quan Sát Tinh Tường',
  'Thiết Kỵ Càn Quét',
};

/// Tập chiến pháp địch mới hiệu chỉnh ước lượng (hiện đã xác nhận đủ VN trong v3.0).
const Set<String> kEstimatedEnemyTactics = {};

/// Kết quả kiểm tra điều kiện đầu vào trước khi mô phỏng (chống mô phỏng mập mờ).
class SimValidationResult {
  final List<String> missingGenerals;
  final List<String> unknownTactics;
  final List<String> estimatedOnlyTactics;
  final List<String> emptyTacticUnits;

  const SimValidationResult({
    this.missingGenerals = const [],
    this.unknownTactics = const [],
    this.estimatedOnlyTactics = const [],
    this.emptyTacticUnits = const [],
  });

  /// Chặn cứng nếu thiếu tướng, bỏ trống ô chiến pháp, hoặc có chiến pháp chưa có trong engine.
  bool get hasHardBlocker =>
      missingGenerals.isNotEmpty ||
      unknownTactics.isNotEmpty ||
      emptyTacticUnits.isNotEmpty;

  /// Đạt chuẩn 100% không mập mờ (kể cả không dùng thẻ ước lượng).
  bool get isStrictlyValid => !hasHardBlocker && estimatedOnlyTactics.isEmpty;
}

/// Thông số chiến pháp động được phân tích từ dữ liệu người dùng đã quét/lưu trong SQLite.
/// Chỉ hợp lệ (`isUsable`) khi có đầy đủ nội dung hiệu ứng (`effect.length >= 15`).
class DynamicTacticSpec {
  final String name;
  final String type;
  final String category;
  final double rate;
  final String effect;
  final bool hasPrep;
  final double dmgCoeff;
  final double healCoeff;
  final bool isMagic;
  final bool isHybrid;
  final int targetCount;
  final double dmgRed;
  final double dmgInc;
  final double critBonus;
  final double magicCritBonus;
  final double comboBonus;
  final double lifestealBonus;
  final bool chongCu;
  final bool cleanse;
  final List<String> debuffs;

  const DynamicTacticSpec({
    required this.name,
    required this.type,
    required this.category,
    required this.rate,
    required this.effect,
    required this.hasPrep,
    required this.dmgCoeff,
    required this.healCoeff,
    required this.isMagic,
    required this.isHybrid,
    required this.targetCount,
    required this.dmgRed,
    required this.dmgInc,
    required this.critBonus,
    required this.magicCritBonus,
    required this.comboBonus,
    required this.lifestealBonus,
    required this.chongCu,
    required this.cleanse,
    required this.debuffs,
  });

  bool get isUsable => effect.trim().length >= 15;
  bool get isActive => type.toLowerCase().contains('chủ động');
  bool get isPursuit => type.toLowerCase().contains('truy kích');
  bool get isPassiveOrCommand => !isActive && !isPursuit;

  static double _parseRate(String raw, String type) {
    final lowerType = type.toLowerCase();
    if (lowerType.contains('chỉ huy') || lowerType.contains('bị động')) {
      return 1.0;
    }
    final cleaned = raw.contains('→') ? raw.split('→').last : raw;
    final m = RegExp(r'(\d+(?:\.\d+)?)\s*%').firstMatch(cleaned);
    if (m != null) {
      final v = double.tryParse(m.group(1)!) ?? 50.0;
      return (v / 100.0).clamp(0.10, 1.0);
    }
    return 0.50;
  }

  static double _extractLastPct(String text, RegExp pattern) {
    final matches = pattern.allMatches(text).toList();
    if (matches.isEmpty) return 0.0;
    final seg = matches.first.group(0) ?? '';
    final pcts = RegExp(r'(\d+(?:\.\d+)?)\s*%')
        .allMatches(seg)
        .map((m) => double.tryParse(m.group(1)!) ?? 0.0)
        .toList();
    if (pcts.isEmpty) return 0.0;
    return pcts.last / 100.0;
  }

  factory DynamicTacticSpec.fromDb({
    required String name,
    required String type,
    required String category,
    required String rate,
    required String effect,
  }) {
    final low = effect.toLowerCase();
    final hasPrep = low.contains('chuẩn bị');

    final hasMagicWord =
        low.contains('mưu lược') || category.toLowerCase().contains('mưu lược');
    final hasPhysWord =
        low.contains('binh đao') || category.toLowerCase().contains('binh đao');
    final isHybrid =
        (low.contains('mưu lược') && low.contains('binh đao')) ||
            category.toLowerCase().contains('văn võ');
    final isMagic = hasMagicWord && !hasPhysWord;

    // Số mục tiêu
    var targets = 1;
    if (low.contains('toàn bộ') ||
        low.contains('toàn địch') ||
        low.contains('toàn quân')) {
      targets = 3;
    } else if (low.contains('2 địch') ||
        low.contains('2 mục tiêu') ||
        low.contains('2 đồng đội') ||
        low.contains('2 người') ||
        low.contains('2 quân')) {
      targets = 2;
    }

    // Hệ số sát thương (ưu tiên số Lv10 sau dấu →)
    var dmgCoeff = _extractLastPct(
      low,
      RegExp(
          r'(?:\d+(?:\.\d+)?%\s*(?:→|->|-)\s*)?\d+(?:\.\d+)?%\s*(?:st|sát thương)'),
    );
    if (dmgCoeff == 0 && (low.contains('gây') && low.contains('%'))) {
      dmgCoeff = _extractLastPct(
        low,
        RegExp(
            r'gây[^.,;]{0,30}(?:\d+(?:\.\d+)?%\s*(?:→|->|-)\s*)?\d+(?:\.\d+)?%'),
      );
    }

    // Hệ số hồi máu
    var healCoeff = _extractLastPct(
      low,
      RegExp(
          r'(?:hồi|trị liệu)[^.,;]{0,35}(?:\d+(?:\.\d+)?%\s*(?:→|->|-)\s*)?\d+(?:\.\d+)?%'),
    );
    if (healCoeff == 0 &&
        category.toLowerCase().contains('trị liệu') &&
        low.contains('%')) {
      healCoeff = _extractLastPct(
          low, RegExp(r'(?:\d+(?:\.\d+)?%\s*(?:→|->|-)\s*)?\d+(?:\.\d+)?%'));
    }

    // Giảm / Tăng sát thương
    final dmgRed = _extractLastPct(
      low,
      RegExp(
          r'giảm\s+(?:\d+(?:\.\d+)?%\s*(?:→|->|-)\s*)?\d+(?:\.\d+)?%\s*(?:st|sát thương)'),
    ).clamp(0.0, 0.45);
    final dmgInc = _extractLastPct(
      low,
      RegExp(
          r'tăng\s+(?:\d+(?:\.\d+)?%\s*(?:→|->|-)\s*)?\d+(?:\.\d+)?%\s*(?:st|sát thương)'),
    ).clamp(0.0, 0.45);

    final critBonus = low.contains('hội tâm') ? 0.12 : 0.0;
    final magicCritBonus = low.contains('kỳ mưu') ? 0.12 : 0.0;
    final comboBonus = low.contains('liên kích') ? 0.25 : 0.0;
    final lifestealBonus = low.contains('chiêu hàng') ? 0.15 : 0.0;
    final chongCu = low.contains('chống cự');
    final cleanse =
        (low.contains('xóa') || low.contains('giải')) &&
            (low.contains('bất lợi') ||
                low.contains('debuff') ||
                low.contains('trạng thái'));

    final debuffs = <String>[];
    if (low.contains('hỏa công')) debuffs.add('hoa_cong');
    if (low.contains('lũ lụt')) debuffs.add('lu_lut');
    if (low.contains('bão tố')) debuffs.add('bao_to');
    if (low.contains('hỗn loạn')) debuffs.add('hon_loan');
    if (low.contains('kinh sợ')) debuffs.add('kinh_so');
    if (low.contains('tước vũ khí')) debuffs.add('tuoc_vu_khi');
    if (low.contains('hết kế')) debuffs.add('het_ke');
    if (low.contains('cạn lương')) debuffs.add('can_luong');
    if (low.contains('sợ hãi')) debuffs.add('so_hai');
    if (low.contains('suy yếu')) debuffs.add('suy_yeu');

    return DynamicTacticSpec(
      name: name,
      type: type,
      category: category,
      rate: _parseRate(rate, type),
      effect: effect,
      hasPrep: hasPrep,
      dmgCoeff: dmgCoeff.clamp(0.0, 5.0),
      healCoeff: healCoeff.clamp(0.0, 4.0),
      isMagic: isMagic,
      isHybrid: isHybrid,
      targetCount: targets,
      dmgRed: dmgRed,
      dmgInc: dmgInc,
      critBonus: critBonus,
      magicCritBonus: magicCritBonus,
      comboBonus: comboBonus,
      lifestealBonus: lifestealBonus,
      chongCu: chongCu,
      cleanse: cleanse,
      debuffs: debuffs,
    );
  }
}

/// Kiểm tra đầy đủ thông tin tướng & chiến pháp trước khi cho phép chạy mô phỏng.
SimValidationResult validateSimulationInputs(
  SimTeamSpec teamA,
  List<SimTeamSpec> opponents, {
  Map<String, DynamicTacticSpec> customTactics = const {},
}) {
  final missingGens = <String>{};
  final unknownTactics = <String>{};
  final estimatedOnly = <String>{};
  final emptyUnits = <String>{};

  void checkTeam(SimTeamSpec t) {
    for (final u in t.units) {
      if (!kSimGenerals.containsKey(u.name)) {
        missingGens.add(u.name);
      }
      if (u.tactics.length < 2 || u.tactics.any((s) => s.trim().isEmpty)) {
        emptyUnits.add('${u.name} (${t.name})');
      }
      for (final raw in u.tactics) {
        final name = raw.trim();
        if (name.isEmpty) continue;
        if (kVerifiedSimTactics.contains(name)) continue;
        final dyn = customTactics[name];
        if (dyn != null) {
          if (dyn.isUsable) continue;
          unknownTactics.add('$name (đã lưu nhưng thiếu nội dung hiệu ứng)');
          continue;
        }
        if (kEstimatedEnemyTactics.contains(name)) {
          estimatedOnly.add(name);
        } else {
          unknownTactics.add(name);
        }
      }
    }
  }

  checkTeam(teamA);
  for (final opp in opponents) {
    checkTeam(opp);
  }

  return SimValidationResult(
    missingGenerals: missingGens.toList()..sort(),
    unknownTactics: unknownTactics.toList()..sort(),
    estimatedOnlyTactics: estimatedOnly.toList()..sort(),
    emptyTacticUnits: emptyUnits.toList()..sort(),
  );
}

/// Chạy báo cáo mô phỏng đầy đủ 1 đội trước danh sách đối thủ (kèm tùy chọn Gauntlet).
TeamSimulationReport simulateAgainstBenchmarks(
  SimTeamSpec team,
  List<SimTeamSpec> benchmarks, {
  int runs = 300,
  int seed = 42,
  String mode = 'PVP',
  int gauntletLen = 0,
  Map<String, DynamicTacticSpec> customTactics = const {},
}) {
  final opps = benchmarks.isNotEmpty
      ? benchmarks
      : (mode == 'NPC' ? kDefaultNpcBenchmarks : kDefaultPvpBenchmarks);
  final matchups = <SimMatchupResult>[];
  for (var i = 0; i < opps.length; i++) {
    matchups.add(
      simulateMatchup(
        team,
        opps[i],
        runs: runs,
        seed: seed + i * 17,
        mode: mode,
        customTactics: customTactics,
      ),
    );
  }
  final avgWr = matchups.isEmpty
      ? 0.0
      : _round1(
          matchups.fold<double>(0, (s, m) => s + m.winRate) / matchups.length);

  final gauntlet = gauntletLen > 0
      ? simulateGauntlet(
          team,
          opps,
          streakLen: gauntletLen,
          runs: runs,
          seed: seed + 999,
          mode: mode,
          customTactics: customTactics,
        )
      : null;

  return TeamSimulationReport(
    teamName: team.name,
    mode: mode,
    runs: runs,
    avgWinRate: avgWr,
    matchups: matchups,
    gauntlet: gauntlet,
  );
}

/// Auto-Grid Search: thử thay lần lượt danh sách [candidates] vào ô chiến pháp [tacticSlotIndex]
/// của tướng [unitIndex] và xếp hạng giảm dần theo tỷ lệ thắng trung bình.
List<GridSearchEntry> runTacticGridSearch({
  required SimTeamSpec baseTeam,
  required int unitIndex,
  required int tacticSlotIndex,
  required List<String> candidates,
  required List<SimTeamSpec> benchmarks,
  int runs = 150,
  int seed = 42,
  String mode = 'PVP',
  Map<String, DynamicTacticSpec> customTactics = const {},
}) {
  if (unitIndex < 0 ||
      unitIndex >= baseTeam.units.length ||
      candidates.isEmpty) {
    return const [];
  }
  final opps = benchmarks.isNotEmpty
      ? benchmarks
      : (mode == 'NPC' ? kDefaultNpcBenchmarks : kDefaultPvpBenchmarks);
  final entries = <GridSearchEntry>[];

  for (var cIdx = 0; cIdx < candidates.length; cIdx++) {
    final tactic = candidates[cIdx];
    final teamCopy = baseTeam.copyWith();
    final u = teamCopy.units[unitIndex];
    final newTactics = List<String>.from(u.tactics);
    while (newTactics.length <= tacticSlotIndex) {
      newTactics.add('');
    }
    newTactics[tacticSlotIndex] = tactic;
    teamCopy.units[unitIndex] = u.copyWith(tactics: newTactics);

    final wrs = <double>[];
    for (var bIdx = 0; bIdx < opps.length; bIdx++) {
      final m = simulateMatchup(
        teamCopy,
        opps[bIdx],
        runs: runs,
        seed: seed + cIdx * 50 + bIdx,
        mode: mode,
        customTactics: customTactics,
      );
      wrs.add(m.winRate);
    }
    final avgWr = wrs.isEmpty
        ? 0.0
        : _round1(wrs.fold<double>(0, (s, w) => s + w) / wrs.length);
    entries.add(
      GridSearchEntry(
        label: '${u.name}: $tactic',
        tacticName: tactic,
        avgWinRate: avgWr,
        matchupWinRates: wrs,
      ),
    );
  }

  entries.sort((a, b) => b.avgWinRate.compareTo(a.avgWinRate));
  return entries;
}
