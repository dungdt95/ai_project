import 'dart:typed_data';
import '../../core/utils/json_helpers.dart';
import '../../data/models/battle_report.dart';
import '../../data/models/gear_item.dart';
import '../../data/models/general.dart';
import '../../data/models/horse_item.dart';
import '../../data/models/meta_team.dart';
import '../../data/models/tactic.dart';
import '../../data/models/tactical_note.dart';
import '../../data/models/team_lineup.dart';
import 'ai_client.dart';

enum ScanImageType {
  enemyTeam('Đội đối thủ (Thẻ đội hình)'),
  battleReport('Chiến báo PvP'),
  generalOrTactic('Tướng / Chiến pháp'),
  gearOrHorse('Trang bị / Ngựa'),
  thaoLuoc('Thao Lược');

  final String label;
  const ScanImageType(this.label);
}

class AiScanResult {
  final ScanImageType type;
  final String summary;
  final MetaTeam? metaTeam;
  final BattleReport? battleReport;
  final General? general;
  final Tactic? tactic;
  final GearItem? gear;
  final HorseItem? horse;
  final TacticalNote? note;

  const AiScanResult({
    required this.type,
    required this.summary,
    this.metaTeam,
    this.battleReport,
    this.general,
    this.tactic,
    this.gear,
    this.horse,
    this.note,
  });
}

class AiGameAssistant {
  final AiClient _client;

  const AiGameAssistant(this._client);

  Future<AiScanResult> scanScreenshot(
    Uint8List imageBytes,
    ScanImageType type, {
    String mimeType = 'image/jpeg',
  }) async {
    switch (type) {
      case ScanImageType.enemyTeam:
        return _scanEnemyTeamCard(imageBytes, mimeType);
      case ScanImageType.battleReport:
        return _scanBattleReport(imageBytes, mimeType);
      case ScanImageType.generalOrTactic:
        return _scanGeneralOrTactic(imageBytes, mimeType);
      case ScanImageType.gearOrHorse:
        return _scanGearOrHorse(imageBytes, mimeType);
      case ScanImageType.thaoLuoc:
        return _scanThaoLuoc(imageBytes, mimeType);
    }
  }

  Future<AiScanResult> _scanEnemyTeamCard(
      Uint8List bytes, String mimeType) async {
    const prompt = '''
Đọc ảnh chụp màn hình THẺ ĐỘI HÌNH ĐỐI THỦ (3 tướng + trận hình + 3 dòng chiến pháp dưới mỗi tướng) trong game Tam Quốc: Mưu Định Thiên Hạ (tiếng Việt).
Chú ý quan trọng:
- Dòng chiến pháp ĐẦU TIÊN dưới mỗi tướng là Chiến pháp gốc (bỏ qua, KHÔNG đưa vào mảng tactics).
- Chỉ lấy 2 chiến pháp PHỤ (dòng 2 và dòng 3 dưới mỗi tướng) vào mảng tactics.
- Suy luận vị trí "front" hoặc "back" dựa theo Trận hình (vd: Cánh Cung 1 Trước 2 Sau; Cánh Nhạn / Vuông Tròn 2 Trước 1 Sau; Mũi Dùi / Vảy Cá 1 Trước 2 Sau; Trận Hàng Ngang 3 Trước) và vai trò tướng.
Trả về JSON:
- name: tên gợi nhớ cho đội đối thủ (vd "Gia Cát-Đại Kiều-Hoàng Cái (Cánh Nhạn)")
- formation: 1 trong 6 tên chuẩn (Trận Hàng Ngang, Cánh Cung, Cánh Nhạn, Vuông Tròn, Mũi Dùi, Vảy Cá)
- units: mảng đúng 3 phần tử, mỗi phần tử gồm:
  - generalName: tên tướng tiếng Việt chuẩn
  - pos: "front" hoặc "back"
  - statFocus: "vo", "tri", "thong" hoặc "cd"
  - tactics: mảng 2 tên chiến pháp phụ (dòng 2 & 3 dưới tướng)
''';
    const schema = {
      'type': 'OBJECT',
      'properties': {
        'name': {'type': 'STRING'},
        'formation': {'type': 'STRING'},
        'units': {
          'type': 'ARRAY',
          'items': {
            'type': 'OBJECT',
            'properties': {
              'generalName': {'type': 'STRING'},
              'pos': {'type': 'STRING'},
              'statFocus': {'type': 'STRING'},
              'tactics': {
                'type': 'ARRAY',
                'items': {'type': 'STRING'},
              },
            },
            'required': ['generalName', 'pos', 'tactics'],
          },
        },
      },
      'required': ['name', 'formation', 'units'],
    };
    final json = await _client.generateJson(
      prompt,
      schema,
      imageBytes: bytes,
      mimeType: mimeType,
    );
    final rawUnits = readMapList(json, 'units');
    if (rawUnits.isEmpty) {
      throw const AiException(
        AiErrorCode.badResponse,
        'Không nhận diện được 3 tướng trong ảnh đội hình.',
      );
    }
    final units = [
      for (final m in rawUnits.take(3))
        TeamUnitSlot(
          generalName: readString(m, 'generalName').trim(),
          pos: readString(m, 'pos', fallback: 'back') == 'front'
              ? 'front'
              : 'back',
          statFocus: readString(m, 'statFocus', fallback: 'vo'),
          tactics: readStringList(m, 'tactics').take(2).toList(),
        ),
    ];
    final formation = readString(json, 'formation', fallback: 'Cánh Cung');
    final name = readString(json, 'name').trim().isEmpty
        ? '${units.map((u) => u.generalName).join('-')} ($formation)'
        : readString(json, 'name').trim();
    final meta = MetaTeam(
      name: name,
      category: 'PVP',
      formation: formation,
      units: units,
    );
    return AiScanResult(
      type: ScanImageType.enemyTeam,
      summary: 'Đối thủ Meta: ${meta.name}',
      metaTeam: meta,
    );
  }

  Future<AiScanResult> _scanBattleReport(
      Uint8List bytes, String mimeType) async {
    const prompt = '''
Bạn là trợ lý đọc ảnh chụp màn hình game Tam Quốc: Mưu Định Thiên Hạ (tiếng Việt).
Hãy trích xuất thông tin chiến báo PvP từ ảnh vào JSON:
- myTeam: tên hoặc 3 tướng đội phe ta
- enemyTeam: tên hoặc 3 tướng đội địch
- enemyPlayer: tên người chơi địch (nếu có)
- result: "win", "draw" hoặc "loss"
- myTroopsLeft: số quân ta còn lại (số nguyên)
- enemyTroopsLeft: số quân địch còn lại (số nguyên)
- merit: chiến tích nhận được (số nguyên, 0 nếu không thấy)
- lesson: bài học chiến thuật ngắn gọn (1-2 câu tiếng Việt)
''';
    const schema = {
      'type': 'OBJECT',
      'properties': {
        'myTeam': {'type': 'STRING'},
        'enemyTeam': {'type': 'STRING'},
        'enemyPlayer': {'type': 'STRING'},
        'result': {'type': 'STRING'},
        'myTroopsLeft': {'type': 'INTEGER'},
        'enemyTroopsLeft': {'type': 'INTEGER'},
        'merit': {'type': 'INTEGER'},
        'lesson': {'type': 'STRING'},
      },
      'required': ['myTeam', 'enemyTeam', 'result', 'lesson'],
    };
    final json = await _client.generateJson(
      prompt,
      schema,
      imageBytes: bytes,
      mimeType: mimeType,
    );
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final report = BattleReport.fromJson({...json, 'date': dateStr});
    return AiScanResult(
      type: ScanImageType.battleReport,
      summary:
          '${report.myTeam} vs ${report.enemyTeam} (${report.result.toUpperCase()})',
      battleReport: report,
    );
  }

  Future<AiScanResult> _scanGeneralOrTactic(
      Uint8List bytes, String mimeType) async {
    const prompt = '''
Đọc ảnh chụp màn hình Tướng hoặc Chiến pháp trong game Tam Quốc: Mưu Định Thiên Hạ (tiếng Việt).
Trả về JSON:
- kind: "general" hoặc "tactic"
- name: tên tiếng Việt chuẩn
- faction: Ngô/Ngụy/Thục/Quần (nếu là tướng)
- troopType: Thuẫn/Thương/Kỵ/Cung (nếu là tướng)
- level: cấp tướng (số nguyên, mặc định 50)
- rarity: Cam/Tím (nếu là chiến pháp)
- type: Chủ Động/Chỉ Huy/Bị Động/Truy Kích (nếu là chiến pháp)
- category: Binh Đao/Mưu Lược/Trị Liệu/Phòng Thủ/Hỗ Trợ/Văn Võ
- rate: tỷ lệ kích hoạt (vd "55%")
- description: mô tả ngắn gọn chiến pháp gốc hoặc hiệu ứng Lv10
''';
    const schema = {
      'type': 'OBJECT',
      'properties': {
        'kind': {'type': 'STRING'},
        'name': {'type': 'STRING'},
        'faction': {'type': 'STRING'},
        'troopType': {'type': 'STRING'},
        'level': {'type': 'INTEGER'},
        'rarity': {'type': 'STRING'},
        'type': {'type': 'STRING'},
        'category': {'type': 'STRING'},
        'rate': {'type': 'STRING'},
        'description': {'type': 'STRING'},
      },
      'required': ['kind', 'name'],
    };
    final json = await _client.generateJson(
      prompt,
      schema,
      imageBytes: bytes,
      mimeType: mimeType,
    );
    final kind = readString(json, 'kind', fallback: 'tactic').toLowerCase();
    final name = readString(json, 'name').trim();
    if (name.isEmpty) {
      throw const AiException(
          AiErrorCode.badResponse, 'Không nhận diện được tên từ ảnh.');
    }
    if (kind == 'general') {
      final g = General(
        name: name,
        faction: readString(json, 'faction', fallback: 'Quần'),
        troopType: readString(json, 'troopType', fallback: 'Thương'),
        level: readInt(json, 'level', fallback: 50),
        signatureDesc: readString(json, 'description'),
      );
      return AiScanResult(
        type: ScanImageType.generalOrTactic,
        summary:
            'Tướng ${g.name} (${g.faction} · ${g.troopType} · Lv${g.level})',
        general: g,
      );
    }
    final t = Tactic(
      name: name,
      rarity: readString(json, 'rarity', fallback: 'Cam'),
      type: readString(json, 'type', fallback: 'Chủ Động'),
      category: readString(json, 'category', fallback: 'Binh Đao'),
      rate: readString(json, 'rate', fallback: '50%'),
      effect: readString(json, 'description'),
    );
    return AiScanResult(
      type: ScanImageType.generalOrTactic,
      summary: 'Chiến pháp ${t.name} (${t.rarity} · ${t.type} · ${t.rate})',
      tactic: t,
    );
  }

  Future<AiScanResult> _scanGearOrHorse(
      Uint8List bytes, String mimeType) async {
    const prompt = '''
Đọc ảnh chụp Trang bị hoặc Ngựa trong game Tam Quốc: Mưu Định Thiên Hạ (tiếng Việt).
Trả về JSON:
- kind: "gear" hoặc "horse"
- name: tên trang bị hoặc ngựa
- rarity: "Cam" hoặc "Tím"
- stat1Name: Võ/Trí/Thống/CĐ
- stat1Value: số thực (vd 9.5)
- stat2Name: Võ/Trí/Thống/CĐ
- stat2Value: số thực (vd 7.2)
- special: tên đặc kỹ (nếu có, để trống nếu không)
''';
    const schema = {
      'type': 'OBJECT',
      'properties': {
        'kind': {'type': 'STRING'},
        'name': {'type': 'STRING'},
        'rarity': {'type': 'STRING'},
        'stat1Name': {'type': 'STRING'},
        'stat1Value': {'type': 'NUMBER'},
        'stat2Name': {'type': 'STRING'},
        'stat2Value': {'type': 'NUMBER'},
        'special': {'type': 'STRING'},
      },
      'required': ['kind', 'name'],
    };
    final json = await _client.generateJson(
      prompt,
      schema,
      imageBytes: bytes,
      mimeType: mimeType,
    );
    final kind = readString(json, 'kind', fallback: 'gear').toLowerCase();
    if (kind == 'horse') {
      final h = HorseItem.fromJson(json);
      return AiScanResult(
        type: ScanImageType.gearOrHorse,
        summary:
            'Ngựa ${h.name} (${h.stat1Name} +${h.stat1Value}, ${h.stat2Name} +${h.stat2Value})',
        horse: h,
      );
    }
    final g = GearItem.fromJson(json);
    return AiScanResult(
      type: ScanImageType.gearOrHorse,
      summary:
          'Trang bị ${g.name} (${g.stat1Name} +${g.stat1Value}, ${g.stat2Name} +${g.stat2Value})',
      gear: g,
    );
  }

  Future<AiScanResult> _scanThaoLuoc(Uint8List bytes, String mimeType) async {
    const prompt = '''
Đọc ảnh chụp màn hình Thao Lược trong game Tam Quốc: Mưu Định Thiên Hạ (tiếng Việt).
Trả về JSON:
- title: tên tướng + tên Thao Lược chính
- content: tóm tắt toàn bộ Thao Lược (Cam + Tím) và hiệu ứng đọc được từ ảnh
''';
    const schema = {
      'type': 'OBJECT',
      'properties': {
        'title': {'type': 'STRING'},
        'content': {'type': 'STRING'},
      },
      'required': ['title', 'content'],
    };
    final json = await _client.generateJson(
      prompt,
      schema,
      imageBytes: bytes,
      mimeType: mimeType,
    );
    final note = TacticalNote(
      title: readString(json, 'title', fallback: 'Thao Lược mới'),
      category: 'Thao Lược',
      content: readString(json, 'content'),
    );
    return AiScanResult(
      type: ScanImageType.thaoLuoc,
      summary: note.title,
      note: note,
    );
  }

  /// Gọi Gemini Free đề xuất đội hình từ gói dữ liệu thô rút gọn (KHÔNG gửi đội cũ để tránh neo thiên kiến).
  Future<List<TeamLineup>> suggestTeams({
    required List<General> ownedGenerals,
    required List<Tactic> ownedTactics,
    required String modeLabel,
    Set<String> bannedGenerals = const {},
    List<TeamLineup> lockedTeams = const [],
  }) async {
    final lockedGeneralNames = <String>{
      for (final t in lockedTeams)
        for (final u in t.units) u.generalName,
    };
    final lockedTacticNames = <String>{
      for (final t in lockedTeams)
        for (final u in t.units) ...u.tactics,
    };

    final availGenerals = ownedGenerals
        .where((g) =>
            !bannedGenerals.contains(g.name) &&
            !lockedGeneralNames.contains(g.name))
        .map((g) => '${g.name}(${g.faction}/${g.troopType}/Lv${g.level})')
        .join(', ');
    final availTactics = ownedTactics
        .where((t) => !lockedTacticNames.contains(t.name))
        .map((t) => '${t.name}(${t.rarity}/${t.type})')
        .join(', ');
    final slotsNeeded = (5 - lockedTeams.length).clamp(1, 5);

    final prompt = '''
Bạn là chuyên gia xếp đội hình game Tam Quốc: Mưu Định Thiên Hạ.
Chế độ mục tiêu: $modeLabel. Cần xếp thêm $slotsNeeded đội mới (3 tướng/đội).
Quy tắc BẮT BUỘC:
1. KHÔNG dùng lại tướng hay chiến pháp giữa các đội.
2. Ưu tiên kích 3/3 cùng phe (Thục, Ngô, Quần, Ngụy) và 1 Tank Hàng Trước (front) + 2 Hàng Sau (back).
3. Chỉ dùng ĐÚNG tên tướng và chiến pháp trong danh sách dưới đây:
- Tướng khả dụng: $availGenerals
- Chiến pháp khả dụng: $availTactics
Trả về JSON theo schema.
''';

    const schema = {
      'type': 'OBJECT',
      'properties': {
        'teams': {
          'type': 'ARRAY',
          'items': {
            'type': 'OBJECT',
            'properties': {
              'name': {'type': 'STRING'},
              'role': {'type': 'STRING'},
              'formation': {'type': 'STRING'},
              'winMatchups': {'type': 'STRING'},
              'avoidMatchups': {'type': 'STRING'},
              'units': {
                'type': 'ARRAY',
                'items': {
                  'type': 'OBJECT',
                  'properties': {
                    'generalName': {'type': 'STRING'},
                    'pos': {'type': 'STRING'},
                    'statFocus': {'type': 'STRING'},
                    'tactics': {
                      'type': 'ARRAY',
                      'items': {'type': 'STRING'},
                    },
                  },
                  'required': ['generalName', 'pos', 'tactics'],
                },
              },
            },
            'required': ['name', 'formation', 'units'],
          },
        },
      },
      'required': ['teams'],
    };

    final json = await _client.generateJson(prompt, schema);
    final rawTeams = readMapList(json, 'teams');
    final result = <TeamLineup>[...lockedTeams];
    for (final m in rawTeams) {
      if (result.length >= 5) break;
      result.add(TeamLineup.fromJson({...m, 'slotIndex': result.length + 1}));
    }
    return result;
  }
}
