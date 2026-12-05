import 'dart:typed_data';

import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../helpers/image_fixtures.dart';

img.Image decode(Uint8List bytes) => img.decodeJpg(bytes)!;

void main() {
  test('fixture có GPS thật sự chứa GPS (kiểm tra tiền đề)', () {
    final src = ImageFixtures.jpgWithGps(ImageFixtures.checker());
    final decoded = decode(src);
    expect(decoded.exif.gpsIfd.gpsLatitude, closeTo(10.76, 0.01));
    expect(decoded.exif.imageIfd.make, 'TestCam');
  });

  group('lưu trữ (≤ 2048px, JPEG 85, không EXIF)', () {
    test('xoá toàn bộ EXIF kể cả GPS', () {
      final src = ImageFixtures.jpgWithGps(ImageFixtures.checker());
      final out = processPickedPhotoSync(src);
      final decoded = decode(out.bytes);
      expect(decoded.exif.isEmpty, isTrue);
      expect(decoded.exif.gpsIfd.gpsLatitude, isNull);
      expect(decoded.exif.gpsIfd.gpsLongitude, isNull);
      expect(decoded.exif.imageIfd.make, isNull);
    });

    test('ảnh lớn bị thu nhỏ về 2048px, giữ tỉ lệ', () {
      final out = processPickedPhotoSync(
        ImageFixtures.jpg(
          ImageFixtures.checker(width: 3000, height: 2000, cell: 40),
        ),
      );
      expect(out.width, 2048);
      expect(out.height, closeTo(2048 * 2 / 3, 1));
      final decoded = decode(out.bytes);
      expect(decoded.width, 2048);
      expect(decoded.height, out.height);
    });

    test('ảnh dọc: cạnh dài (cao) là cạnh bị giới hạn', () {
      final out = processPickedPhotoSync(
        ImageFixtures.jpg(
          ImageFixtures.checker(width: 2000, height: 3000, cell: 40),
        ),
      );
      expect(out.height, 2048);
      expect(out.width, closeTo(2048 * 2 / 3, 1));
    });

    test('ảnh nhỏ không bị phóng to', () {
      final out = processPickedPhotoSync(
        ImageFixtures.jpg(ImageFixtures.lowRes()),
      );
      expect(out.width, 600);
      expect(out.height, 400);
    });

    test('áp hướng EXIF trước khi xoá (ảnh không bị nằm ngang)', () {
      // orientation 6 = xoay 90° theo chiều kim đồng hồ: ảnh 1200x900 → 900x1200.
      final src = ImageFixtures.jpgWithGps(
        ImageFixtures.checker(),
        orientation: 6,
      );
      final out = processPickedPhotoSync(src);
      expect(out.width, 900);
      expect(out.height, 1200);
      expect(decode(out.bytes).exif.imageIfd.hasOrientation, isFalse);
    });

    test('đo chất lượng kèm theo (ảnh mờ bị gắn cảnh báo)', () {
      final out = processPickedPhotoSync(
        ImageFixtures.jpg(ImageFixtures.blurry()),
      );
      expect(out.quality.hasIssues, isTrue);
      final sharp = processPickedPhotoSync(
        ImageFixtures.jpg(ImageFixtures.sharp()),
      );
      expect(sharp.quality.hasIssues, isFalse);
    });

    test('đọc được cả PNG và xuất ra JPEG', () {
      final out = processPickedPhotoSync(
        ImageFixtures.png(ImageFixtures.checker(width: 800, height: 800)),
      );
      expect(out.bytes.sublist(0, 2), [0xFF, 0xD8]);
    });

    test('byte rác → ImageProcessingException tiếng Việt', () {
      expect(
        () => processPickedPhotoSync(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(
          isA<ImageProcessingException>().having(
            (e) => e.message,
            'message',
            contains('Không đọc được ảnh'),
          ),
        ),
      );
    });
  });

  group('ảnh gửi AI (≤ 1600px, JPEG 80, không EXIF)', () {
    test('thu nhỏ về 1600px và không còn EXIF', () {
      final stored = processPickedPhotoSync(
        ImageFixtures.jpgWithGps(
          ImageFixtures.checker(width: 3000, height: 2000, cell: 40),
        ),
      );
      final ai = prepareForAiSync(stored.bytes);
      final decoded = decode(ai);
      expect(decoded.width, 1600);
      expect(decoded.exif.isEmpty, isTrue);
    });

    test('nén mạnh hơn bản lưu trữ cùng kích thước', () {
      final src = ImageFixtures.jpg(
        ImageFixtures.checker(width: 1200, height: 900, cell: 3),
      );
      final stored = processPickedPhotoSync(src).bytes;
      expect(prepareForAiSync(stored).length, lessThan(stored.length));
    });

    test('ngay cả khi đầu vào còn EXIF GPS cũng bị xoá', () {
      final ai = prepareForAiSync(
        ImageFixtures.jpgWithGps(ImageFixtures.checker()),
      );
      expect(decode(ai).exif.gpsIfd.gpsLatitude, isNull);
    });
  });

  test('ImageProcessor chạy ngoài UI isolate cho kết quả hợp lệ', () async {
    const processor = ImageProcessor();
    final out = await processor.processPickedPhoto(
      ImageFixtures.jpgWithGps(
        ImageFixtures.checker(width: 2600, height: 1800, cell: 40),
      ),
    );
    expect(out.width, 2048);
    expect(decode(out.bytes).exif.isEmpty, isTrue);
    final ai = await processor.prepareForAi(out.bytes);
    expect(decode(ai).width, 1600);
    await expectLater(
      processor.processPickedPhoto(Uint8List.fromList([0, 1])),
      throwsA(isA<ImageProcessingException>()),
    );
  });
}
