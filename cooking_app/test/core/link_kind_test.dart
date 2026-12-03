import 'package:cooking_app/core/utils/link_kind.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const yt = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';

  group('YouTube', () {
    test('watch, m., không www, có tham số thừa → chuẩn hoá về watch?v=', () {
      for (final u in [
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
        'https://youtube.com/watch?v=dQw4w9WgXcQ&t=30s&list=PL1',
        'http://m.youtube.com/watch?feature=share&v=dQw4w9WgXcQ',
        'youtube.com/watch?v=dQw4w9WgXcQ',
      ]) {
        final r = classifyLink(u);
        expect(r.kind, LinkKind.youtube, reason: u);
        expect(r.url, yt, reason: u);
      }
    });

    test('youtu.be và shorts', () {
      expect(classifyLink('https://youtu.be/dQw4w9WgXcQ?si=abc').url, yt);
      expect(
        classifyLink('https://youtu.be/dQw4w9WgXcQ').kind,
        LinkKind.youtube,
      );
      final s = classifyLink('https://www.youtube.com/shorts/dQw4w9WgXcQ');
      expect(s.kind, LinkKind.youtube);
      expect(s.url, yt);
    });

    test('trang YouTube không phải video / thiếu id → không hỗ trợ', () {
      for (final u in [
        'https://www.youtube.com/',
        'https://www.youtube.com/@kenhnauan',
        'https://www.youtube.com/playlist?list=PL1',
        'https://www.youtube.com/watch',
        'https://www.youtube.com/watch?v=',
        'https://www.youtube.com/shorts/',
        'https://youtu.be/',
        'https://youtu.be/<script>',
      ]) {
        expect(classifyLink(u).kind, LinkKind.unsupported, reason: u);
      }
    });
  });

  group('không hỗ trợ', () {
    test('TikTok, Facebook, Instagram (kể cả subdomain)', () {
      for (final u in [
        'https://www.tiktok.com/@a/video/123',
        'https://vm.tiktok.com/ZMabc/',
        'https://www.facebook.com/watch?v=1',
        'https://m.facebook.com/reel/1',
        'https://fb.watch/abc',
        'https://www.instagram.com/reel/abc/',
      ]) {
        final r = classifyLink(u);
        expect(r.kind, LinkKind.unsupported, reason: u);
        expect(r.url, isNull);
      }
    });

    test('tên miền chỉ chứa chữ tiktok không bị nhầm', () {
      expect(classifyLink('https://nottiktok.com/a').kind, LinkKind.article);
    });
  });

  group('bài viết', () {
    test('http/https thường, thiếu scheme thì coi là https', () {
      expect(
        classifyLink('https://cooky.vn/cong-thuc/1').kind,
        LinkKind.article,
      );
      expect(classifyLink('http://blog.vn/a?b=1').url, 'http://blog.vn/a?b=1');
      final r = classifyLink('  www.monngon.vn/ca-kho  ');
      expect(r.kind, LinkKind.article);
      expect(r.url, 'https://www.monngon.vn/ca-kho');
    });
  });

  group('không hợp lệ', () {
    test('rỗng, có khoảng trắng, scheme lạ, thiếu tên miền', () {
      for (final u in [
        '',
        '   ',
        'cong thuc ca kho',
        'ftp://a.com/x',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'https://',
        'https://localhost/abc',
        'khongphailink',
      ]) {
        expect(classifyLink(u).kind, LinkKind.invalid, reason: u);
      }
    });
  });
}
