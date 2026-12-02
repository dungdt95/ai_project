/// Cấu hình ngôn ngữ học của bé: mã TTS, tốc độ đọc, cờ, và TOÀN BỘ câu Momo nói/hiển thị trong Khu của bé.
/// Thêm ngôn ngữ mới (zh, ko, fr...) = thêm một [LanguageConfig] vào [kSupportedLanguages];
/// widget KHÔNG được rẽ nhánh theo mã ngôn ngữ (rule R3).
library;

import 'dart:ui' show Locale;

/// Các câu của Momo. Mẫu có chỗ trống `{word}` được điền bằng [fill]; `{n}` bằng [introCountdown].
class LanguagePrompts {
  const LanguagePrompts({
    required this.instructionDir,
    // Warm-up
    required this.warmupTitle,
    required this.warmupSpeech,
    required this.warmupSpeechVi,
    required this.readyButton,
    // Tap & Find
    required this.tapFindSpeech,
    required this.tapFindLabel,
    required this.tapFindCorrect,
    required this.tryAgainSpeech,
    // Memory Match
    required this.memoryTitle,
    required this.memoryMatch,
    // Drag & Drop
    required this.dragSpeech,
    required this.dragTitle,
    required this.dragCorrect,
    required this.dragWrong,
    required this.dropHere,
    // Repeat & Record
    required this.repeatSpeech,
    required this.repeatTitle,
    required this.cantHearSpeech,
    required this.goodTrySpeech,
    required this.awesomeSpeech,
    required this.listenHint,
    required this.tapToSpeakHint,
    required this.tryAgainTapToSpeakHint,
    required this.listeningHint,
    required this.thatsYouHint,
    // Simon Says
    required this.simonTitle,
    required this.simonDone,
    // Celebrate
    required this.celebrateTitle,
    required this.celebrateSpeech,
    required this.celebrateSpeechVi,
    required this.finishButton,
    required this.stickerLabel,
    // Balloon Pop
    required this.balloonSpeech,
    required this.balloonLabel,
    required this.balloonCorrect,
    required this.balloonFind,
    // Feed Momo
    required this.feedSpeech,
    required this.feedCorrect,
    // Ôn tập
    required this.reviewButton,
    required this.reviewCelebrateTitle,
    required this.reviewCelebrateSpeech,
    required this.reviewCelebrateSpeechVi,
    required this.quitReviewTitle,
    required this.quitLessonTitle,
    required this.quitBody,
    required this.yes,
    required this.no,
    // Bài học / bản đồ / bài hát
    required this.nextStep,
    required this.singSongButton,
    required this.wordListButton,
    required this.playAllButton,
    required this.stopButton,
    required this.wordListEmpty,
    required this.timeWarning,
    required this.songNotFound,
    required this.replayButton,
    required this.introCountdownTemplate,
    required this.emptyMapTitle,
    required this.emptyMapBody,
    // Momo đi ngủ
    required this.sleepTitle,
    required this.sleepBody,
    required this.sleepSpeech,
    required this.sleepSpeechVi,
  });

  /// Thư mục file audio hướng dẫn (đã gồm ngôn ngữ), ví dụ `audio/instructions/ja`.
  final String instructionDir;

  final String warmupTitle;
  final String warmupSpeech;
  final String warmupSpeechVi;
  final String readyButton;

  final String tapFindSpeech; // {word}
  final String tapFindLabel; // {word}
  final String tapFindCorrect; // {word}
  final String tryAgainSpeech;

  final String memoryTitle;
  final String memoryMatch; // {word}

  final String dragSpeech; // {word}
  final String dragTitle; // {word}
  final String dragCorrect; // {word}
  final String dragWrong;
  final String dropHere;

  final String repeatSpeech; // {word}
  final String repeatTitle; // {word}
  final String cantHearSpeech;
  final String goodTrySpeech;
  final String awesomeSpeech;
  final String listenHint;
  final String tapToSpeakHint;
  final String tryAgainTapToSpeakHint;
  final String listeningHint;
  final String thatsYouHint;

  final String simonTitle;
  final String simonDone;

  final String celebrateTitle;
  final String celebrateSpeech;
  final String celebrateSpeechVi;
  final String finishButton;
  final String stickerLabel;

  final String balloonSpeech; // {word}
  final String balloonLabel; // {word}
  final String balloonCorrect; // {word}
  final String balloonFind; // {word}

  final String feedSpeech; // {word}
  final String feedCorrect; // {word}

  final String reviewButton;
  final String reviewCelebrateTitle;
  final String reviewCelebrateSpeech;
  final String reviewCelebrateSpeechVi;
  final String quitReviewTitle;
  final String quitLessonTitle;
  final String quitBody;
  final String yes;
  final String no;

  final String nextStep;
  final String singSongButton;
  final String wordListButton;
  final String playAllButton;
  final String stopButton;
  final String wordListEmpty;
  final String timeWarning;
  final String songNotFound;
  final String replayButton;
  final String introCountdownTemplate; // {n}
  final String emptyMapTitle;
  final String emptyMapBody;

  final String sleepTitle;
  final String sleepBody;
  final String sleepSpeech;
  final String sleepSpeechVi;

  /// Điền `{word}` vào mẫu câu.
  String fill(String template, String word) => template.replaceAll('{word}', word);

  /// Đường dẫn file hướng dẫn: `<instructionDir>/<file>`.
  String instructionPath(String file) => '$instructionDir/$file';

  String introCountdown(int seconds) => introCountdownTemplate.replaceAll('{n}', '$seconds');
}

class LanguageConfig {
  const LanguageConfig({
    required this.code,
    required this.ttsLocale,
    required this.nameVi,
    required this.nativeName,
    required this.flag,
    required this.ttsRate,
    required this.showReading,
    required this.prompts,
    required this.locale,
  });

  /// ISO 639-1: 'en', 'ja', ...
  final String code;

  /// BCP-47 cho TTS: 'en-US', 'ja-JP', ...
  final String ttsLocale;
  final String nameVi;
  final String nativeName;
  final String flag;

  /// Tốc độ đọc TTS cho trẻ 4 tuổi (0.40 - 0.45).
  final double ttsRate;

  /// Có hiện dòng phiên âm (Romaji/Pinyin...) dưới chữ không.
  final bool showReading;
  final LanguagePrompts prompts;

  /// Locale dùng khi VẼ chữ của ngôn ngữ học (để Kanji không bị vẽ theo glyph tiếng Trung).
  final Locale locale;

  /// Tên tiếng Việt viết thường chữ đầu để chèn giữa câu: "tiếng Anh", "tiếng Nhật".
  String get nameViInline => nameVi.isEmpty ? nameVi : nameVi[0].toLowerCase() + nameVi.substring(1);
}

/// Tiếng Anh: chuỗi giống hệt từng ký tự so với bản cũ (rule L3).
const LanguageConfig kEnglish = LanguageConfig(
  code: 'en',
  ttsLocale: 'en-US',
  nameVi: 'Tiếng Anh',
  nativeName: 'English',
  flag: '🇬🇧',
  ttsRate: 0.4,
  showReading: false,
  locale: Locale('en'),
  prompts: LanguagePrompts(
    instructionDir: 'audio/instructions',
    warmupTitle: 'Hello! Are you ready?',
    warmupSpeech: "Hello! Are you ready? Let's start!",
    warmupSpeechVi: 'Xin chào! Con đã sẵn sàng chưa?',
    readyButton: "I'm Ready!",
    tapFindSpeech: 'Where is {word}?',
    tapFindLabel: 'Find: {word}',
    tapFindCorrect: "Good job! That's {word}!",
    tryAgainSpeech: 'Oops! Try again!',
    memoryTitle: 'Find the matching pairs!',
    memoryMatch: 'Match! {word}!',
    dragSpeech: 'Put {word} into the magic box!',
    dragTitle: 'Drag {word} into the box!',
    dragCorrect: "Yes! That's {word}!",
    dragWrong: 'Not that one! Try again!',
    dropHere: 'Drop Here',
    repeatSpeech: 'Say: {word}!',
    repeatTitle: 'Say it loud: {word}!',
    cantHearSpeech: "I can't hear you! Let's try again!",
    goodTrySpeech: "Good try! Let's keep going!",
    awesomeSpeech: 'Awesome! You sound great!',
    listenHint: 'Listen...',
    tapToSpeakHint: 'Tap to Speak',
    tryAgainTapToSpeakHint: 'Try again! Tap to Speak',
    listeningHint: 'Listening...',
    thatsYouHint: "That's you!",
    simonTitle: "Let's move together!",
    simonDone: 'I did it!',
    celebrateTitle: 'You are amazing!',
    celebrateSpeech: 'Hooray! You finished the lesson! Good job!',
    celebrateSpeechVi: 'Bé giỏi quá! Chúc mừng con!',
    finishButton: 'Finish!',
    stickerLabel: 'Sticker',
    balloonSpeech: 'Pop {word}!',
    balloonLabel: 'Pop: {word}',
    balloonCorrect: "Pop! Good job! That's {word}!",
    balloonFind: 'Find {word}!',
    feedSpeech: 'Give me... {word}!',
    feedCorrect: 'Yummy! Thank you! {word}!',
    reviewButton: 'Review',
    reviewCelebrateTitle: 'You are a Review Super Star!',
    reviewCelebrateSpeech: 'Hooray! You are a Review Super Star!',
    reviewCelebrateSpeechVi: 'Bé là siêu sao ôn tập!',
    quitReviewTitle: 'Quit review?',
    quitLessonTitle: 'Quit lesson?',
    quitBody: 'Do you want to go back to the map?',
    yes: 'Yes',
    no: 'No',
    nextStep: 'Next Step',
    singSongButton: 'Sing Song',
    wordListButton: 'Words',
    playAllButton: 'Play all',
    stopButton: 'Stop',
    wordListEmpty: 'No words here yet!',
    timeWarning: '2 minutes left!',
    songNotFound: 'Song not found',
    replayButton: 'Replay',
    introCountdownTemplate: 'Music Intro... Ready to sing in {n}s! 🎵',
    emptyMapTitle: 'No islands here yet!',
    emptyMapBody: 'Ask Mommy or Daddy to add some fun topics.',
    sleepTitle: 'Momo is Sleepy!',
    sleepBody: 'Great job today! Time to rest your eyes and play outside with Mommy and Daddy.\nSee you tomorrow! 👋',
    sleepSpeech: "Yawn! I'm sleepy now. Time to rest your eyes and play outside! Bye-bye! See you tomorrow!",
    sleepSpeechVi: 'Bạn Momo buồn ngủ rồi. Mình cất máy và ra ngoài chơi cùng bố mẹ nhé! Hẹn gặp bé ngày mai!',
  ),
);

/// Tiếng Nhật: câu ngắn, Hiragana (Katakana cho từ mượn), giọng thân thiện cho trẻ 4 tuổi.
/// Chưa có file mp3 hướng dẫn trong `audio/instructions/ja` → AudioService tự đọc bằng TTS ja-JP.
const LanguageConfig kJapanese = LanguageConfig(
  code: 'ja',
  ttsLocale: 'ja-JP',
  nameVi: 'Tiếng Nhật',
  nativeName: 'にほんご',
  flag: '🇯🇵',
  ttsRate: 0.4,
  showReading: true,
  locale: Locale('ja'),
  prompts: LanguagePrompts(
    instructionDir: 'audio/instructions/ja',
    warmupTitle: 'こんにちは！じゅんびは いい？',
    warmupSpeech: 'こんにちは！じゅんびは いい？はじめよう！',
    warmupSpeechVi: 'Xin chào! Con đã sẵn sàng chưa?',
    readyButton: 'いくよ！',
    tapFindSpeech: '{word}は どこかな？',
    tapFindLabel: 'さがそう：{word}',
    tapFindCorrect: 'やったね！{word}だよ！',
    tryAgainSpeech: 'おしい！もういちど！',
    memoryTitle: 'おなじ カードを みつけよう！',
    memoryMatch: 'そうだね！{word}！',
    dragSpeech: '{word}を まほうの はこに いれてね！',
    dragTitle: '{word}を はこに いれてね！',
    dragCorrect: 'そうだよ！{word}だね！',
    dragWrong: 'ちがうよ！もういちど！',
    dropHere: 'ここに いれてね',
    repeatSpeech: 'いってみよう：{word}！',
    repeatTitle: 'おおきな こえで：{word}！',
    cantHearSpeech: 'きこえないよ！もういちど やってみよう！',
    goodTrySpeech: 'よく がんばったね！つぎへ いこう！',
    awesomeSpeech: 'すごい！じょうずだね！',
    listenHint: 'きいてね...',
    tapToSpeakHint: 'おして はなそう',
    tryAgainTapToSpeakHint: 'もういちど！おして はなそう',
    listeningHint: 'きいているよ...',
    thatsYouHint: 'きみの こえだよ！',
    simonTitle: 'いっしょに うごこう！',
    simonDone: 'できたよ！',
    celebrateTitle: 'すごいね！やったー！',
    celebrateSpeech: 'やったー！レッスンが おわったよ！よくできました！',
    celebrateSpeechVi: 'Bé giỏi quá! Chúc mừng con!',
    finishButton: 'おしまい！',
    stickerLabel: 'シール',
    balloonSpeech: '{word}を わってね！',
    balloonLabel: 'わろう：{word}',
    balloonCorrect: 'ぽん！すごい！{word}だね！',
    balloonFind: '{word}を さがしてね！',
    feedSpeech: '{word}を ちょうだい！',
    feedCorrect: 'おいしい！ありがとう！{word}！',
    reviewButton: 'ふくしゅう',
    reviewCelebrateTitle: 'ふくしゅう スーパースター！',
    reviewCelebrateSpeech: 'やったー！ふくしゅう スーパースターだよ！',
    reviewCelebrateSpeechVi: 'Bé là siêu sao ôn tập!',
    quitReviewTitle: 'ふくしゅうを やめる？',
    quitLessonTitle: 'レッスンを やめる？',
    quitBody: 'ちずに もどる？',
    yes: 'うん',
    no: 'ううん',
    nextStep: 'つぎへ',
    singSongButton: 'うたおう',
    wordListButton: 'ことば',
    playAllButton: 'ぜんぶ きく',
    stopButton: 'とめる',
    wordListEmpty: 'まだ ことばが ないよ',
    timeWarning: 'あと 2ふん！',
    songNotFound: 'うたが みつからないよ',
    replayButton: 'もういちど',
    introCountdownTemplate: 'まえそう... {n}びょうで うたうよ！🎵',
    emptyMapTitle: 'まだ しまが ないよ！',
    emptyMapBody: 'パパか ママに おねがいしてね。',
    sleepTitle: 'モモは ねむいよ！',
    sleepBody: 'きょうも よく がんばったね！パパと ママと そとで あそぼう。\nまた あしたね！👋',
    sleepSpeech: 'ふわあ。モモは ねむいな。おめめを やすめて、そとで あそぼうね。ばいばい！また あした！',
    sleepSpeechVi: 'Bạn Momo buồn ngủ rồi. Mình cất máy và ra ngoài chơi cùng bố mẹ nhé! Hẹn gặp bé ngày mai!',
  ),
);

/// Ngôn ngữ app hỗ trợ (thứ tự = thứ tự hiện trong giao diện).
const List<LanguageConfig> kSupportedLanguages = [kEnglish, kJapanese];

class LanguageRegistry {
  const LanguageRegistry._();

  /// Mã lạ / null / không hỗ trợ → tiếng Anh (không bao giờ ném lỗi).
  static LanguageConfig of(String? code) {
    for (final l in kSupportedLanguages) {
      if (l.code == code) return l;
    }
    return kEnglish;
  }

  static bool isSupported(String? code) => kSupportedLanguages.any((l) => l.code == code);

  static List<String> get codes => [for (final l in kSupportedLanguages) l.code];

  /// Suy ngôn ngữ từ tiền tố `<code>_` của tên file/ID gói; không khớp ngôn ngữ nào ≠ en → 'en'.
  static String inferFromName(String name) {
    for (final l in kSupportedLanguages) {
      if (l.code != kEnglish.code && name.startsWith('${l.code}_')) return l.code;
    }
    return kEnglish.code;
  }
}
