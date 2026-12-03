import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:voice_minutes_app/core/services/gemini_live_websocket_service.dart';
import 'package:voice_minutes_app/core/services/gemini_meeting_service.dart';
import 'package:voice_minutes_app/models/app_settings.dart';
import 'package:voice_minutes_app/models/meeting.dart';
import 'package:voice_minutes_app/models/transcript_segment.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink implements WebSocketSink {
  _FakeWebSocketSink(this.onAdd);

  final void Function(dynamic data) onAdd;
  final Completer<void> _done = Completer<void>();
  bool isClosed = false;

  @override
  void add(dynamic data) => onAdd(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future addStream(Stream stream) async {
    await for (final item in stream) {
      add(item);
    }
  }

  @override
  Future close([int? closeCode, String? closeReason]) async {
    isClosed = true;
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future get done => _done.future;
}

class _FakeWebSocketChannel implements WebSocketChannel {
  _FakeWebSocketChannel({required this.onClientMessage}) {
    _sink = _FakeWebSocketSink(onClientMessage);
  }

  final void Function(dynamic data) onClientMessage;
  final StreamController<dynamic> serverIncoming =
      StreamController<dynamic>.broadcast();
  late final _FakeWebSocketSink _sink;

  @override
  Stream<dynamic> get stream => serverIncoming.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  Future<void> disposeChannel() async {
    await serverIncoming.close();
  }
}

class _MockDioAdapter implements HttpClientAdapter {
  _MockDioAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }
}

ResponseBody _jsonRes(
  Object body, {
  int statusCode = 200,
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );
}

void main() {
  group('GeminiLiveWebsocketService', () {
    test('builds valid BidiGenerateContent setup & PCM mediaChunks messages',
        () {
      final setup = GeminiLiveWebsocketService.buildSetupMessage(
        languagePair: LanguagePair.viJa,
        politeness: JapanesePoliteness.keigo,
        includeReading: true,
        glossary: const ['Tanaka-san', 'K8s'],
      );

      expect(
        setup['setup']['model'],
        'models/gemini-2.5-flash-native-audio-latest',
      );
      expect(
        setup['setup']['generationConfig']['responseModalities'],
        ['AUDIO'],
      );
      final sysText =
          setup['setup']['systemInstruction']['parts'][0]['text'] as String;
      expect(sysText, contains('Keigo'));
      expect(sysText, contains('Tanaka-san'));

      final pcm = Uint8List.fromList([0, 1, 2, 3]);
      final mediaMsg =
          GeminiLiveWebsocketService.buildPcmMediaChunkMessage(pcm);
      final chunk = mediaMsg['realtimeInput']['mediaChunks'][0] as Map;
      expect(chunk['mimeType'], 'audio/pcm;rate=16000');
      expect(chunk['data'], base64Encode(pcm));
    });

    test('parses setupComplete, UTF-8 binary frames, and serverContent', () {
      final setupFrame = GeminiLiveWebsocketService.parseServerMessage(
        jsonEncode({'setupComplete': <String, dynamic>{}}),
      );
      expect(setupFrame?.isSetupComplete, isTrue);

      final binaryTurn = GeminiLiveWebsocketService.parseServerMessage(
        utf8.encode(
          jsonEncode({
            'serverContent': {
              'inputTranscription': {'text': 'おはようございます'},
              'outputTranscription': {'text': 'Chào buổi sáng'},
              'modelTurn': {
                'parts': [
                  {
                    'text':
                        '{"detectedLang":"ja","targetLang":"vi","originalText":"おはようございます","reading":"おはようございます","translatedText":"Chào buổi sáng ạ."}',
                  },
                ],
              },
              'turnComplete': true,
            },
          }),
        ),
      );
      expect(binaryTurn, isNotNull);
      expect(binaryTurn!.inputTranscription, 'おはようございます');
      expect(binaryTurn.turnComplete, isTrue);
    });

    test('connects, sends PCM stream chunks, and emits live turn events',
        () async {
      late _FakeWebSocketChannel fakeChannel;
      final sentPayloads = <Map<String, dynamic>>[];

      fakeChannel = _FakeWebSocketChannel(
        onClientMessage: (raw) {
          final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
          sentPayloads.add(decoded);
          if (decoded.containsKey('setup')) {
            fakeChannel.serverIncoming.add(
              jsonEncode({'setupComplete': <String, dynamic>{}}),
            );
          }
        },
      );

      final service = GeminiLiveWebsocketService(
        channelFactory: (_) => fakeChannel,
      );

      final emitted = <LiveWebSocketEvent>[];
      final sub = service.events.listen(emitted.add);

      await service.connect(
        apiKey: 'test-key',
        languagePair: LanguagePair.auto,
        politeness: JapanesePoliteness.keigo,
        includeReading: true,
      );
      expect(service.isConnected, isTrue);

      service.sendPcmAudioChunk(Uint8List.fromList([10, 20, 30, 40]));

      fakeChannel.serverIncoming.add(
        jsonEncode({
          'serverContent': {
            'modelTurn': {
              'parts': [
                {
                  'text':
                      '{"detectedLang":"en","targetLang":"vi","originalText":"Let us start the meeting.",',
                },
              ],
            },
            'turnComplete': false,
          },
        }),
      );
      fakeChannel.serverIncoming.add(
        jsonEncode({
          'serverContent': {
            'modelTurn': {
              'parts': [
                {
                  'text': '"translatedText":"Hãy bắt đầu cuộc họp nào."}',
                },
              ],
            },
            'turnComplete': true,
          },
        }),
      );

      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(sentPayloads.length, 2);
      expect(sentPayloads[0].containsKey('setup'), isTrue);
      expect(sentPayloads[1].containsKey('realtimeInput'), isTrue);

      final turnUpdates = emitted.whereType<LiveWebSocketTurnUpdate>().toList();
      expect(turnUpdates.last.turnComplete, isTrue);
      expect(turnUpdates.last.detectedLang, 'en');
      expect(turnUpdates.last.translatedText, 'Hãy bắt đầu cuộc họp nào.');

      await sub.cancel();
      await service.dispose();
      await fakeChannel.disposeChannel();
    });
  });

  group('GeminiMeetingService long-meeting chunking', () {
    test('mergeAndNormalizeSegments sorts, deduplicates, and renumbers seq',
        () {
      final merged = GeminiMeetingService.mergeAndNormalizeSegments(
        [
          const TranscriptSegment(
            id: 's_late',
            meetingId: 'm1',
            seq: 0,
            speakerLabel: 'Anh Minh',
            startMs: 15000,
            endMs: 20000,
            languageCode: 'vi',
            originalText: 'Chúng ta chốt lịch nhé.',
            viText: 'Chúng ta chốt lịch nhé.',
          ),
          const TranscriptSegment(
            id: 's_dup',
            meetingId: 'm1',
            seq: 0,
            speakerLabel: 'Tanaka-san',
            startMs: 9500,
            endMs: 12000,
            languageCode: 'ja',
            originalText: '来週リリースします。',
            viText: 'Tuần sau sẽ release.',
          ),
          const TranscriptSegment(
            id: 's_first',
            meetingId: 'm1',
            seq: 5,
            speakerLabel: 'Tanaka-san',
            startMs: 9000,
            endMs: 11500,
            languageCode: 'ja',
            originalText: '来週リリースします。',
            viText: 'Tuần sau sẽ release.',
          ),
        ],
        meetingId: 'm1',
      );

      expect(merged.length, 2);
      expect(merged[0].seq, 0);
      expect(merged[0].startMs, 9000);
      expect(merged[1].seq, 1);
      expect(merged[1].startMs, 15000);
    });

    test(
        'uploads once, transcribes blocks sequentially, and produces unified summary',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('vm_long_test_');
      final audioFile = File(p.join(tempDir.path, 'long_meeting.m4a'));
      await audioFile.writeAsBytes(List<int>.filled(2048, 3));

      var uploadInitCalls = 0;
      var generateCalls = 0;
      final stages = <String>[];

      final dio = Dio(
        BaseOptions(baseUrl: 'https://generativelanguage.googleapis.com'),
      );
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        if (options.path == '/upload/v1beta/files') {
          uploadInitCalls++;
          return _jsonRes(
            {},
            headers: {
              'x-goog-upload-url': [
                'https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=long_1',
              ],
            },
          );
        }
        if (options.uri.toString().contains('upload_id=long_1')) {
          return _jsonRes({
            'file': {
              'name': 'files/long_1',
              'uri':
                  'https://generativelanguage.googleapis.com/v1beta/files/long_1',
              'state': 'ACTIVE',
            },
          });
        }
        if (options.path.contains(':generateContent')) {
          generateCalls++;
          if (generateCalls == 1) {
            return _jsonRes({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': jsonEncode({
                          'segments': [
                            {
                              'speaker': 'Người nói 1',
                              'startSeconds': 1,
                              'endSeconds': 9,
                              'language': 'vi',
                              'originalText': 'Phần đầu giới thiệu dự án.',
                              'viText': 'Phần đầu giới thiệu dự án.',
                            },
                          ],
                        }),
                      },
                    ],
                  },
                },
              ],
            });
          } else if (generateCalls == 2) {
            return _jsonRes({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': jsonEncode({
                          'segments': [
                            {
                              'speaker': 'Người nói 2',
                              'startSeconds': 11,
                              'endSeconds': 19,
                              'language': 'ja',
                              'originalText': '仕様を確定しましょう。',
                              'reading': 'しようをかくていしましょう。',
                              'viText': 'Hãy chốt tài liệu đặc tả.',
                            },
                          ],
                        }),
                      },
                    ],
                  },
                },
              ],
            });
          } else if (generateCalls == 3) {
            return _jsonRes({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': jsonEncode({
                          'segments': [
                            {
                              'speaker': 'Người nói 1',
                              'startSeconds': 21,
                              'endSeconds': 25,
                              'language': 'en',
                              'originalText': 'Target release is Friday.',
                              'viText': 'Mục tiêu phát hành là thứ Sáu.',
                            },
                          ],
                        }),
                      },
                    ],
                  },
                },
              ],
            });
          } else {
            return _jsonRes({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': jsonEncode({
                          'suggestedTitle': 'Họp tổng hợp dự án dài',
                          'detectedLanguages': ['vi', 'ja', 'en'],
                          'summaryVi': {
                            'overview': 'Tổng hợp đầy đủ 3 phần cuộc họp.',
                            'keyPoints': ['Giới thiệu', 'Chốt spec', 'Lịch release'],
                            'decisions': ['Release vào thứ Sáu'],
                            'actionItems': [
                              {
                                'assignee': 'Người nói 2',
                                'task': 'Hoàn thiện spec',
                                'dueDate': '2026-12-11',
                              },
                            ],
                            'openQuestions': [],
                          },
                        }),
                      },
                    ],
                  },
                },
              ],
            });
          }
        }
        return _jsonRes({}, statusCode: 404);
      });

      final service = GeminiMeetingService(
        dio: dio,
        longMeetingThresholdMs: 20000,
        chunkBlockDurationMs: 10000,
      );

      final result = await service.analyzeMeetingAudio(
        apiKey: 'good-key',
        meeting: Meeting(
          id: 'm_long',
          title: 'Cuộc họp dài',
          createdAt: DateTime(2026, 12, 3),
          durationMs: 25000,
          audioPath: audioFile.path,
        ),
        onStageProgress: (stage, _) => stages.add(stage),
      );

      expect(uploadInitCalls, 1);
      expect(generateCalls, 4); // 3 blocks + 1 unified summary
      expect(result.suggestedTitle, 'Họp tổng hợp dự án dài');
      expect(result.detectedLanguages, ['vi', 'ja', 'en']);
      expect(result.segments.length, 3);
      expect(result.segments.map((s) => s.seq), [0, 1, 2]);
      expect(result.summary.decisions, ['Release vào thứ Sáu']);
      expect(
        stages.any((s) => s.contains('1/3')),
        isTrue,
      );
      expect(
        stages.any((s) => s.contains('3/3')),
        isTrue,
      );

      await tempDir.delete(recursive: true);
    });
  });
}
