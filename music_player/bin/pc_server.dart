import 'dart:async';
import 'dart:io';

import 'package:music_player/pc_server/pc_library_store.dart';
import 'package:music_player/pc_server/pc_music_server.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> args) async {
  final config = _parseArgs(args);
  final baseDir = Directory(config.dirPath);

  final store = PcLibraryStore(baseDir);
  await store.load();

  final server = PcMusicServer(
    store: store,
    onLog: (msg) => stdout.writeln('[MusicPlayer] $msg'),
  );

  await server.start(preferredPort: config.port);
  final ips = await getPcLocalIpv4Addresses();

  stdout.writeln('');
  stdout.writeln('==============================================');
  stdout.writeln('  Music Player PC Server đang chạy');
  stdout.writeln('  Giao diện Desktop : http://127.0.0.1:${server.port}');
  stdout.writeln('  Thư mục dữ liệu   : ${baseDir.path}');
  stdout.writeln('  Số bài hát        : ${store.songs.length}');
  stdout.writeln('  Mã PIN đồng bộ    : ${server.pin}');
  stdout.writeln('  Cổng LAN          : ${server.port}');
  if (ips.isNotEmpty) {
    stdout.writeln('  Địa chỉ IP Wi-Fi  : ${ips.join(', ')}');
  }
  stdout.writeln('==============================================');
  stdout.writeln('Nhấn Ctrl+C để dừng máy chủ.');

  final shutdownCompleter = Completer<void>();
  StreamSubscription<ProcessSignal>? sigintSub;
  StreamSubscription<ProcessSignal>? sigtermSub;

  Future<void> handleSignal(ProcessSignal signal) async {
    if (shutdownCompleter.isCompleted) return;
    stdout.writeln('\nĐang tắt Music Player PC Server...');
    await sigintSub?.cancel();
    await sigtermSub?.cancel();
    await server.stop();
    shutdownCompleter.complete();
  }

  sigintSub = ProcessSignal.sigint.watch().listen(handleSignal);
  if (!Platform.isWindows) {
    sigtermSub = ProcessSignal.sigterm.watch().listen(handleSignal);
  }

  await shutdownCompleter.future;
  exit(0);
}

({int port, String dirPath}) _parseArgs(List<String> args) {
  var port = PcMusicServer.defaultPort;
  var dirPath = _defaultDataDir();

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--port' && i + 1 < args.length) {
      port = int.tryParse(args[++i]) ?? port;
    } else if (arg.startsWith('--port=')) {
      port = int.tryParse(arg.substring('--port='.length)) ?? port;
    } else if (arg == '--dir' && i + 1 < args.length) {
      final v = args[++i].trim();
      if (v.isNotEmpty) dirPath = v;
    } else if (arg.startsWith('--dir=')) {
      final v = arg.substring('--dir='.length).trim();
      if (v.isNotEmpty) dirPath = v;
    }
  }

  return (port: port, dirPath: dirPath);
}

String _defaultDataDir() {
  final home = Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;
  return p.join(home, 'Documents', 'MusicPlayer');
}
