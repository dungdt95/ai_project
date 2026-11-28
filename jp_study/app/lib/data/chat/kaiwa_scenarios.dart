import 'chat_context_ref.dart';

/// Kịch bản Kaiwa nhập vai (kế hoạch M13.2). Dữ liệu tĩnh trong code; chữ Nhật dùng ruby `{漢字|かな}`
/// (chỉ đặt trên chữ Hán). Cấp N5/N4 quyết định từ vựng và ngữ pháp bot được dùng.
class KaiwaScenario {
  const KaiwaScenario({
    required this.id,
    required this.titleVi,
    required this.level,
    required this.botRoleVi,
    required this.botName,
    required this.goalVi,
    required this.suggestions,
    required this.opening,
  });

  final String id, titleVi, level;

  /// Mô tả vai của bot bằng tiếng Việt và tên nhân vật (có ruby).
  final String botRoleVi, botName;
  final String goalVi;

  /// 3 mẫu câu gợi ý người học có thể nói (tiếng Nhật, có ruby).
  final List<String> suggestions;

  /// Câu bot nói đầu tiên (có ruby). Hiện như tin của bot, đồng thời được đưa vào system prompt.
  final String opening;
}

const kaiwaScenarios = <KaiwaScenario>[
  KaiwaScenario(
    id: 'restaurant',
    titleVi: 'Gọi món ở quán ăn',
    level: 'N5',
    botRoleVi: 'Nhân viên quán ăn',
    botName: '{山田|やまだ}さん',
    goalVi: 'Gọi 1–2 món và đồ uống, hỏi giá tiền.',
    suggestions: ['ラーメンを{一|ひと}つください。', '{水|みず}もお{願|ねが}いします。', 'すみません、いくらですか。'],
    opening: 'いらっしゃいませ。{何名様|なんめいさま}ですか。',
  ),
  KaiwaScenario(
    id: 'konbini',
    titleVi: 'Mua đồ ở cửa hàng tiện lợi',
    level: 'N5',
    botRoleVi: 'Nhân viên thu ngân cửa hàng tiện lợi',
    botName: '{佐藤|さとう}さん',
    goalVi: 'Thanh toán ở quầy, trả lời có cần túi không, hỏi vị trí món đồ.',
    suggestions: ['これをください。', '{千円|せんえん}でお{願|ねが}いします。', 'おにぎりはどこにありますか。'],
    opening: 'いらっしゃいませ。{全部|ぜんぶ}で{三百円|さんびゃくえん}です。',
  ),
  KaiwaScenario(
    id: 'station',
    titleVi: 'Hỏi đường ở nhà ga',
    level: 'N5',
    botRoleVi: 'Nhân viên nhà ga',
    botName: '{鈴木|すずき}さん',
    goalVi: 'Hỏi nhà vệ sinh, lối ra hoặc cách đi tới một ga, rồi hiểu chỉ dẫn phải/trái/thẳng.',
    suggestions: ['すみません、トイレはどこですか。', '{駅|えき}の{出口|でぐち}はどこですか。', '{東京駅|とうきょうえき}へはどう{行|い}きますか。'],
    opening: 'こんにちは。どうしましたか。',
  ),
  KaiwaScenario(
    id: 'self_intro',
    titleVi: 'Giới thiệu bản thân',
    level: 'N5',
    botRoleVi: 'Một bạn người Nhật mới quen trong lớp học',
    botName: '{田中|たなか}さん',
    goalVi: 'Chào hỏi, nói tên, quê quán, nghề nghiệp hoặc sở thích.',
    suggestions: ['はじめまして。ベトナムから{来|き}ました。', '{私|わたし}は{学生|がくせい}です。', '{音楽|おんがく}が{好|す}きです。どうぞよろしくお{願|ねが}いします。'],
    opening: 'はじめまして。{田中|たなか}です。お{名前|なまえ}は？',
  ),
  KaiwaScenario(
    id: 'weekend',
    titleVi: 'Hẹn bạn đi chơi cuối tuần',
    level: 'N5',
    botRoleVi: 'Một người bạn Nhật',
    botName: '{山本|やまもと}さん',
    goalVi: 'Rủ bạn đi xem phim, hẹn giờ và địa điểm gặp nhau.',
    suggestions: ['{日曜日|にちようび}はひまです。', 'いっしょに{映画|えいが}を{見|み}ませんか。', '{何時|なんじ}にどこで{会|あ}いましょうか。'],
    opening: 'こんにちは。{日曜日|にちようび}はひまですか。',
  ),
  KaiwaScenario(
    id: 'doctor',
    titleVi: 'Đi khám bệnh',
    level: 'N4',
    botRoleVi: 'Bác sĩ phòng khám',
    botName: '{高橋|たかはし}{先生|せんせい}',
    goalVi: 'Nói triệu chứng (đau đầu, sốt), bị từ khi nào, hỏi cách uống thuốc.',
    suggestions: ['{昨日|きのう}から{頭|あたま}が{痛|いた}いです。', '{熱|ねつ}があって、のども{痛|いた}いです。', '{薬|くすり}は{一日|いちにち}に{何回|なんかい}{飲|の}みますか。'],
    opening: 'こんにちは。{今日|きょう}はどうしましたか。',
  ),
  KaiwaScenario(
    id: 'leave_request',
    titleVi: 'Xin nghỉ phép ở công ty',
    level: 'N4',
    botRoleVi: 'Cấp trên ở công ty',
    botName: '{木村|きむら}さん',
    goalVi: 'Xin nghỉ một ngày: nói ngày nghỉ, lý do, xin lỗi vì làm phiền và cảm ơn.',
    suggestions: [
      'すみません、{来週|らいしゅう}の{月曜日|げつようび}、{休|やす}ませていただけませんか。',
      '{熱|ねつ}があるので、{病院|びょういん}へ{行|い}きたいです。',
      '{忙|いそが}しいときにすみません。',
    ],
    opening: 'はい、どうしましたか。',
  ),
  KaiwaScenario(
    id: 'phone_booking',
    titleVi: 'Gọi điện đặt bàn',
    level: 'N4',
    botRoleVi: 'Nhân viên nhà hàng nghe điện thoại',
    botName: '{中村|なかむら}さん',
    goalVi: 'Đặt bàn qua điện thoại: ngày giờ, số người, chỗ ngồi mong muốn.',
    suggestions: [
      '{予約|よやく}をお{願|ねが}いしたいんですが。',
      '{明日|あした}の{夜|よる}{七時|しちじ}に、{四人|よにん}でお{願|ねが}いします。',
      '{窓|まど}の{近|ちか}くの{席|せき}はありますか。',
    ],
    opening: 'はい、レストランさくらです。',
  ),
];

KaiwaScenario? kaiwaScenarioById(String? id) {
  for (final s in kaiwaScenarios) {
    if (s.id == id) return s;
  }
  return null;
}

/// Kịch bản của một phiên Kaiwa từ `chat_sessions.context_uid` (`kaiwa:<id>`); `null` nếu không phải/không có.
KaiwaScenario? kaiwaScenarioFor(String? contextUid) {
  final r = ChatContextRef.parse(contextUid);
  return r != null && r.kind == ChatContextRef.kaiwaKind ? kaiwaScenarioById(r.uid) : null;
}
