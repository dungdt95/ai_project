import 'package:appraisal_app/core/platform/link_opener.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// `UrlLauncherOpener` chỉ mở http/https; mọi lỗi nền tảng thành `false`, không ném ra.
/// Kênh `plugins.flutter.io/url_launcher` được giả để không mở trình duyệt thật.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final launched = <String>[];
  Object? Function(MethodCall call) handler = (_) => true;

  setUp(() {
    launched.clear();
    handler = (_) => true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'launch') {
            final args = call.arguments;
            if (args is Map) launched.add('${args['url']}');
          }
          return handler(call);
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  const opener = UrlLauncherOpener();

  group('chỉ chấp nhận http/https', () {
    for (final url in [
      'javascript:alert(1)',
      'JavaScript:alert(1)',
      'file:///sdcard/a.jpg',
      'content://media/external/images/1',
      'data:text/html;base64,PHNjcmlwdD4=',
      'intent://scan/#Intent;scheme=zxing;end',
      'market://details?id=com.x',
      'tel:+84123456789',
      'sms:+84123456789',
      'mailto:a@b.vn',
      'ftp://files.vn/a',
      'vbscript:msgbox(1)',
      'about:blank',
      '//cdn.vn/a',
      'shop.vn/a',
      'https://',
      'http:///thieu-host',
      '',
      '   ',
    ]) {
      test(
        'từ chối ${url.isEmpty ? '(rỗng)' : '"$url"'} và không gọi nền tảng',
        () async {
          expect(await opener.open(url), isFalse);
          expect(launched, isEmpty);
        },
      );
    }

    for (final url in [
      'https://shop.vn/a?b=1#c',
      'http://shop.vn',
      'HTTPS://Shop.VN/A',
      'https://shop.vn:8443/x',
      'https://xn--c-6ha.vn/ao-khoac', // tên miền punycode
    ]) {
      test('mở "$url"', () async {
        expect(await opener.open(url), isTrue);
        expect(launched, hasLength(1));
      });
    }

    test('cắt khoảng trắng hai đầu rồi mới kiểm tra scheme', () async {
      expect(await opener.open('  https://shop.vn/x \n'), isTrue);
      expect(launched.single, startsWith('https://shop.vn/x'));
    });
  });

  group('lỗi nền tảng không làm crash', () {
    test('nền tảng trả false (không có trình duyệt) → false', () async {
      handler = (_) => false;
      expect(await opener.open('https://shop.vn'), isFalse);
      expect(launched, hasLength(1));
    });

    test('PlatformException → false, không ném', () async {
      handler = (_) => throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
      expect(await opener.open('https://shop.vn'), isFalse);
    });

    test('kênh chưa đăng ký (MissingPluginException) → false', () async {
      handler = (_) => throw MissingPluginException();
      expect(await opener.open('https://shop.vn'), isFalse);
    });

    test('nền tảng ném lỗi lạ → false', () async {
      handler = (_) => throw StateError('boom');
      expect(await opener.open('https://shop.vn'), isFalse);
    });
  });
}
