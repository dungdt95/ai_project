import 'package:appraisal_app/core/image/image_quality.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../helpers/image_fixtures.dart';

void main() {
  ImageQuality assess(img.Image image) =>
      assessImageBytesSync(ImageFixtures.jpg(image));

  test('ảnh nét, đủ sáng, đủ lớn → không có cảnh báo', () {
    final q = assess(ImageFixtures.sharp());
    expect(q.issues, isEmpty);
    expect(q.sharpness, greaterThan(QualityThresholds.minSharpness * 10));
    expect(q.brightness, closeTo(130, 3));
    expect(q.shortSide, 900);
  });

  test('ảnh mờ gaussian → blurry (và không có cảnh báo khác)', () {
    final q = assess(ImageFixtures.blurry());
    expect(q.issues, [ImageIssue.blurry]);
    expect(q.sharpness, lessThan(QualityThresholds.minSharpness));
  });

  test('ảnh tối → tooDark, không bị gắn thêm "mờ"', () {
    final q = assess(ImageFixtures.dark());
    expect(q.issues, [ImageIssue.tooDark]);
    expect(q.brightness, lessThan(QualityThresholds.minBrightness));
  });

  test('ảnh cháy sáng → overexposed', () {
    final q = assess(ImageFixtures.overexposed());
    expect(q.issues, [ImageIssue.overexposed]);
    expect(
      q.overexposedRatio,
      greaterThan(QualityThresholds.maxOverexposedRatio),
    );
  });

  test('ảnh nét nhưng nhỏ → lowResolution', () {
    final q = assess(ImageFixtures.lowRes());
    expect(q.issues, [ImageIssue.lowResolution]);
    expect(q.shortSide, 400);
  });

  test('làm mờ nhẹ vẫn được coi là nét (tránh cảnh báo nhầm)', () {
    final soft = img.gaussianBlur(ImageFixtures.checker(cell: 40), radius: 3);
    expect(assess(soft).issues, isEmpty);
  });

  test('ảnh nhiều mức độ mờ: phương sai giảm dần', () {
    final base = ImageFixtures.checker(cell: 40);
    final values = [
      for (final r in [1, 4, 8, 14])
        assess(img.gaussianBlur(base, radius: r)).sharpness,
    ];
    for (var i = 1; i < values.length; i++) {
      expect(values[i], lessThan(values[i - 1]));
    }
  });

  test('ảnh rất nhỏ (< 3px) không gây lỗi chia/chỉ số', () {
    final q = assessDecodedImage(img.Image(width: 2, height: 2));
    expect(q.sharpness, 0);
    expect(q.issues, contains(ImageIssue.lowResolution));
  });

  test(
    'ngưỡng biên: ảnh đúng 720px cạnh ngắn không bị coi là phân giải thấp',
    () {
      final q = assessDecodedImage(
        ImageFixtures.checker(width: 960, height: 720),
      );
      expect(q.issues, isNot(contains(ImageIssue.lowResolution)));
      final below = assessDecodedImage(
        ImageFixtures.checker(width: 960, height: 719),
      );
      expect(below.issues, contains(ImageIssue.lowResolution));
    },
  );

  test('ảnh dọc (cao hơn rộng) được thu nhỏ theo cạnh dài', () {
    final q = assess(ImageFixtures.checker(width: 900, height: 1200));
    expect(q.shortSide, 900);
    expect(q.issues, isEmpty);
  });

  test('byte không phải ảnh → FormatException (qua Isolate)', () async {
    await expectLater(
      assessImageQuality(
        ImageFixtures.jpg(img.Image(width: 1, height: 1)).sublist(0, 5),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'assessImageQuality chạy trong isolate cho kết quả như bản đồng bộ',
    () async {
      final bytes = ImageFixtures.jpg(ImageFixtures.sharp());
      final a = await assessImageQuality(bytes);
      final b = assessImageBytesSync(bytes);
      expect(a.sharpness, b.sharpness);
      expect(a.issues, b.issues);
    },
  );
}
