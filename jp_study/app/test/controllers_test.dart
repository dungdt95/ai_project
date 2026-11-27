import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jpstudy/app/app_env.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/drive/drive_auth.dart';
import 'package:jpstudy/data/packs/local_file_pack_source.dart';
import 'package:jpstudy/data/packs/pack_source.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/features/pack_manager/drive_controller.dart';
import 'package:jpstudy/features/pack_manager/install_controller.dart';

import 'support/pack_fixtures.dart';

class FakeAuth implements DriveAuth {
  FakeAuth({this.signInResult = const DriveAccount(email: 'toi@example.com'), this.signInError});
  DriveAccount? signInResult;
  DriveAuthException? signInError;
  DriveAccount? _cur;

  @override
  DriveAccount? get current => _cur;
  @override
  Future<DriveAccount?> signIn() async {
    if (signInError != null) throw signInError!;
    return _cur = signInResult;
  }

  @override
  Future<DriveAccount?> trySilent() async => _cur;
  @override
  Future<String> accessToken() async => 'fake-token';
  @override
  Future<void> signOut() async => _cur = null;
}

void main() {
  late TestEnv env;
  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  ProviderContainer containerWith({List<Object> extra = const [], AppSettingsData? settings}) {
    final appEnv = AppEnv(
      clock: env.clock,
      content: env.content,
      progress: env.progress,
      storage: env.storage,
      initialSettings: settings ?? const AppSettingsData(),
    );
    final c = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnv), ...extra.cast()]);
    addTearDown(c.dispose);
    return c;
  }

  group('InstallController', () {
    test('nạp từ file cục bộ: cài thành công, báo tiếng Việt; chọn trong cache thì xoá bản sao tạm', () async {
      final jpack = await env.buildSample();
      final inCache = jpack.copySync('${env.storage.cacheDir.path}/picked.jpack');
      final c = containerWith(extra: [localPackSourceProvider.overrideWithValue(LocalFilePackSource(pick: () async => inCache.path))]);
      await c.read(installControllerProvider.notifier).installFromLocalFile();
      final st = c.read(installControllerProvider);
      expect(st.busy, isFalse);
      expect(st.error, isNull);
      expect(st.message, contains('Đã cài'));
      expect(await env.content.getPack('n5_sample'), isNotNull);
      expect(inCache.existsSync(), isFalse, reason: 'bản sao trong cache bị xoá');
      expect(jpack.existsSync(), isTrue);
    });

    test('file gốc của người dùng (ngoài cache) KHÔNG bị xoá sau khi cài', () async {
      final jpack = await env.buildSample();
      final c = containerWith(extra: [localPackSourceProvider.overrideWithValue(LocalFilePackSource(pick: () async => jpack.path))]);
      await c.read(installControllerProvider.notifier).installFromLocalFile();
      expect(c.read(installControllerProvider).message, isNotNull);
      expect(jpack.existsSync(), isTrue);
    });

    test('người dùng huỷ hộp thoại chọn file → không lỗi, trở về trạng thái rảnh', () async {
      final c = containerWith(extra: [localPackSourceProvider.overrideWithValue(LocalFilePackSource(pick: () async => null))]);
      await c.read(installControllerProvider.notifier).installFromLocalFile();
      final st = c.read(installControllerProvider);
      expect([st.busy, st.error, st.message], [false, null, null]);
    });

    test('chọn file sai đuôi → lỗi tiếng Việt', () async {
      final txt = File('${env.tmp.path}/a.txt')..writeAsStringSync('x');
      final c = containerWith(extra: [localPackSourceProvider.overrideWithValue(LocalFilePackSource(pick: () async => txt.path))]);
      await c.read(installControllerProvider.notifier).installFromLocalFile();
      expect(c.read(installControllerProvider).error, contains('.jpack'));
    });

    test('gói hỏng → error + chi tiết, không cài', () async {
      final bad = File('${env.tmp.path}/bad.jpack')..writeAsBytesSync(List.generate(300, (i) => i % 200));
      final c = containerWith(extra: [localPackSourceProvider.overrideWithValue(LocalFilePackSource(pick: () async => bad.path))]);
      await c.read(installControllerProvider.notifier).installFromLocalFile();
      final st = c.read(installControllerProvider);
      expect(st.error, isNotNull);
      expect(st.errorDetails, isNotEmpty);
      expect(await env.content.allPacks(), isEmpty);
      expect(env.packsRootEntries(), isEmpty);
    });

    test('cập nhật báo "giữ nguyên tiến độ"', () async {
      final c = containerWith();
      final ctl = c.read(installControllerProvider.notifier);
      // Gói mẫu hiện là 1.1.0 (M10): ghim 1.0.0 để thử đúng đường cập nhật 1.0.0 → 1.0.1.
      final v1 = await env.buildSample(version: '1.0.0');
      final v2 = await env.buildSample(version: '1.0.1');
      final source = _OneFileSource({'a': v1, 'b': v2});
      await ctl.installRemote(const RemotePack(id: 'a', name: 'n5_sample_v1.0.0.jpack'), source);
      await ctl.installRemote(const RemotePack(id: 'b', name: 'n5_sample_v1.0.1.jpack'), source);
      expect(c.read(installControllerProvider).message, allOf(contains('Đã cập nhật'), contains('1.0.0 → 1.0.1'), contains('giữ nguyên')));
    });

    test('tải từ Drive: md5 sai thì báo lỗi MD5 và xoá file tạm; md5 đúng thì cài', () async {
      final jpack = await env.buildSample();
      final good = md5.convert(jpack.readAsBytesSync()).toString();
      final c = containerWith();
      final ctl = c.read(installControllerProvider.notifier);
      final source = _OneFileSource({'F': jpack});

      await ctl.installRemote(RemotePack(id: 'F', name: 'n5_sample_v1.0.0.jpack', md5: '0' * 32), source);
      expect(c.read(installControllerProvider).error, contains('MD5'));
      expect(await env.content.allPacks(), isEmpty);
      expect(source.downloaded.single.existsSync(), isFalse, reason: 'file tạm bị xoá');

      await ctl.installRemote(RemotePack(id: 'F', name: 'n5_sample_v1.0.0.jpack', md5: good), source);
      expect(c.read(installControllerProvider).message, contains('Đã cài'));
      expect((await env.content.getPack('n5_sample'))!.md5, good);
      expect(source.downloaded.last.existsSync(), isFalse);
    });

    test('huỷ tải → thông báo đã huỷ, không cài', () async {
      final c = containerWith();
      final ctl = c.read(installControllerProvider.notifier);
      final future = ctl.installRemote(const RemotePack(id: 'X', name: 'x_v1.0.0.jpack'), _CancellableSource(() => ctl.cancel()));
      await future;
      expect(c.read(installControllerProvider).message, contains('huỷ'));
      expect(await env.content.allPacks(), isEmpty);
    });
  });

  group('DriveController', () {
    Future<(ProviderContainer, DriveController)> setup({FakeAuth? auth, String folder = '', http.Client? client}) async {
      final c = containerWith(
        settings: AppSettingsData(driveFolderId: folder),
        extra: [
          driveAuthProvider.overrideWithValue(auth ?? FakeAuth()),
          httpClientProvider.overrideWithValue(client ?? MockClient((r) async => http.Response('{"files":[]}', 200))),
        ],
      );
      return (c, c.read(driveControllerProvider.notifier));
    }

    test('lưu Folder ID từ link, từ chối giá trị sai', () async {
      final (c, ctl) = await setup();
      expect(await ctl.saveFolderId('abc'), isFalse);
      expect(c.read(driveControllerProvider).error, contains('Folder ID'));
      expect(await ctl.saveFolderId('https://drive.google.com/drive/folders/1AbCdEfGhIjKlMnOp?usp=sharing'), isTrue);
      expect(c.read(settingsProvider).driveFolderId, '1AbCdEfGhIjKlMnOp');
      expect(await env.progress.getSetting(SettingKeys.driveFolderId), '1AbCdEfGhIjKlMnOp');
    });

    test('đăng nhập → tự nạp danh sách khi đã có Folder ID', () async {
      final client = MockClient((r) async {
        final body = {'files': [{'id': 'F1', 'name': 'n5_sample_v1.0.0.jpack', 'size': '100', 'md5Checksum': 'a' * 32}]};
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      });
      final (c, ctl) = await setup(folder: '1AbCdEfGhIjKlMnOp', client: client);
      await ctl.signIn();
      final st = c.read(driveControllerProvider);
      expect(st.email, 'toi@example.com');
      expect(st.remotes!.single.name, 'n5_sample_v1.0.0.jpack');
      expect(st.error, isNull);
    });

    test('lỗi cấu hình đăng nhập hiển thị tiếng Việt; huỷ đăng nhập không phải lỗi', () async {
      final (c, ctl) = await setup(auth: FakeAuth(signInError: const DriveAuthException('Chưa cấu hình đăng nhập Google')));
      await ctl.signIn();
      expect(c.read(driveControllerProvider).error, contains('Chưa cấu hình'));
      expect(c.read(driveControllerProvider).signedIn, isFalse);

      final (c2, ctl2) = await setup(auth: FakeAuth(signInResult: null));
      await ctl2.signIn();
      expect(c2.read(driveControllerProvider).error, isNull);
      expect(c2.read(driveControllerProvider).signedIn, isFalse);
    });

    test('refresh khi chưa có Folder ID hoặc lỗi mạng → thông báo, không crash', () async {
      final (c, ctl) = await setup();
      await ctl.signIn();
      await ctl.refresh();
      expect(c.read(driveControllerProvider).error, contains('Folder ID'));

      final (c2, ctl2) = await setup(folder: '1AbCdEfGhIjKlMnOp', client: MockClient((r) async => throw const SocketException('x')));
      await ctl2.signIn();
      expect(c2.read(driveControllerProvider).error, contains('kết nối mạng'));
    });

    test('đăng xuất xoá phiên và danh sách', () async {
      final (c, ctl) = await setup();
      await ctl.signIn();
      await ctl.signOut();
      expect(c.read(driveControllerProvider).signedIn, isFalse);
    });
  });
}

/// Nguồn giả: "tải" = sao chép file có sẵn vào cache (mô phỏng file tạm do nguồn tạo).
class _OneFileSource implements PackSource {
  _OneFileSource(this.files);
  final Map<String, File> files;
  final downloaded = <File>[];

  @override
  Future<List<RemotePack>> list() async => const [];

  @override
  Future<File> download(RemotePack pack, {ProgressCallback? onProgress, CancelToken? cancel}) async {
    final src = files[pack.id]!;
    final tmp = File('${src.parent.path}/dl_${downloaded.length}_${pack.id}.jpack')..writeAsBytesSync(src.readAsBytesSync());
    downloaded.add(tmp);
    onProgress?.call(1, 1);
    return tmp;
  }
}

class _CancellableSource implements PackSource {
  _CancellableSource(this.onStart);
  final void Function() onStart;

  @override
  Future<List<RemotePack>> list() async => const [];

  @override
  Future<File> download(RemotePack pack, {ProgressCallback? onProgress, CancelToken? cancel}) async {
    onStart();
    if (cancel?.isCancelled ?? false) throw const OperationCancelled();
    throw StateError('lẽ ra phải bị huỷ');
  }
}
