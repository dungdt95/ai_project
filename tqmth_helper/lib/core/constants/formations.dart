class FormationSpec {
  final String name;
  final String summary;
  final double frontDmgRed;
  final double backDmgInc;
  final double frontThong;
  final double backCombo;
  final double frontDmgInc;
  final double backDmgRed;
  final double frontEvade;
  final double backCrit;

  const FormationSpec({
    required this.name,
    required this.summary,
    this.frontDmgRed = 0.0,
    this.backDmgInc = 0.0,
    this.frontThong = 0.0,
    this.backCombo = 0.0,
    this.frontDmgInc = 0.0,
    this.backDmgRed = 0.0,
    this.frontEvade = 0.0,
    this.backCrit = 0.0,
  });
}

const Map<String, FormationSpec> kFormations = {
  'Cánh Cung': FormationSpec(
    name: 'Cánh Cung',
    summary: 'Trước -6% ST nhận · Sau +12% ST gây ra',
    frontDmgRed: 0.06,
    backDmgInc: 0.12,
  ),
  'Cánh Nhạn': FormationSpec(
    name: 'Cánh Nhạn',
    summary: 'Trước +20 Thống · Sau +15% ST gây ra',
    frontThong: 20,
    backDmgInc: 0.15,
  ),
  'Vuông Tròn': FormationSpec(
    name: 'Vuông Tròn',
    summary: 'Trước -5% ST nhận · Sau +40% Liên Kích',
    frontDmgRed: 0.05,
    backCombo: 0.40,
  ),
  'Mũi Dùi': FormationSpec(
    name: 'Mũi Dùi',
    summary: 'Trước +16% ST gây ra · Sau -5% ST nhận',
    frontDmgInc: 0.16,
    backDmgRed: 0.05,
  ),
  'Vảy Cá': FormationSpec(
    name: 'Vảy Cá',
    summary: 'Trước +12% Né Tránh · Sau +8% Hội Tâm/Kỳ Mưu',
    frontEvade: 0.12,
    backCrit: 0.08,
  ),
  'Trận Hàng Ngang': FormationSpec(
    name: 'Trận Hàng Ngang',
    summary: 'Hàng Trước -8% ST nhận (cân bằng)',
    frontDmgRed: 0.08,
  ),
};

List<String> get kFormationNames => kFormations.keys.toList(growable: false);
