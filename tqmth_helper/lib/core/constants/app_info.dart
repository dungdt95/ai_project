const String kAppName = 'Trợ Lý TQMĐTH';
const String kAppVersion = '1.2.0';
const String kDefaultAccount = 'zDiệpMẫn';
const String kUpdateAppId = 'tqmth_helper';
const String kUpdateManifestUrl =
    'https://raw.githubusercontent.com/dungdt95/ai_project_releases/main/manifest.json';
const String kDefaultSyncUrl =
    'https://raw.githubusercontent.com/dungdt95/ai_project_releases/main/tqmth_sync.json';

const List<String> kFactions = ['Ngô', 'Ngụy', 'Thục', 'Quần'];
const List<String> kTroopTypes = ['Thuẫn', 'Thương', 'Kỵ', 'Cung'];
const List<String> kStatFocusOptions = [
  'vo',
  'tri',
  'thong',
  'cd',
  'vo_thong',
  'vo_cd',
];

String statFocusLabel(String focus) {
  switch (focus) {
    case 'vo':
      return 'Full Võ Lực';
    case 'tri':
      return 'Full Trí Lực';
    case 'thong':
      return 'Full Thống Lĩnh';
    case 'cd':
      return 'Chủ Động / Võ';
    case 'vo_thong':
      return '50% Võ / 50% Thống';
    case 'vo_cd':
      return 'Võ + Đủ Chủ Động';
    default:
      return focus;
  }
}
