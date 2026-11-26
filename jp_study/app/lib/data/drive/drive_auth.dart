import 'package:google_sign_in/google_sign_in.dart';

/// Quyền cần: đọc gói do người dùng upload từ PC (`drive.readonly`) + ghi backup (`drive.file`, M5).
const driveScopes = [
  'https://www.googleapis.com/auth/drive.readonly',
  'https://www.googleapis.com/auth/drive.file',
];

/// Web client ID (OAuth "Web application") — google_sign_in v7 trên Android cần làm `serverClientId`.
/// Truyền khi build: `--dart-define=GOOGLE_SERVER_CLIENT_ID=xxxx.apps.googleusercontent.com`,
/// hoặc nhập trong màn hình Google Drive của app (xem docs/GOOGLE_CLOUD_SETUP.md). Không phải bí mật.
const defaultServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

class DriveAccount {
  const DriveAccount({required this.email});
  final String email;
}

/// Lỗi đăng nhập/cấp quyền; [message] là tiếng Việt hiển thị trực tiếp.
class DriveAuthException implements Exception {
  const DriveAuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Bọc đăng nhập Google để logic Drive test được bằng bản giả (DEV_RULES §2.5).
abstract interface class DriveAuth {
  DriveAccount? get current;

  /// Đăng nhập có giao diện. `null` nếu người dùng huỷ.
  Future<DriveAccount?> signIn();

  /// Khôi phục phiên không hiện giao diện. `null` nếu không thể.
  Future<DriveAccount?> trySilent();

  /// Access token còn hạn cho [driveScopes]. Ném [DriveAuthException] nếu chưa đăng nhập/chưa cấp quyền.
  Future<String> accessToken();

  Future<void> signOut();
}

/// Cài đặt thật dựa trên google_sign_in v7. Chưa kiểm chứng được trên máy thật (xem báo cáo).
class GoogleDriveAuth implements DriveAuth {
  GoogleDriveAuth({required this.serverClientId});

  /// Đọc lười tại lần khởi tạo đầu tiên (người dùng có thể nhập trong app trước khi đăng nhập).
  final String Function() serverClientId;

  Future<void>? _init;
  GoogleSignInAccount? _account;

  @override
  DriveAccount? get current => _account == null ? null : DriveAccount(email: _account!.email);

  Future<void> _ensureInit() {
    return _init ??= () async {
      final id = serverClientId();
      await GoogleSignIn.instance.initialize(serverClientId: id.isEmpty ? null : id);
    }();
  }

  String _describe(GoogleSignInException e) {
    switch (e.code) {
      case GoogleSignInExceptionCode.clientConfigurationError:
      case GoogleSignInExceptionCode.providerConfigurationError:
        return 'Chưa cấu hình đăng nhập Google (OAuth client / SHA-1 / Web client ID). '
            'Xem docs/GOOGLE_CLOUD_SETUP.md. (${e.description ?? e.code.name})';
      case GoogleSignInExceptionCode.uiUnavailable:
        return 'Không mở được màn hình đăng nhập Google.';
      default:
        return 'Đăng nhập Google thất bại: ${e.description ?? e.code.name}';
    }
  }

  @override
  Future<DriveAccount?> signIn() async {
    try {
      await _ensureInit();
      final account = await GoogleSignIn.instance.authenticate(scopeHint: driveScopes);
      await account.authorizationClient.authorizeScopes(driveScopes);
      _account = account;
      return current;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw DriveAuthException(_describe(e));
    } catch (e) {
      throw DriveAuthException('Đăng nhập Google thất bại: $e');
    }
  }

  @override
  Future<DriveAccount?> trySilent() async {
    try {
      await _ensureInit();
      final account = await GoogleSignIn.instance.attemptLightweightAuthentication();
      if (account == null) return null;
      _account = account;
      return current;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> accessToken() async {
    final account = _account;
    if (account == null) throw const DriveAuthException('Chưa đăng nhập Google. Hãy đăng nhập trước.');
    try {
      final authz = await account.authorizationClient.authorizeScopes(driveScopes);
      return authz.accessToken;
    } on GoogleSignInException catch (e) {
      throw DriveAuthException(_describe(e));
    } catch (e) {
      throw DriveAuthException('Không lấy được quyền truy cập Drive (có thể đã hết hạn, hãy đăng nhập lại): $e');
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _ensureInit();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // bỏ qua: dù lỗi vẫn coi như đã đăng xuất cục bộ
    }
    _account = null;
  }
}
