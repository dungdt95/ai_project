import '../../core/utils/json_helpers.dart';

class BattleReport {
  final int? id;
  final String date;
  final String myTeam;
  final String enemyTeam;
  final String enemyPlayer;
  final String result; // 'win' | 'draw' | 'loss'
  final int myTroopsLeft;
  final int enemyTroopsLeft;
  final int merit;
  final String lesson;

  const BattleReport({
    this.id,
    required this.date,
    required this.myTeam,
    required this.enemyTeam,
    this.enemyPlayer = '',
    this.result = 'win',
    this.myTroopsLeft = 0,
    this.enemyTroopsLeft = 0,
    this.merit = 0,
    this.lesson = '',
  });

  factory BattleReport.fromJson(Map<String, dynamic> json) {
    return BattleReport(
      id: json['id'] is int ? json['id'] as int : null,
      date: readString(json, 'date', fallback: '2026-12-27'),
      myTeam: readString(json, 'myTeam',
          fallback: readString(json, 'my_team', fallback: 'Đội 1')),
      enemyTeam: readString(json, 'enemyTeam',
          fallback: readString(json, 'enemy_team', fallback: 'Đội địch')),
      enemyPlayer: readString(json, 'enemyPlayer',
          fallback: readString(json, 'enemy_player')),
      result: readString(json, 'result', fallback: 'win'),
      myTroopsLeft: readInt(json, 'myTroopsLeft',
          fallback: readInt(json, 'my_troops_left')),
      enemyTroopsLeft: readInt(json, 'enemyTroopsLeft',
          fallback: readInt(json, 'enemy_troops_left')),
      merit: readInt(json, 'merit'),
      lesson: readString(json, 'lesson'),
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'my_team': myTeam,
        'enemy_team': enemyTeam,
        'enemy_player': enemyPlayer,
        'result': result,
        'my_troops_left': myTroopsLeft,
        'enemy_troops_left': enemyTroopsLeft,
        'merit': merit,
        'lesson': lesson,
      };

  Map<String, dynamic> toJson() => {
        'date': date,
        'myTeam': myTeam,
        'enemyTeam': enemyTeam,
        'enemyPlayer': enemyPlayer,
        'result': result,
        'myTroopsLeft': myTroopsLeft,
        'enemyTroopsLeft': enemyTroopsLeft,
        'merit': merit,
        'lesson': lesson,
      };
}
