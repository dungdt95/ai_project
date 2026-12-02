import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/youtube/data/audio_downloader.dart';
import 'package:music_player/features/youtube/data/youtube_repo.dart'
    show friendlyYoutubeErrorMessage;

class _FakeDownloader implements AudioDownloader {
  _FakeDownloader(this.name, {this.error, this.progress});

  @override
  final String name;
  final Object? error;
  final double? progress;
  int calls = 0;

  @override
  Future<String> download(
    String videoId, {
    required String title,
    required String outputDir,
    required void Function(double) onProgress,
    CancelToken? cancelToken,
  }) async {
    calls++;
    if (progress != null) onProgress(progress!);
    if (error != null) throw error!;
    return '$outputDir/$name.m4a';
  }
}

Future<String> _run(FallbackDownloader d, List<double> progress,
        {CancelToken? token}) =>
    d.download('id',
        title: 't',
        outputDir: '/out',
        onProgress: progress.add,
        cancelToken: token);

void main() {
  test('primary thành công thì không gọi fallback', () async {
    final primary = _FakeDownloader('p');
    final fallback = _FakeDownloader('f');
    final path = await _run(FallbackDownloader(primary, fallback), []);
    expect(path, '/out/p.m4a');
    expect(fallback.calls, 0);
  });

  test('primary lỗi thì dùng fallback và reset tiến độ về 0', () async {
    final primary = _FakeDownloader('p', error: Exception('boom'), progress: 0.6);
    final fallback = _FakeDownloader('f');
    final progress = <double>[];
    final path = await _run(FallbackDownloader(primary, fallback), progress);
    expect(path, '/out/f.m4a');
    expect(primary.calls, 1);
    expect(fallback.calls, 1);
    expect(progress, [0.6, 0.0]);
  });

  test('người dùng huỷ (DioException cancel) thì không fallback', () async {
    final primary = _FakeDownloader('p',
        error: DioException.requestCancelled(
            requestOptions: RequestOptions(), reason: 'x'));
    final fallback = _FakeDownloader('f');
    await expectLater(
      _run(FallbackDownloader(primary, fallback), []),
      throwsA(isA<DioException>()
          .having((e) => CancelToken.isCancel(e), 'isCancel', true)),
    );
    expect(fallback.calls, 0);
  });

  test('token đã huỷ dù lỗi khác thì không fallback', () async {
    final token = CancelToken()..cancel('stop');
    final primary = _FakeDownloader('p', error: Exception('other'));
    final fallback = _FakeDownloader('f');
    await expectLater(
      _run(FallbackDownloader(primary, fallback), [], token: token),
      throwsException,
    );
    expect(fallback.calls, 0);
  });

  test('cả hai lỗi thì ném AllEnginesFailed giữ cả hai lỗi', () async {
    final d = FallbackDownloader(
      _FakeDownloader('p', error: Exception('a')),
      _FakeDownloader('f', error: StateError('b')),
    );
    await expectLater(
      _run(d, []),
      throwsA(isA<AllEnginesFailed>()
          .having((e) => e.primaryError.toString(), 'primary', contains('a'))
          .having((e) => e.fallbackError, 'fallback', isA<StateError>())),
    );
  });

  test('thông báo khi cả hai lỗi nêu tên cả hai engine', () {
    final msg = friendlyYoutubeErrorMessage(AllEnginesFailed(
      primaryName: 'yt-dlp',
      primaryError: Exception('a'),
      fallbackName: 'youtube_explode',
      fallbackError: StateError('b'),
    ));
    expect(msg, contains('yt-dlp'));
    expect(msg, contains('youtube_explode'));
  });
}
