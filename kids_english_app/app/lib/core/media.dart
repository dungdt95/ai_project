import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';

import '../data/languages.dart';

/// Lớp mỏng bọc bộ đọc TTS để logic đổi locale test được bằng bản giả.
abstract class TtsEngine {
  /// Cấu hình một lần (iOS: category playback để không bị tắt tiếng khi gạt công tắc im lặng).
  Future<void> prepare();
  Future<void> setLanguage(String locale);
  Future<void> setSpeechRate(double rate);
  Future<void> setPitch(double pitch);
  Future<void> awaitSpeakCompletion(bool value);
  Future<void> speak(String text);
  Future<void> stop();
}

class FlutterTtsEngine implements TtsEngine {
  final FlutterTts _tts = FlutterTts();
  bool _iosTtsConfigured = false;

  /// iOS: mặc định TTS bị tắt tiếng khi gạt công tắc im lặng → đặt category playback (như just_audio)
  /// (không kèm option: defaultToSpeaker chỉ hợp lệ với playAndRecord). Chỉ làm một lần; Android không bị ảnh hưởng.
  Future<void> _configureIosTts() async {
    if (_iosTtsConfigured || !Platform.isIOS) return;
    _iosTtsConfigured = true;
    try {
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        const [],
        IosTextToSpeechAudioMode.defaultMode,
      );
    } catch (_) {}
  }

  @override
  Future<void> prepare() => _configureIosTts();
  @override
  Future<void> setLanguage(String locale) => _tts.setLanguage(locale);
  @override
  Future<void> setSpeechRate(double rate) => _tts.setSpeechRate(rate);
  @override
  Future<void> setPitch(double pitch) => _tts.setPitch(pitch);
  @override
  Future<void> awaitSpeakCompletion(bool value) => _tts.awaitSpeakCompletion(value);
  @override
  Future<void> speak(String text) => _tts.speak(text);
  @override
  Future<void> stop() => _tts.stop();
}

/// Đọc bằng TTS theo ngôn ngữ đang học; chỉ đặt lại locale khi khác locale đang đặt.
/// Đọc gợi ý tiếng Việt (vi-VN) xong thì lần đọc kế tiếp tự đặt lại locale của ngôn ngữ học.
class TtsSpeaker {
  TtsSpeaker(this._engine, this._languageCode);

  final TtsEngine _engine;
  final String Function() _languageCode;
  String? _activeLocale;

  /// Locale đang đặt trên bộ đọc (null = chưa đặt / buộc đặt lại).
  String? get activeLocale => _activeLocale;

  Future<void> _ensure(String locale, {required double rate, required double pitch}) async {
    if (_activeLocale == locale) return;
    _activeLocale = null; // lỗi giữa chừng → lần sau đặt lại từ đầu
    await _engine.prepare();
    await _engine.setLanguage(locale);
    await _engine.setSpeechRate(rate);
    await _engine.setPitch(pitch);
    await _engine.awaitSpeakCompletion(true);
    _activeLocale = locale;
  }

  /// Đọc bằng ngôn ngữ đang học.
  Future<void> speak(String text) async {
    final cfg = LanguageRegistry.of(_languageCode());
    await _ensure(cfg.ttsLocale, rate: cfg.ttsRate, pitch: 1.1);
    await _engine.speak(text);
  }

  /// Đọc gợi ý tiếng Việt (vi-VN).
  Future<void> speakVietnamese(String text) async {
    await _ensure('vi-VN', rate: 0.4, pitch: 1.0);
    await _engine.speak(text);
  }

  Future<void> stop() => _engine.stop();
}

/// Phát giọng đọc: ưu tiên file thật (asset hoặc file trong gói chủ đề),
/// thiếu file thì tự động đọc bằng TTS theo ngôn ngữ đang học (en-US, ja-JP...) để không chặn việc dev.
class AudioService {
  AudioService({required bool Function() viHintsEnabled, String Function()? activeLanguageCode, TtsEngine? tts})
    : _viEnabled = viHintsEnabled,
      _speaker = TtsSpeaker(tts ?? FlutterTtsEngine(), activeLanguageCode ?? (() => kEnglish.code));

  final bool Function() _viEnabled;
  final AudioPlayer _voice = AudioPlayer();
  final TtsSpeaker _speaker;

  /// Luồng cập nhật thời gian phát hiện tại cho màn hình Karaoke.
  Stream<Duration> get positionStream => _voice.positionStream;

  /// Trạng thái phát của AudioPlayer.
  Stream<PlayerState> get playerStateStream => _voice.playerStateStream;

  /// Độ dài bài hát hiện tại.
  Duration? get duration => _voice.duration;

  /// Tăng mỗi khi có lần phát mới hoặc stop(): lần phát nối tiếp (đọc nghĩa tiếng Việt) cũ thấy lệch số thì bỏ.
  int _seq = 0;

  Future<void> stop() async {
    _seq++;
    await _voice.stop();
    await _speaker.stop();
  }

  /// Phát một đoạn giọng của ngôn ngữ đang học. [path] tương đối so với assets/ (hoặc [baseDir] của gói).
  Future<void> play(String? path, String fallbackText, {String? baseDir}) async {
    await stop();
    if (path != null && path.isNotEmpty) {
      try {
        if (baseDir != null) {
          final f = File('$baseDir/$path');
          if (await f.exists()) {
            print('>>> [AudioService] Playing FILE: ${f.path}');
            await _voice.setFilePath(f.path);
          } else {
            await rootBundle.load('assets/$path');
            await _voice.setAsset('assets/$path');
          }
        } else {
          print('>>> [AudioService] Loading ASSET: assets/$path');
          await rootBundle.load('assets/$path'); // ném lỗi nếu thiếu
          await _voice.setAsset('assets/$path');
        }
        print('>>> [AudioService] Play STARTING: $path, duration: ${_voice.duration}');
        await _voice.play();
        print('>>> [AudioService] Play CALLED successfully for: $path');
        return;
      } catch (e, s) {
        print('>>> [AudioService] ERROR playing asset ($path): $e');
        debugPrint('[AudioService] Play asset error ($path): $e\n$s');
        // rơi xuống TTS
      }
    }
    if (fallbackText.isEmpty) return;
    try {
      print('>>> [AudioService] FALLBACK TO TTS: $fallbackText');
      await _speaker.speak(fallbackText);
    } catch (_) {}
  }

  /// Phát từ vựng: ngôn ngữ học trước (audio asset hoặc TTS theo ngôn ngữ đang học).
  /// Nếu [_viEnabled] là true và [viText] không rỗng, phát nối tiếp giọng đọc tiếng Việt bằng TTS vi-VN.
  Future<void> playWord(String? path, String enText, {String? viText, String? baseDir}) async {
    final seq = _seq + 1; // play() gọi stop() đồng bộ → _seq đúng bằng giá trị này khi lần phát của ta bắt đầu
    await play(path, enText, baseDir: baseDir);
    // Nếu trong lúc phát đã có stop()/phát từ khác chen vào thì không đọc nghĩa tiếng Việt nữa.
    if (seq != _seq) return;
    if (_viEnabled() && viText != null && viText.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (seq != _seq) return;
      await _playVi(null, viText);
    }
  }

  /// Hướng dẫn của Momo. Nếu phụ huynh bật "gợi ý tiếng Việt" thì đọc thêm bản tiếng Việt
  /// (chỉ cần truyền [viPath]/[viText]; việc bật/tắt do dịch vụ này quyết định, không rải `if` ở UI).
  Future<void> instruction(String? path, String enText, {String? viPath, String? viText}) async {
    await play(path, enText);
    if (_viEnabled() && ((viText != null && viText.isNotEmpty) || (viPath != null && viPath.isNotEmpty))) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _playVi(viPath, viText ?? '');
    }
  }

  Future<void> _playVi(String? path, String text) async {
    if (path != null && path.isNotEmpty) {
      try {
        await rootBundle.load('assets/$path');
        await _voice.setAsset('assets/$path');
        await _voice.play();
        return;
      } catch (_) {}
    }
    if (text.isEmpty) return;
    try {
      await _speaker.speakVietnamese(text);
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _voice.dispose();
    await _speaker.stop();
  }
}

/// Hiển thị ảnh từ assets hoặc gói; thiếu ảnh thì vẽ thẻ màu + chữ/emoji thay thế.
class MediaImage extends StatelessWidget {
  const MediaImage(this.path, {super.key, this.baseDir, this.label = '', this.fit = BoxFit.contain});

  final String path;
  final String? baseDir;
  final String label;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    Widget fallback(BuildContext c, Object e, StackTrace? s) => _Placeholder(label: label);
    if (path.isEmpty) return _Placeholder(label: label);
    if (baseDir != null) {
      return Image.file(
        File('$baseDir/$path'),
        fit: fit,
        errorBuilder: (c, e, s) => Image.asset('assets/$path', fit: fit, errorBuilder: fallback),
      );
    }
    return Image.asset('assets/$path', fit: fit, errorBuilder: fallback);
  }
}

const Map<String, String> wordEmojiMap = {
  // Hello & Family
  'hello': '👋',
  'goodbye': '👋',
  'boy': '👦',
  'girl': '👧',
  'mommy': '👩',
  'daddy': '👨',
  'baby': '👶',
  'friend': '🤝',
  // Colors
  'red': '🔴',
  'blue': '🔵',
  'yellow': '🟡',
  'green': '🟢',
  'orange': '🟠',
  'pink': '🌸',
  'purple': '🟣',
  'black': '⚫',
  'white': '⚪',
  'brown': '🟤',
  // Numbers
  'one': '1️⃣',
  'two': '2️⃣',
  'three': '3️⃣',
  'four': '4️⃣',
  'five': '5️⃣',
  'six': '6️⃣',
  'seven': '7️⃣',
  'eight': '8️⃣',
  'nine': '9️⃣',
  'ten': '🔟',
  // Animals
  'dog': '🐶',
  'cat': '🐱',
  'bird': '🐦',
  'fish': '🐟',
  'duck': '🦆',
  'chicken': '🐔',
  'cow': '🐮',
  'pig': '🐷',
  'horse': '🐴',
  'rabbit': '🐰',
  'mouse': '🐭',
  'sheep': '🐑',
  // My Body
  'head': '🗣️',
  'eyes': '👀',
  'ears': '👂',
  'nose': '👃',
  'mouth': '👄',
  'hair': '💇',
  'hands': '🙌',
  'fingers': '🖐️',
  'arms': '💪',
  'legs': '🦵',
  'feet': '🦶',
  'tummy': '🤰',
  // t06 My Big Family
  'family': '👨‍👩‍👧‍👦',
  'grandma': '👵',
  'grandpa': '👴',
  'brother': '👦',
  'sister': '👧',
  'uncle': '👨',
  'aunt': '👩',
  'cousin': '🧑‍🤝‍🧑',
  'home': '🏡',
  'love': '❤️',
  // t07 Zoo Animals
  'lion': '🦁',
  'tiger': '🐯',
  'elephant': '🐘',
  'monkey': '🐒',
  'bear': '🐻',
  'giraffe': '🦒',
  'zebra': '🦓',
  'hippo': '🦛',
  'crocodile': '🐊',
  'snake': '🐍',
  'panda': '🐼',
  'kangaroo': '🦘',
  // t08 Ocean & Bugs
  'shark': '🦈',
  'whale': '🐋',
  'dolphin': '🐬',
  'turtle': '🐢',
  'crab': '🦀',
  'octopus': '🐙',
  'starfish': '⭐',
  'bee': '🐝',
  'butterfly': '🦋',
  'ladybug': '🐞',
  // t09 Fun Shapes
  'circle': '⭕',
  'square': '🟦',
  'triangle': '🔺',
  'star': '⭐',
  'heart': '💖',
  'rectangle': '▬',
  'oval': '🥚',
  'diamond': '🔷',
  'rainbow': '🌈',
  'line': '➖',
  // t10 Numbers & Sizes
  'eleven': '1️⃣1️⃣',
  'twelve': '1️⃣2️⃣',
  'fifteen': '1️⃣5️⃣',
  'twenty': '2️⃣0️⃣',
  'big': '🐘',
  'small': '🐁',
  'tall': '🦒',
  'short': '🐕',
  'long': '🚆',
  'heavy': '🏋️',
  // t11 Yummy Fruits ('orange' already mapped above)
  'apple': '🍎',
  'banana': '🍌',
  'mango': '🥭',
  'watermelon': '🍉',
  'grapes': '🍇',
  'strawberry': '🍓',
  'pineapple': '🍍',
  'peach': '🍑',
  'coconut': '🥥',
  // t12 Food & Drinks
  'rice': '🍚',
  'bread': '🍞',
  'egg': '🥚',
  'soup': '🍲',
  'noodles': '🍜',
  'pizza': '🍕',
  'cake': '🍰',
  'ice cream': '🍦',
  'milk': '🥛',
  'water': '💧',
  'juice': '🧃',
  'cookie': '🍪',
  // t13 My Toys
  'ball': '⚽',
  'doll': '🪆',
  'teddy bear': '🧸',
  'toy car': '🚗',
  'blocks': '🧱',
  'kite': '🪁',
  'robot': '🤖',
  'balloon': '🎈',
  'puzzle': '🧩',
  'drum': '🥁',
  // t14 My Clothes
  'shirt': '👔',
  't-shirt': '👕',
  'pants': '👖',
  'shorts': '🩳',
  'dress': '👗',
  'skirt': '👗',
  'shoes': '👟',
  'socks': '🧦',
  'hat': '👒',
  'jacket': '🧥',
  // t15 My Cozy House
  'house': '🏠',
  'door': '🚪',
  'window': '🪟',
  'bedroom': '🛏️',
  'kitchen': '🍳',
  'bathroom': '🛁',
  'bed': '🛏️',
  'table': '🪑',
  'chair': '🪑',
  'sofa': '🛋️',
  'lamp': '💡',
  'clock': '🕰️',
  // t16 My Feelings
  'happy': '😄',
  'sad': '😢',
  'angry': '😠',
  'scared': '😨',
  'sleepy': '😴',
  'tired': '🥱',
  'hungry': '😋',
  'thirsty': '🥤',
  'surprised': '😮',
  'excited': '🤩',
  // t17 Let's Move!
  'run': '🏃',
  'jump': '🤸',
  'walk': '🚶',
  'dance': '💃',
  'sing': '🎤',
  'swim': '🏊',
  'fly': '🕊️',
  'climb': '🧗',
  'sit': '🧘',
  'stand': '🧍',
  'laugh': '😂',
  'hug': '🤗',
  // t18 Daily Routines
  'wake up': '☀️',
  'brush teeth': '🪥',
  'wash face': '💦',
  'wash hands': '🧼',
  'comb hair': '💇',
  'take a bath': '🛁',
  'eat breakfast': '🥣',
  'read a book': '📖',
  'go to bed': '🛌',
  'good night': '🌙',
  // t19 Mealtime Tools
  'spoon': '🥄',
  'fork': '🍴',
  'bowl': '🥣',
  'plate': '🍽️',
  'cup': '☕',
  'glass': '🥛',
  'bottle': '🍼',
  'napkin': '🧻',
  'chopsticks': '🥢',
  'pot': '🍲',
  // t20 Fun Opposites
  'hot': '🔥',
  'cold': '❄️',
  'fast': '🐇',
  'slow': '🐢',
  'up': '⬆️',
  'down': '⬇️',
  'open': '📂',
  'close': '📁',
  'clean': '✨',
  'dirty': '🐾',
  // t21 Beep! Vehicles
  'car': '🚗',
  'bus': '🚌',
  'bike': '🚲',
  'motorbike': '🛵',
  'train': '🚆',
  'airplane': '✈️',
  'helicopter': '🚁',
  'boat': '⛵',
  'ship': '🚢',
  'truck': '🚚',
  'fire truck': '🚒',
  'police car': '🚓',
  // t22 Weather & Nature
  'sun': '☀️',
  'moon': '🌙',
  'cloud': '☁️',
  'rain': '🌧️',
  'wind': '💨',
  'snow': '❄️',
  'tree': '🌳',
  'flower': '🌸',
  'grass': '🌿',
  'sunny': '🌞',
  'rainy': '☔',
  'windy': '🌬️',
  // t23 My Preschool
  'school': '🏫',
  'teacher': '👩‍🏫',
  'classroom': '🧑‍🏫',
  'book': '📚',
  'crayon': '🖍️',
  'pencil': '✏️',
  'paper': '📄',
  'bag': '🎒',
  'scissors': '✂️',
  'playground': '🛝',
  // t24 Cool Jobs
  'doctor': '👨‍⚕️',
  'nurse': '👩‍⚕️',
  'firefighter': '👨‍🚒',
  'police officer': '👮',
  'chef': '👨‍🍳',
  'farmer': '👨‍🌾',
  'driver': '🚌',
  'builder': '👷',
  'singer': '🧑‍🎤',
  'astronaut': '👨‍🚀',
  // t25 Party & Holidays
  'birthday': '🎂',
  'gift': '🎁',
  'candle': '🕯️',
  'party hat': '🥳',
  'crown': '👑',
  'music': '🎵',
  'fireworks': '🎆',
  'lantern': '🏮',
  'wish': '🌠',
  'celebrate': '🎉',
  // Topic island & song cover fallback emojis (t06..t25)
  'my big family': '👨‍👩‍👧‍👦',
  'zoo animals': '🦁',
  'ocean & bugs': '🐬',
  'fun shapes': '⭐',
  'numbers & sizes': '🔢',
  'yummy fruits': '🍎',
  'food & drinks': '🍱',
  'my toys': '🧸',
  'my clothes': '👕',
  'my cozy house': '🏡',
  'my feelings': '😊',
  "let's move!": '🤸',
  'daily routines': '🪥',
  'mealtime tools': '🍽️',
  'fun opposites': '🔥',
  'beep! vehicles': '🚗',
  'weather & nature': '🌈',
  'my preschool': '🏫',
  'cool jobs': '👨‍⚕️',
  'party & holidays': '🎉',
  'sticker': '🌟',
  'シール': '🌟', // nhãn sticker của tiếng Nhật (LanguagePrompts.stickerLabel)
};

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final cleanKey = label.toLowerCase().trim();
    final emoji = wordEmojiMap[cleanKey];

    final hue = (label.codeUnits.fold<int>(0, (a, b) => a + b) * 37) % 360;
    final color = HSLColor.fromAHSL(1, hue.toDouble(), 0.6, 0.88).toColor();

    return LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide.isFinite ? c.biggest.shortestSide : 120.0;
        return Center(
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(side * 0.2),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3))],
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(8),
            child: emoji != null
                ? Text(emoji, style: TextStyle(fontSize: side * 0.52))
                : FittedBox(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: side * 0.22,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF3D2C2E),
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}
