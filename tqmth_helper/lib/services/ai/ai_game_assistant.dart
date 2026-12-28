import 'dart:typed_data';
import '../../core/constants/formations.dart';
import '../../core/utils/json_helpers.dart';
import '../../core/utils/name_matcher.dart';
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

class EnemyUnitScanDraft {
  final NameMatchResult generalMatch;
  final String pos;
  final String statFocus;
  final List<NameMatchResult> tacticMatches;

  const EnemyUnitScanDraft({
    required this.generalMatch,
    required this.pos,
    required this.statFocus,
    required this.tacticMatches,
  });
}

class EnemyTeamScanDraft {
  final String side; // 'single' | 'left' | 'right'
  final String playerName;
  final String name;
  final String formation;
  final List<EnemyUnitScanDraft> units;

  const EnemyTeamScanDraft({
    this.side = 'single',
    this.playerName = '',
    required this.name,
    required this.formation,
    required this.units,
  });
}

class AiScanResult {
  final ScanImageType type;
  final String summary;
  final MetaTeam? metaTeam;
  final EnemyTeamScanDraft? enemyDraft;
  final List<EnemyTeamScanDraft> enemyDrafts;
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
    this.enemyDraft,
    this.enemyDrafts = const [],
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
    Iterable<String> extraGenerals = const [],
    Iterable<String> extraTactics = const [],
  }) async {
    switch (type) {
      case ScanImageType.enemyTeam:
        return _scanEnemyTeamCard(
          imageBytes,
          mimeType,
          extraGenerals: extraGenerals,
          extraTactics: extraTactics,
        );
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
    Uint8List bytes,
    String mimeType, {
    Iterable<String> extraGenerals = const [],
    Iterable<String> extraTactics = const [],
  }) async {
    final genDict = {...kKnownGeneralDictionary, ...extraGenerals}
        .where((s) => s.trim().isNotEmpty)
        .toList()
      ..sort();
    final tacticDict = {...kKnownTacticDictionary, ...extraTactics}
        .where((s) => s.trim().isNotEmpty)
        .toList()
      ..sort();

    final prompt = '''
Đọc ảnh chụp màn hình ĐỘI HÌNH hoặc CHIẾN BÁO PVP trong game Tam Quốc: Mưu Định Thiên Hạ (tiếng Việt).

PHÂN BIỆT 2 TRƯỜNG HỢP ẢNH:
- Trường hợp 1 — THẺ ĐỘI HÌNH ĐƠN (chỉ có 1 đội gồm 3 tướng): trả về mảng "teams" gồm ĐÚNG 1 phần tử với side = "single".
- Trường hợp 2 — ẢNH CHIẾN BÁO PVP CÓ 2 ĐỘI (3 tướng BÊN TRÁI vs 3 tướng BÊN PHẢI): BẮT BUỘC trích xuất ĐẦY ĐỦ CẢ 2 ĐỘI vào mảng "teams" gồm ĐÚNG 2 phần tử:
  + Phần tử 1: side = "left" (3 tướng bên trái + tên người chơi góc trên trái + trận hình bên trái).
  + Phần tử 2: side = "right" (3 tướng bên phải + tên người chơi góc trên phải + trận hình bên phải).

BỐ CỤC 3 Ô CHIẾN PHÁP DƯỚI MỖI TƯỚNG:
- Ô 1 (trên cùng): Chiến pháp GỐC của tướng -> BỎ QUA, KHÔNG đưa vào mảng tactics.
- Ô 2 (giữa): Chiến pháp phụ 1 -> đưa vào tactics[0].
- Ô 3 (dưới cùng): Chiến pháp phụ 2 -> đưa vào tactics[1].

QUY TẮC OCR CỰC KỲ QUAN TRỌNG:
1. TÊN XUỐNG DÒNG (2 DÒNG): Tên chiến pháp trong mỗi ô thường bị ngắt thành 2 DÒNG. BẮT BUỘC đọc HẾT cả 2 dòng trong cùng 1 ô rồi ghép thành 1 chuỗi duy nhất cách nhau bởi dấu cách!
   Ví dụ:
   - "Lửa Rực Đốt" + "Doanh" => "Lửa Rực Đốt Doanh"
   - "Chặn Đường" + "Lương Địch" => "Chặn Đường Lương Địch"
   - "Vạch Đường Chỉ" + "Lối" => "Vạch Đường Chỉ Lối"
   - "Thần Linh Giúp" + "Sức" => "Thần Linh Giúp Sức"
   - "Thuyền Cỏ Mượn" + "Tên" => "Thuyền Cỏ Mượn Tên"
   - "Phá Trận" + "Giải Vây" => "Phá Trận Giải Vây"
   - "Nước Dìm" + "Bảy Quân" => "Nước Dìm Bảy Quân"
2. CHÍNH TẢ & DẤU TIẾNG VIỆT: Đối chiếu thật kỹ dấu tiếng Việt với danh sách chuẩn dưới đây:
   - Tướng tham khảo: ${genDict.join(', ')}
   - Chiến pháp tham khảo: ${tacticDict.join(', ')}
3. Suy luận vị trí "front" (Hàng trước) hoặc "back" (Hàng sau) theo Trận hình (Cánh Cung / Mũi Dùi / Vảy Cá: 1 Trước 2 Sau; Cánh Nhạn / Vuông Tròn: 2 Trước 1 Sau; Trận Hàng Ngang: 3 Trước).

Trả về JSON theo schema với mảng "teams" (1 hoặc 2 đội).
''';
    const schema = {
      'type': 'OBJECT',
      'properties': {
        'teams': {
          'type': 'ARRAY',
          'items': {
            'type': 'OBJECT',
            'properties': {
              'side': {'type': 'STRING'},
              'playerName': {'type': 'STRING'},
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
            'required': ['side', 'formation', 'units'],
          },
        },
      },
      'required': ['teams'],
    };
    final json = await _client.generateJson(
      prompt,
      schema,
      imageBytes: bytes,
      mimeType: mimeType,
    );
    final rawTeams = readMapList(json, 'teams');
    if (rawTeams.isEmpty) {
      throw const AiException(
        AiErrorCode.badResponse,
        'Không nhận diện được đội hình nào trong ảnh.',
      );
    }

    final drafts = <EnemyTeamScanDraft>[];
    final metas = <MetaTeam>[];

    for (var tIdx = 0; tIdx < rawTeams.take(2).length; tIdx++) {
      final tm = rawTeams[tIdx];
      final rawUnits = readMapList(tm, 'units');
      if (rawUnits.isEmpty) continue;

      final rawSide = readString(tm, 'side', fallback: 'single').toLowerCase();
      final side = (rawSide == 'left' || rawSide == 'right')
          ? rawSide
          : (rawTeams.length == 2 ? (tIdx == 0 ? 'left' : 'right') : 'single');
      final playerName = readString(tm, 'playerName').trim();
      final rawFormation = readString(tm, 'formation', fallback: 'Cánh Cung');
      final formMatch = matchKnownName(rawFormation, kFormationNames);
      final formation = formMatch.isMatched ? formMatch.matched : 'Cánh Cung';

      final draftUnits = <EnemyUnitScanDraft>[];
      final units = <TeamUnitSlot>[];
      for (final m in rawUnits.take(3)) {
        final rawGen = readString(m, 'generalName').trim();
        final genMatch = matchKnownName(rawGen, genDict);
        final pos = readString(m, 'pos', fallback: 'back') == 'front'
            ? 'front'
            : 'back';
        final statFocus = readString(m, 'statFocus', fallback: 'vo');
        final rawTactics = readStringList(m, 'tactics').take(2).toList();
        while (rawTactics.length < 2) {
          rawTactics.add('');
        }
        final tacticMatches = [
          for (final t in rawTactics) matchKnownName(t, tacticDict),
        ];
        draftUnits.add(
          EnemyUnitScanDraft(
            generalMatch: genMatch,
            pos: pos,
            statFocus: statFocus,
            tacticMatches: tacticMatches,
          ),
        );
        units.add(
          TeamUnitSlot(
            generalName: genMatch.matched,
            pos: pos,
            statFocus: statFocus,
            tactics: [for (final t in tacticMatches) t.matched],
          ),
        );
      }

      final genJoined =
          units.map((u) => u.generalName).where((s) => s.isNotEmpty).join('-');
      final playerPrefix = playerName.isNotEmpty ? '$playerName: ' : '';
      final defaultName = '$playerPrefix$genJoined ($formation)';
      final rawName = readString(tm, 'name').trim();
      final name = rawName.isEmpty ? defaultName : rawName;

      drafts.add(
        EnemyTeamScanDraft(
          side: side,
          playerName: playerName,
          name: name,
          formation: formation,
          units: draftUnits,
        ),
      );
      metas.add(
        MetaTeam(
          name: name,
          category: 'PVP',
          formation: formation,
          units: units,
        ),
      );
    }

    if (drafts.isEmpty) {
      throw const AiException(
        AiErrorCode.badResponse,
        'Không nhận diện được 3 tướng trong ảnh đội hình.',
      );
    }

    final summaryText = drafts.length == 2
        ? 'Chiến báo 2 đội: ${drafts[0].name} vs ${drafts[1].name}'
        : 'Đối thủ: ${drafts.first.name}';

    return AiScanResult(
      type: ScanImageType.enemyTeam,
      summary: summaryText,
      metaTeam: metas.first,
      enemyDraft: drafts.first,
      enemyDrafts: drafts,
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
Đọc ảnh chụp màn hình chi tiết TƯỚNG hoặc CHIẾN PHÁP trong game Tam Quốc: Mưu Định Thiên Hạ (tiếng Việt).

QUY TẮC CỰC KỲ QUAN TRỌNG:
1. KHÔNG ĐƯỢC BỎ TRỐNG trường "description"! Bắt buộc đọc NGUYÊN VĂN, ĐẦY ĐỦ toàn bộ đoạn mô tả hiệu ứng chiến pháp (hoặc chiến pháp gốc của tướng) hiển thị trong khung chi tiết của ảnh.
2. Giữ nguyên tất cả con số phần trăm (%), số mục tiêu, số hiệp duy trì và tên hiệu ứng (vd: Chống Cự, Hỏa Công, Lũ Lụt, Bão Tố, Hỗn Loạn, Kinh Sợ, Tước Vũ Khí, Hết Kế, Cạn Lương, Suy Yếu, Liên Kích, Hội Tâm, Kỳ Mưu, Chiêu Hàng...).
3. Nếu trong ảnh có cả chỉ số Lv1 và Lv10 (hoặc số màu xanh lá biểu thị Lv10) thì ghi rõ dạng "Lv1→Lv10" (vd "110%→220% ST Mưu Lược") hoặc ưu tiên số Lv10.
4. Trường "rate": đọc đúng tỷ lệ phát động ở góc/dòng đầu (vd "40%", "27.5%→50%", "100%" nếu là Bị Động hoặc Chỉ Huy).

Trả về JSON:
- kind: "general" hoặc "tactic"
- name: tên tiếng Việt chuẩn (ghép đủ nếu tên bị xuống dòng)
- faction: Ngô/Ngụy/Thục/Quần (nếu là tướng, để trống nếu là chiến pháp)
- troopType: Thuẫn/Thương/Kỵ/Cung (nếu là tướng, để trống nếu là chiến pháp)
- level: cấp tướng (số nguyên, mặc định 50)
- rarity: Cam/Tím/Địch (nếu là chiến pháp)
- type: Chủ Động/Chỉ Huy/Bị Động/Truy Kích (nếu là chiến pháp)
- category: Binh Đao/Mưu Lược/Trị Liệu/Phòng Thủ/Hỗ Trợ/Văn Võ
- rate: tỷ lệ kích hoạt (vd "50%", "100%")
- description: NGUYÊN VĂN ĐẦY ĐỦ mô tả hiệu ứng chiến pháp (hoặc chiến pháp gốc của tướng) đọc từ ảnh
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
      'required': ['kind', 'name', 'type', 'category', 'rate', 'description'],
    };
    final json = await _client.generateJson(
      prompt,
      schema,
      imageBytes: bytes,
      mimeType: mimeType,
    );
    final kind = readString(json, 'kind', fallback: 'tactic').toLowerCase();
    final rawName = readString(json, 'name').trim();
    if (rawName.isEmpty) {
      throw const AiException(
          AiErrorCode.badResponse, 'Không nhận diện được tên từ ảnh.');
    }
    final desc = readString(json, 'description').trim();
    if (kind == 'general') {
      final matchedGen = matchKnownName(rawName, kKnownGeneralDictionary);
      final g = General(
        name: matchedGen.matched,
        faction: readString(json, 'faction', fallback: 'Quần'),
        troopType: readString(json, 'troopType', fallback: 'Thương'),
        level: readInt(json, 'level', fallback: 50),
        signatureDesc: desc,
      );
      return AiScanResult(
        type: ScanImageType.generalOrTactic,
        summary:
            'Tướng ${g.name} (${g.faction} · ${g.troopType} · Lv${g.level})',
        general: g,
      );
    }
    final matchedTactic = matchKnownName(rawName, kKnownTacticDictionary);
    final t = Tactic(
      name: matchedTactic.matched,
      rarity: readString(json, 'rarity', fallback: 'Cam'),
      type: readString(json, 'type', fallback: 'Chủ Động'),
      category: readString(json, 'category', fallback: 'Binh Đao'),
      rate: readString(json, 'rate', fallback: '50%'),
      effect: desc,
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
