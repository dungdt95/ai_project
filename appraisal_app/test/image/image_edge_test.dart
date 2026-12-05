import 'dart:convert';
import 'dart:typed_data';

import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/core/image/image_quality.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../helpers/image_fixtures.dart';

img.Image decode(Uint8List bytes) => img.decodeJpg(bytes)!;

/// Kết quả phải ghi được vào DB (jsonEncode không nhận NaN/Infinity).
void expectSerializable(ImageQuality q) {
  expect(q.sharpness.isFinite, isTrue, reason: 'sharpness=${q.sharpness}');
  expect(q.brightness.isFinite, isTrue, reason: 'brightness=${q.brightness}');
  expect(
    q.overexposedRatio.isFinite,
    isTrue,
    reason: 'overexposedRatio=${q.overexposedRatio}',
  );
  jsonEncode(q.toJson());
}

void main() {
  group('kích thước cực đoan', () {
    test('ảnh 1x1 xử lý được, đủ số liệu hữu hạn và cảnh báo độ phân giải', () {
      final out = processPickedPhotoSync(
        ImageFixtures.png(img.Image(width: 1, height: 1)),
      );
      expect(out.width, 1);
      expect(out.height, 1);
      expect(out.quality.issues, contains(ImageIssue.lowResolution));
      expectSerializable(out.quality);
      expect(decode(out.bytes).width, 1);
    });

    test(
      'ảnh dài 4000x100: thu về 2048 rộng, giữ tỉ lệ, đo được chất lượng',
      () {
        final out = processPickedPhotoSync(
          ImageFixtures.jpg(ImageFixtures.checker(width: 4000, height: 100)),
        );
        expect(out.width, 2048);
        expect(out.height, inInclusiveRange(50, 52));
        expect(out.quality.shortSide, 100);
        expect(out.quality.issues, contains(ImageIssue.lowResolution));
        expectSerializable(out.quality);
      },
    );

    test('ảnh dài dọc 100x4000', () {
      final out = processPickedPhotoSync(
        ImageFixtures.jpg(ImageFixtures.checker(width: 100, height: 4000)),
      );
      expect(out.height, 2048);
      expect(out.width, inInclusiveRange(50, 52));
      expectSerializable(out.quality);
    });

    for (final size in [(6000, 2), (10000, 1), (1, 10000), (3000, 3)]) {
      test('ảnh siêu dẹt ${size.$1}x${size.$2} không ném lỗi lạ và số liệu '
          'chất lượng ghi được vào DB', () {
        final src = ImageFixtures.png(
          ImageFixtures.checker(width: size.$1, height: size.$2, cell: 1),
        );
        final ProcessedPhoto out;
        try {
          out = processPickedPhotoSync(src);
        } on ImageProcessingException {
          return; // từ chối có kiểm soát cũng chấp nhận
        }
        expect(out.width, greaterThan(0));
        expect(out.height, greaterThan(0));
        expectSerializable(out.quality);
        expect(decode(out.bytes).width, out.width);
      });
    }

    test('assessDecodedImage trên ảnh 5000x1 cho số liệu hữu hạn', () {
      expectSerializable(assessDecodedImage(img.Image(width: 5000, height: 1)));
    });

    test('đúng 2048px không bị thu nhỏ, 2049px bị thu về 2048', () {
      final a = processPickedPhotoSync(
        ImageFixtures.jpg(ImageFixtures.checker(width: 2048, height: 500)),
      );
      expect(a.width, 2048);
      final b = processPickedPhotoSync(
        ImageFixtures.jpg(ImageFixtures.checker(width: 2049, height: 500)),
      );
      expect(b.width, 2048);
    });

    test('ảnh vuông lớn bị giới hạn cả hai cạnh', () {
      final out = processPickedPhotoSync(
        ImageFixtures.jpg(ImageFixtures.checker(width: 3000, height: 3000)),
      );
      expect((out.width, out.height), (2048, 2048));
    });
  });

  group('PNG có alpha', () {
    img.Image alphaImage({int alpha = 0}) {
      final image = img.Image(width: 900, height: 900, numChannels: 4);
      for (final p in image) {
        p.setRgba(200, 30, 30, alpha);
      }
      return image;
    }

    test('PNG trong suốt hoàn toàn: xuất JPEG hợp lệ, không lỗi', () {
      final out = processPickedPhotoSync(ImageFixtures.png(alphaImage()));
      expect(out.bytes.sublist(0, 2), [0xFF, 0xD8]);
      final back = decode(out.bytes);
      expect((back.width, back.height), (900, 900));
      expectSerializable(out.quality);
    });

    test('PNG bán trong suốt và đục hoàn toàn đều xử lý được', () {
      for (final a in [128, 255]) {
        final out = processPickedPhotoSync(
          ImageFixtures.png(alphaImage(alpha: a)),
        );
        expectSerializable(out.quality);
        expect(decode(out.bytes).width, 900);
      }
    });

    test('ảnh gửi AI từ nguồn có alpha cũng ra JPEG', () {
      final out = prepareForAiSync(ImageFixtures.png(alphaImage()));
      expect(out.sublist(0, 2), [0xFF, 0xD8]);
    });
  });

  group('hướng EXIF', () {
    // Ảnh 1200x900 (ngang); orientation 5-8 hoán đổi cạnh, 1-4 giữ nguyên.
    final expected = {
      1: (1200, 900),
      2: (1200, 900),
      3: (1200, 900),
      4: (1200, 900),
      5: (900, 1200),
      6: (900, 1200),
      7: (900, 1200),
      8: (900, 1200),
    };
    for (final e in expected.entries) {
      test('orientation ${e.key} → ${e.value.$1}x${e.value.$2}, shortSide đúng '
          'theo ảnh đã xoay, EXIF bị xoá', () {
        final out = processPickedPhotoSync(
          ImageFixtures.jpgWithGps(ImageFixtures.checker(), orientation: e.key),
        );
        expect((out.width, out.height), e.value);
        expect(out.quality.shortSide, 900);
        final back = decode(out.bytes);
        expect(back.exif.gpsIfd.isEmpty, isTrue);
        expect(back.exif.imageIfd.hasOrientation, isFalse);
      });
    }

    test(
      'orientation 6 + ảnh lớn: xoay trước rồi mới thu nhỏ theo cạnh dài',
      () {
        final out = processPickedPhotoSync(
          ImageFixtures.jpgWithGps(
            ImageFixtures.checker(width: 3000, height: 1000, cell: 20),
            orientation: 6,
          ),
        );
        expect(out.height, 2048);
        expect(out.width, inInclusiveRange(680, 685));
      },
    );

    test('orientation ngoài phạm vi (0, 99) không làm hỏng ảnh', () {
      for (final o in [0, 99]) {
        final out = processPickedPhotoSync(
          ImageFixtures.jpgWithGps(ImageFixtures.checker(), orientation: o),
        );
        expect(out.width, 1200);
        expect(out.height, 900);
      }
    });

    test('prepareForAi cũng áp hướng EXIF và xoá GPS', () {
      final out = prepareForAiSync(
        ImageFixtures.jpgWithGps(ImageFixtures.checker(), orientation: 8),
      );
      final back = decode(out);
      expect((back.width, back.height), (900, 1200));
      expect(back.exif.gpsIfd.isEmpty, isTrue);
    });
  });

  group('dữ liệu rác', () {
    final good = ImageFixtures.jpg(
      ImageFixtures.checker(width: 800, height: 600),
    );
    final cases = <String, Uint8List>{
      'rỗng': Uint8List(0),
      '1 byte': Uint8List.fromList([0xFF]),
      'chỉ SOI JPEG': Uint8List.fromList([0xFF, 0xD8, 0xFF]),
      'văn bản': Uint8List.fromList(utf8.encode('đây không phải ảnh')),
      'chữ ký PNG rồi hết': Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
      ]),
      'toàn số 0': Uint8List(4096),
    };
    for (final e in cases.entries) {
      test('processPickedPhotoSync(${e.key}) → ImageProcessingException', () {
        expect(
          () => processPickedPhotoSync(e.value),
          throwsA(isA<ImageProcessingException>()),
        );
      });
      test('prepareForAiSync(${e.key}) → ImageProcessingException', () {
        expect(
          () => prepareForAiSync(e.value),
          throwsA(isA<ImageProcessingException>()),
        );
      });
      test('assessImageBytesSync(${e.key}) → FormatException tiếng Việt', () {
        expect(
          () => assessImageBytesSync(e.value),
          throwsA(
            isA<FormatException>().having(
              (x) => x.message,
              'message',
              contains('Không đọc được ảnh'),
            ),
          ),
        );
      });
    }

    test('JPEG bị cắt cụt giữa chừng: không ném lỗi ngoài ý muốn', () {
      final cut = good.sublist(0, good.length ~/ 2);
      try {
        final out = processPickedPhotoSync(cut);
        expectSerializable(out.quality);
      } on ImageProcessingException {
        // từ chối có kiểm soát
      }
    });

    test('JPEG hỏng phần thân (đảo byte) vẫn chỉ ném lỗi có kiểm soát', () {
      final broken = Uint8List.fromList(good);
      for (var i = 200; i < broken.length - 2; i += 7) {
        broken[i] = 0xFF - broken[i];
      }
      try {
        processPickedPhotoSync(broken);
      } on ImageProcessingException {
        // chấp nhận
      }
    });

    test('ImageProcessor (isolate) chuyển đúng ImageProcessingException về UI isolate', () async {
      await expectLater(
        const ImageProcessor().processPickedPhoto(
          Uint8List.fromList([1, 2, 3]),
        ),
        throwsA(
          isA<ImageProcessingException>().having(
            (e) => e.message,
            'message',
            contains('Không đọc được ảnh'),
          ),
        ),
      );
      await expectLater(
        const ImageProcessor().prepareForAi(Uint8List(0)),
        throwsA(isA<ImageProcessingException>()),
      );
    });
  });

  group('chất lượng: độ sáng/độ nét ở biên', () {
    test('ảnh đen hoàn toàn: tooDark, không bị gắn "mờ", số liệu hữu hạn', () {
      final q = assessDecodedImage(
        ImageFixtures.checker(low: 0, high: 0, width: 800, height: 800),
      );
      expect(q.issues, [ImageIssue.tooDark]);
      expectSerializable(q);
    });

    test('ảnh trắng hoàn toàn: overexposed + blurry (không có chi tiết)', () {
      final q = assessDecodedImage(
        ImageFixtures.checker(low: 255, high: 255, width: 800, height: 800),
      );
      expect(
        q.issues,
        containsAll([ImageIssue.overexposed, ImageIssue.blurry]),
      );
      expect(q.overexposedRatio, closeTo(1, 1e-9));
    });

    test('ảnh xám trơn độ sáng vừa: blurry, không tooDark', () {
      final q = assessDecodedImage(
        ImageFixtures.checker(low: 128, high: 128, width: 800, height: 800),
      );
      expect(q.issues, [ImageIssue.blurry]);
    });

    test('ảnh xám 3x3 (kích thước nhỏ nhất có Laplacian)', () {
      final q = assessDecodedImage(img.Image(width: 3, height: 3));
      expectSerializable(q);
    });

    test('toJson/fromJson của kết quả giữ nguyên cảnh báo', () {
      final q = assessDecodedImage(ImageFixtures.dark());
      final back = ImageQuality.fromJson(jsonDecode(jsonEncode(q.toJson())));
      expect(back.issues, q.issues);
      expect(back.shortSide, q.shortSide);
    });
  });
}
