import 'package:cooking_app/core/utils/voice_command.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Matcher timer(int? seconds) =>
      isA<StartTimerCommand>().having((c) => c.seconds, 'seconds', seconds);

  group('điều hướng', () {
    final next = isA<NextStepCommand>();
    final previous = isA<PreviousStepCommand>();
    final repeat = isA<RepeatStepCommand>();

    test('next, có dấu và không dấu', () {
      for (final s in [
        'tiếp',
        'Tiếp theo',
        'tiep theo',
        'bước sau',
        'buoc sau',
        'xong rồi',
        'sang bước',
        'Xong',
      ]) {
        expect(parseVoiceCommand(s), next, reason: s);
      }
    });

    test('previous', () {
      for (final s in ['quay lại', 'Lùi lại', 'bước trước', 'quay lai']) {
        expect(parseVoiceCommand(s), previous, reason: s);
      }
    });

    test('repeat', () {
      for (final s in ['đọc lại', 'nhắc lại', 'lặp lại', 'doc lai']) {
        expect(parseVoiceCommand(s), repeat, reason: s);
      }
    });

    test('"quay lại bước trước" là previous, không phải next', () {
      expect(parseVoiceCommand('quay lại bước trước'), previous);
    });
  });

  group('hẹn giờ', () {
    test('số bằng chữ số', () {
      expect(parseVoiceCommand('hẹn giờ 5 phút'), timer(300));
      expect(parseVoiceCommand('hen gio 15 phut'), timer(900));
      expect(parseVoiceCommand('đặt giờ 10 phút'), timer(600));
      expect(parseVoiceCommand('bấm giờ 5phút'), timer(300));
    });

    test('số bằng chữ: một..mười, mười lăm, hai mươi, ba mươi', () {
      expect(parseVoiceCommand('hẹn giờ một phút'), timer(60));
      expect(parseVoiceCommand('hẹn giờ hai phút'), timer(120));
      expect(parseVoiceCommand('hẹn giờ năm phút'), timer(300));
      expect(parseVoiceCommand('hẹn giờ mười phút'), timer(600));
      expect(parseVoiceCommand('hẹn giờ mười lăm phút'), timer(900));
      expect(parseVoiceCommand('hen gio hai muoi phut'), timer(1200));
      expect(parseVoiceCommand('hẹn giờ ba mươi phút'), timer(1800));
      expect(parseVoiceCommand('hẹn giờ hai mươi lăm phút'), timer(1500));
    });

    test('đơn vị giây / không nói đơn vị / giờ', () {
      expect(parseVoiceCommand('hẹn giờ 30 giây'), timer(30));
      expect(parseVoiceCommand('hẹn giờ ba mươi giây'), timer(30));
      expect(parseVoiceCommand('hẹn giờ 5'), timer(300));
      expect(parseVoiceCommand('hẹn giờ một tiếng'), timer(3600));
    });

    test('không có số -> dùng thời lượng của bước (seconds null)', () {
      expect(parseVoiceCommand('hẹn giờ'), timer(null));
      expect(parseVoiceCommand('bấm giờ giúp tôi'), timer(null));
    });

    test('số vô lý (0 hoặc quá 6 giờ) -> không dùng số đó', () {
      expect(parseVoiceCommand('hẹn giờ 0 phút'), timer(null));
      expect(parseVoiceCommand('hẹn giờ 9999 phút'), timer(null));
    });
  });

  group('hỏi AI', () {
    test('câu tự do -> askAi giữ nguyên câu gốc', () {
      final c = parseVoiceCommand('  Thịt kho bị mặn thì cứu sao? ');
      expect(c, isA<AskAiCommand>());
      expect((c as AskAiCommand).text, 'Thịt kho bị mặn thì cứu sao?');
    });

    test('câu hỏi dài có chứa "xong"/"tiếp" không bị hiểu là điều hướng', () {
      expect(
        parseVoiceCommand('làm sao biết thịt đã chín xong chưa nhỉ'),
        isA<AskAiCommand>(),
      );
    });

    test('chuỗi rỗng -> askAi rỗng, không ném lỗi', () {
      final c = parseVoiceCommand('   ');
      expect(c, isA<AskAiCommand>());
      expect((c as AskAiCommand).text, isEmpty);
    });
  });
}
