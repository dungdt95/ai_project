import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../models/app_settings.dart';
import '../config/app_config.dart';
import '../utils/formatters.dart';
import '../utils/json_utils.dart';
import 'gemini_error.dart';

/// Sự kiện phát ra từ phiên Gemini Multimodal Live WebSocket.
sealed class LiveWebSocketEvent {
  const LiveWebSocketEvent();
}

class LiveWebSocketSetupComplete extends LiveWebSocketEvent {
  const LiveWebSocketSetupComplete();
}

class LiveWebSocketTurnUpdate extends LiveWebSocketEvent {
  const LiveWebSocketTurnUpdate({
    required this.detectedLang,
    required this.targetLang,
    required this.originalText,
    this.reading,
    required this.translatedText,
    required this.turnComplete,
  });

  final String detectedLang;
  final String targetLang;
  final String originalText;
  final String? reading;
  final String translatedText;
  final bool turnComplete;
}

class LiveWebSocketErrorEvent extends LiveWebSocketEvent {
  const LiveWebSocketErrorEvent(this.message);
  final String message;
}

class LiveWebSocketClosed extends LiveWebSocketEvent {
  const LiveWebSocketClosed();
}

/// Kết quả parse 1 frame JSON nhận từ `BidiGenerateContent` server.
class LiveWebSocketServerFrame {
  const LiveWebSocketServerFrame({
    this.isSetupComplete = false,
    this.errorMessage,
    this.inputTranscription = '',
    this.outputTranscription = '',
    this.modelText = '',
    this.turnComplete = false,
  });

  final bool isSetupComplete;
  final String? errorMessage;
  final String inputTranscription;
  final String outputTranscription;
  final String modelText;
  final bool turnComplete;
}

/// Kết nối Gemini Multimodal Live API qua WebSocket (`BidiGenerateContent`) cho nghe dịch độ trễ thấp.
class GeminiLiveWebsocketService {
  GeminiLiveWebsocketService({
    WebSocketChannel Function(Uri uri)? channelFactory,
  }) : _channelFactory = channelFactory ?? WebSocketChannel.connect;

  final WebSocketChannel Function(Uri uri) _channelFactory;
  final StreamController<LiveWebSocketEvent> _eventController =
      StreamController<LiveWebSocketEvent>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _wsSub;
  Completer<void>? _setupCompleter;
  bool _isConnected = false;
  bool _disposed = false;

  // Buffer tích lũy cho 1 lượt nói đang stream từ server.
  final StringBuffer _inputBuf = StringBuffer();
  final StringBuffer _outputBuf = StringBuffer();
  final StringBuffer _modelTextBuf = StringBuffer();

  Stream<LiveWebSocketEvent> get events => _eventController.stream;
  bool get isConnected => _isConnected;

  /// Tạo payload `setup` chuẩn theo Gemini BidiGenerateContent protocol.
  static Map<String, dynamic> buildSetupMessage({
    required LanguagePair languagePair,
    required JapanesePoliteness politeness,
    required bool includeReading,
    List<String> glossary = const [],
    String modelName = AppConfig.geminiLiveModel,
  }) {
    final styleRule = politeness == JapanesePoliteness.keigo
        ? 'Khi dịch sang tiếng Nhật (`ja`), luôn dùng văn phong công sở lịch sự (Keigo / Desu-Masu).'
        : 'Khi dịch sang tiếng Nhật (`ja`), dùng văn phong thân mật tự nhiên (Casual).';

    final pairRule = switch (languagePair) {
      LanguagePair.viJa =>
        'Phiên dịch 2 chiều Việt ↔ Nhật (`vi` <-> `ja`).',
      LanguagePair.viEn =>
        'Phiên dịch 2 chiều Việt ↔ Anh (`vi` <-> `en`).',
      LanguagePair.jaEn =>
        'Phiên dịch 2 chiều Nhật ↔ Anh (`ja` <-> `en`).',
      LanguagePair.auto =>
        'Tự động nhận diện giữa Tiếng Việt (`vi`), Tiếng Nhật (`ja`), Tiếng Anh (`en`) và dịch sang Tiếng Việt (nếu người nói dùng tiếng Việt thì giữ/chuẩn hóa tiếng Việt).',
    };

    final readingRule = includeReading
        ? 'Nếu liên quan tiếng Nhật, cung cấp thêm phiên âm Hiragana/Romaji vào trường `reading`.'
        : 'Để trường `reading` rỗng.';

    final glossaryRule = glossary.isEmpty
        ? ''
        : ' Thuật ngữ / tên riêng cần giữ chính xác: ${glossary.join(', ')}.';

    final instruction = '''
Bạn là phiên dịch viên phụ đề trực tiếp siêu nhanh cho Việt - Nhật - Anh.
$pairRule
$styleRule
$readingRule$glossaryRule
Với mỗi câu nói nghe được từ audio, hãy dịch trực tiếp ngắn gọn, tự nhiên và sát nghĩa sang ngôn ngữ đích (không giải thích thừa, không chào hỏi thêm).
''';

    return {
      'setup': {
        'model': 'models/$modelName',
        'generationConfig': {
          // Model Native Audio của Gemini Live API bắt buộc dùng AUDIO;
          // chữ gốc và bản dịch được nhận qua inputAudioTranscription & outputAudioTranscription.
          'responseModalities': ['AUDIO'],
        },
        'inputAudioTranscription': <String, dynamic>{},
        'outputAudioTranscription': <String, dynamic>{},
        'systemInstruction': {
          'parts': [
            {'text': instruction.trim()},
          ],
        },
      },
    };
  }

  /// Tạo payload `realtimeInput.mediaChunks` chứa PCM 16kHz mono base64.
  static Map<String, dynamic> buildPcmMediaChunkMessage(Uint8List pcmBytes) {
    return {
      'realtimeInput': {
        'mediaChunks': [
          {
            'mimeType': 'audio/pcm;rate=${AppConfig.recordSampleRate}',
            'data': base64Encode(pcmBytes),
          },
        ],
      },
    };
  }

  /// Parse 1 frame dữ liệu trả về từ Gemini Live WebSocket.
  static LiveWebSocketServerFrame? parseServerMessage(dynamic rawFrame) {
    if (rawFrame == null) return null;
    final String textPayload;
    if (rawFrame is String) {
      textPayload = rawFrame;
    } else if (rawFrame is List<int>) {
      textPayload = utf8.decode(rawFrame, allowMalformed: true);
    } else {
      return null;
    }

    if (textPayload.trim().isEmpty) return null;

    final Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(textPayload);
      if (decoded is! Map) return null;
      json = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }

    if (json.containsKey('setupComplete')) {
      return const LiveWebSocketServerFrame(isSetupComplete: true);
    }

    if (json['error'] is Map) {
      final err = json['error'] as Map;
      return LiveWebSocketServerFrame(
        errorMessage:
            err['message']?.toString() ?? 'Lỗi từ Gemini Live WebSocket.',
      );
    }

    final sc = json['serverContent'];
    if (sc is! Map) return null;

    final inputTx = sc['inputTranscription'] is Map
        ? (sc['inputTranscription']['text']?.toString() ?? '')
        : '';
    final outputTx = sc['outputTranscription'] is Map
        ? (sc['outputTranscription']['text']?.toString() ?? '')
        : '';

    final modelTextBuf = StringBuffer();
    final modelTurn = sc['modelTurn'];
    if (modelTurn is Map && modelTurn['parts'] is List) {
      for (final part in modelTurn['parts'] as List) {
        if (part is Map &&
            part['text'] != null &&
            !JsonUtils.parseBool(part['thought'])) {
          modelTextBuf.write(part['text'].toString());
        }
      }
    }

    // Chỉ kết thúc lượt trên `turnComplete` (không reset sớm trên `generationComplete`,
    // vì các chunk `outputTranscription` cuối như dấu chấm `.` có thể đến sau `generationComplete`).
    final turnComplete = JsonUtils.parseBool(sc['turnComplete']);

    return LiveWebSocketServerFrame(
      inputTranscription: inputTx,
      outputTranscription: outputTx,
      modelText: modelTextBuf.toString(),
      turnComplete: turnComplete,
    );
  }

  Future<void> connect({
    required String apiKey,
    required LanguagePair languagePair,
    required JapanesePoliteness politeness,
    required bool includeReading,
    List<String> glossary = const [],
    List<String> models = AppConfig.geminiLiveFallbackModels,
    Duration connectTimeout = AppConfig.liveWebSocketConnectTimeout,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const GeminiApiException(
        'Vui lòng nhập Gemini API Key trong phần Cài đặt.',
      );
    }

    final candidateModels =
        models.isEmpty ? const [AppConfig.geminiLiveModel] : models;
    GeminiApiException? lastError;

    for (final modelName in candidateModels) {
      try {
        await _connectSingleModel(
          apiKey: apiKey,
          modelName: modelName,
          languagePair: languagePair,
          politeness: politeness,
          includeReading: includeReading,
          glossary: glossary,
          connectTimeout: connectTimeout,
        );
        return;
      } on GeminiApiException catch (e) {
        lastError = e;
        debugPrint('Live WebSocket thất bại với model $modelName: $e');
      }
    }

    throw lastError ??
        const GeminiApiException('Không kết nối được Gemini Live WebSocket.');
  }

  Future<void> _connectSingleModel({
    required String apiKey,
    required String modelName,
    required LanguagePair languagePair,
    required JapanesePoliteness politeness,
    required bool includeReading,
    required List<String> glossary,
    required Duration connectTimeout,
  }) async {
    await disconnect();

    final uri = Uri.parse(
      '${AppConfig.geminiLiveWebSocketBaseUrl}?key=${Uri.encodeQueryComponent(apiKey.trim())}',
    );

    final channel = _channelFactory(uri);
    _channel = channel;
    _setupCompleter = Completer<void>();
    _resetTurnBuffers();

    try {
      await channel.ready.timeout(connectTimeout);

      _wsSub = channel.stream.listen(
        _handleIncomingFrame,
        onError: (Object error) {
          if (_setupCompleter != null && !_setupCompleter!.isCompleted) {
            _setupCompleter!.completeError(
              GeminiApiException('Lỗi kết nối Live WebSocket: $error'),
            );
          }
          _isConnected = false;
          if (!_eventController.isClosed) {
            _eventController.add(
              LiveWebSocketErrorEvent('Lỗi kết nối Live WebSocket: $error'),
            );
          }
        },
        onDone: () {
          final code = channel.closeCode;
          final reason = channel.closeReason;
          final detail = (code != null || (reason != null && reason.isNotEmpty))
              ? ' (code: $code${reason != null && reason.isNotEmpty ? ', $reason' : ''})'
              : '';
          if (_setupCompleter != null && !_setupCompleter!.isCompleted) {
            _setupCompleter!.completeError(
              GeminiApiException(
                'Phiên Live WebSocket đã đóng trước khi sẵn sàng$detail.',
              ),
            );
          }
          _isConnected = false;
          if (!_eventController.isClosed) {
            _eventController.add(const LiveWebSocketClosed());
          }
        },
      );

      final setupMsg = buildSetupMessage(
        languagePair: languagePair,
        politeness: politeness,
        includeReading: includeReading,
        glossary: glossary,
        modelName: modelName,
      );
      channel.sink.add(jsonEncode(setupMsg));

      await _setupCompleter!.future.timeout(
        connectTimeout,
        onTimeout: () {
          throw const GeminiApiException(
            'Hết thời gian chờ thiết lập Gemini Live WebSocket.',
          );
        },
      );
      _isConnected = true;
    } catch (e) {
      await disconnect();
      if (e is GeminiApiException) rethrow;
      throw GeminiApiException('Không kết nối được Gemini Live WebSocket: $e');
    }
  }

  void sendPcmAudioChunk(Uint8List pcmBytes) {
    if (!_isConnected || _channel == null || pcmBytes.isEmpty) return;
    try {
      final msg = buildPcmMediaChunkMessage(pcmBytes);
      _channel!.sink.add(jsonEncode(msg));
    } catch (e) {
      debugPrint('Lỗi gửi PCM chunk qua WebSocket: $e');
    }
  }

  Future<void> disconnect() async {
    _isConnected = false;
    _resetTurnBuffers();
    await _wsSub?.cancel();
    _wsSub = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        await ch.sink.close();
      } catch (_) {}
    }
  }

  void _handleIncomingFrame(dynamic raw) {
    final frame = parseServerMessage(raw);
    if (frame == null) return;

    if (frame.isSetupComplete) {
      if (_setupCompleter != null && !_setupCompleter!.isCompleted) {
        _setupCompleter!.complete();
      }
      if (!_eventController.isClosed) {
        _eventController.add(const LiveWebSocketSetupComplete());
      }
      return;
    }

    if (frame.errorMessage != null) {
      if (_setupCompleter != null && !_setupCompleter!.isCompleted) {
        _setupCompleter!.completeError(GeminiApiException(frame.errorMessage!));
      }
      if (!_eventController.isClosed) {
        _eventController.add(LiveWebSocketErrorEvent(frame.errorMessage!));
      }
      return;
    }

    if (frame.inputTranscription.isNotEmpty) {
      _inputBuf.write(frame.inputTranscription);
    }
    if (frame.outputTranscription.isNotEmpty) {
      _outputBuf.write(frame.outputTranscription);
    }
    if (frame.modelText.isNotEmpty) {
      _modelTextBuf.write(frame.modelText);
    }

    final hasContent =
        _inputBuf.isNotEmpty || _outputBuf.isNotEmpty || _modelTextBuf.isNotEmpty;
    if (hasContent || frame.turnComplete) {
      final update = _buildTurnUpdate(turnComplete: frame.turnComplete);
      if (update != null && !_eventController.isClosed) {
        _eventController.add(update);
      }
    }

    if (frame.turnComplete) {
      _resetTurnBuffers();
    }
  }

  LiveWebSocketTurnUpdate? _buildTurnUpdate({required bool turnComplete}) {
    final rawModelText = _modelTextBuf.toString().trim();
    final inputTx = _inputBuf.toString().trim();
    final outputTx = _outputBuf.toString().trim();

    if (rawModelText.startsWith('{') || rawModelText.startsWith('```')) {
      try {
        final json = JsonUtils.decodeJsonObject(rawModelText);
        final orig = (json['originalText'] ?? inputTx).toString().trim();
        final trans = (json['translatedText'] ?? outputTx).toString().trim();
        if (orig.isEmpty && trans.isEmpty) return null;
        return LiveWebSocketTurnUpdate(
          detectedLang: AppFormatters.normalizeLangCode(
            json['detectedLang']?.toString(),
          ),
          targetLang: AppFormatters.normalizeLangCode(
            (json['targetLang'] ?? 'vi').toString(),
          ),
          originalText: orig,
          reading: JsonUtils.nullableString(json['reading']),
          translatedText: trans.isNotEmpty ? trans : orig,
          turnComplete: turnComplete,
        );
      } catch (_) {
        // Khi model đang stream dở JSON chưa hoàn chỉnh, tạm dùng phần text hiện có.
      }
    }

    final translated = outputTx.isNotEmpty ? outputTx : rawModelText;
    if (_isMeaninglessText(inputTx) && _isMeaninglessText(translated)) {
      return null;
    }

    final cleanOriginal = _isMeaninglessText(inputTx) ? '' : inputTx;
    final cleanTranslated = _isMeaninglessText(translated) ? '' : translated;

    return LiveWebSocketTurnUpdate(
      detectedLang: _guessLanguageCode(
        cleanOriginal.isNotEmpty ? cleanOriginal : cleanTranslated,
      ),
      targetLang: 'vi',
      originalText: cleanOriginal.isNotEmpty ? cleanOriginal : '...',
      translatedText: cleanTranslated.isNotEmpty
          ? cleanTranslated
          : cleanOriginal,
      turnComplete: turnComplete,
    );
  }

  static bool _isMeaninglessText(String text) {
    final stripped = text
        .replaceAll(RegExp(r'[\s\.\,\!\?\。\、\・\…\-\_\:\;\(\)\[\]\"' "'" r']+'), '')
        .trim();
    return stripped.isEmpty;
  }

  static String _guessLanguageCode(String text) {
    if (text.isEmpty) return 'en';
    if (RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]').hasMatch(text)) {
      return 'ja';
    }
    if (RegExp(
      r'[ăâđêôơưàáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩịòóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ]',
      caseSensitive: false,
    ).hasMatch(text)) {
      return 'vi';
    }
    return 'en';
  }

  void _resetTurnBuffers() {
    _inputBuf.clear();
    _outputBuf.clear();
    _modelTextBuf.clear();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await disconnect();
    await _eventController.close();
  }
}
