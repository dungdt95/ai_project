import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cooking_app/core/ai/gemini_client.dart';
import 'package:cooking_app/core/ai/secure_key_store.dart';
import 'package:cooking_app/core/services/image_service.dart';
import 'package:cooking_app/core/services/timer_notification_service.dart';
import 'package:cooking_app/core/services/tts_service.dart';
import 'package:cooking_app/core/services/voice_command_service.dart';
import 'package:cooking_app/core/services/wakelock_service.dart';
import 'package:cooking_app/core/utils/clock.dart';
import 'package:cooking_app/data/share_service.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:dio/dio.dart';

class FakeClock implements Clock {
  FakeClock(DateTime start) : _ms = start.millisecondsSinceEpoch;

  int _ms;

  void advance(Duration d) => _ms += d.inMilliseconds;

  @override
  int nowMs() => _ms;

  @override
  DateTime now() => DateTime.fromMillisecondsSinceEpoch(_ms);
}

/// JSON công thức hợp lệ tối thiểu; [overrides] ghi đè từng trường.
Map<String, Object?> recipeJson({
  String id = 'builtin-test',
  String title = 'Thịt kho trứng',
  Map<String, Object?> overrides = const {},
}) => {
  'id': id,
  'schemaVersion': 1,
  'source': 'builtin',
  'title': title,
  'description': 'Mô tả',
  'category': 'man',
  'region': 'nam',
  'difficulty': 'easy',
  'mealTypes': ['lunch', 'dinner'],
  'tags': <String>[],
  'prepTimeMinutes': 10,
  'cookTimeMinutes': 20,
  'baseServings': 4,
  'ingredients': [
    {
      'name': 'Trứng vịt',
      'quantity': 4,
      'unit': 'quả',
      'isOptional': false,
      'substituteHint': null,
    },
    {
      'name': 'Muối',
      'quantity': null,
      'unit': 'vừa đủ',
      'isOptional': false,
      'substituteHint': null,
    },
  ],
  'steps': [
    {
      'order': 1,
      'title': 'Luộc',
      'instruction': 'Luộc trứng.',
      'tip': null,
      'durationSeconds': 600,
    },
  ],
  'createdAtMs': 0,
  ...overrides,
};

Recipe testRecipe({
  String id = 'builtin-test',
  String title = 'Thịt kho trứng',
  Map<String, Object?> overrides = const {},
}) => Recipe.fromJson(
  recipeJson(id: id, title: title, overrides: overrides),
  lenient: true,
);

class FakeTts implements TtsService {
  FakeTts([this.availability = TtsAvailability.ready]);

  TtsAvailability availability;
  final List<String> spoken = [];
  int stopCount = 0;

  @override
  Future<TtsAvailability> init() async => availability;

  @override
  Future<void> speak(String text) async {
    if (availability == TtsAvailability.ready) spoken.add(text);
  }

  @override
  Future<void> stop() async => stopCount++;
}

class FakeVoice implements VoiceCommandService {
  /// Kết quả trả về cho lần nghe kế tiếp.
  VoiceListenResult next = const VoiceListenResult.error(VoiceError.noSpeech);
  int listenCount = 0;
  int stopCount = 0;

  @override
  Future<VoiceListenResult> listenOnce() async {
    listenCount++;
    return next;
  }

  @override
  Future<void> stop() async => stopCount++;
}

class FakeWakelock implements WakelockService {
  bool enabled = false;
  final List<bool> history = [];

  @override
  Future<void> enable() async {
    enabled = true;
    history.add(true);
  }

  @override
  Future<void> disable() async {
    enabled = false;
    history.add(false);
  }
}

class ScheduledNotification {
  ScheduledNotification(
    this.id,
    this.title,
    this.body,
    this.atMs, [
    this.channel = NotificationChannelKind.timer,
  ]);
  final int id;
  final String title;
  final String body;
  final int atMs;
  final NotificationChannelKind channel;
}

class FakeNotifications implements TimerNotificationService {
  bool permissionResult = true;
  int permissionRequests = 0;
  ScheduleOutcome outcome = ScheduleOutcome.exact;
  final Map<int, ScheduledNotification> scheduled = {};
  final List<int> cancelled = [];

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionResult;
  }

  @override
  Future<ScheduleOutcome> schedule({
    required int id,
    required String title,
    required String body,
    required int atMs,
    NotificationChannelKind channel = NotificationChannelKind.timer,
  }) async {
    scheduled[id] = ScheduledNotification(id, title, body, atMs, channel);
    return outcome;
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
    cancelled.add(id);
  }

  @override
  Future<void> openExactAlarmSettings() async {}
}

class MemoryKeyStore implements SecureKeyStore {
  MemoryKeyStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String key) async => value = key.trim();

  @override
  Future<void> delete() async => value = null;
}

/// Một phản hồi giả của Gemini: [status] + [body], hoặc lỗi mạng khi [networkError].
class FakeReply {
  const FakeReply(this.status, this.body) : networkError = false;
  const FakeReply.network() : status = 0, body = '', networkError = true;

  /// Phản hồi 200 với một đoạn text của model.
  factory FakeReply.text(String text) => FakeReply(
    200,
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text},
            ],
          },
        },
      ],
    }),
  );

  final int status;
  final String body;
  final bool networkError;
}

/// Adapter Dio giả: ghi lại request, trả lần lượt các [replies] (cái cuối lặp lại).
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.replies);

  final List<FakeReply> replies;
  final List<RequestOptions> requests = [];
  final List<Object?> bodies = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    bodies.add(options.data);
    final i = requests.length - 1;
    final reply = replies[i < replies.length ? i : replies.length - 1];
    if (reply.networkError) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('no route'),
      );
    }
    return ResponseBody.fromString(
      reply.body,
      reply.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

GeminiClient fakeGeminiClient(FakeAdapter adapter) {
  final dio = GeminiClient.createDio()..httpClientAdapter = adapter;
  return GeminiClient(dio);
}

class FakeImageService implements ImageService {
  FakeImageService([this.images = const []]);

  List<Uint8List> images;
  final List<ImageSourceKind> requested = [];

  @override
  Future<List<Uint8List>> pick(
    ImageSourceKind source, {
    int maxCount = ImageService.maxImages,
    int dimension = ImageService.maxDimension,
    int quality = ImageService.jpegQuality,
  }) async {
    requested.add(source);
    return images.take(maxCount).toList();
  }

  @override
  Future<Uint8List> compress(
    Uint8List raw, {
    int dimension = ImageService.maxDimension,
    int quality = ImageService.jpegQuality,
  }) async => raw;
}

/// Ghi lại những gì được chia sẻ (văn bản và file).
class FakeShareService implements ShareService {
  final List<String> texts = [];
  final Map<String, String> files = {};

  @override
  Future<void> shareText(String text, {String? subject}) async =>
      texts.add(text);

  @override
  Future<void> shareTextFile(
    String fileName,
    String content, {
    String? subject,
  }) async => files[fileName] = content;
}

/// Nạp `skills_vi.json` thẳng từ đĩa: rootBundle không hoàn thành đáng tin cậy
/// trong fake-async của widget test.
Future<String> Function() diskSkillLoader() =>
    () async => File('assets/data/skills_vi.json').readAsStringSync();

/// Như [diskSkillLoader] cho `tips_vi.json`.
Future<String> Function() diskTipLoader() =>
    () async => File('assets/data/tips_vi.json').readAsStringSync();
