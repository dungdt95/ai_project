// Đánh giá đọc số công tơ điện qua ảnh bằng CHÍNH MeterOcrService/GeminiClient
// của app (không phải unit test, gọi mạng thật, cần API key).
//
// Chạy (trong thư mục quanlynhatro/):
//   export GEMINI_API_KEY=$(tr -d ' \r\n' < key)      # bash
//   dart run tool/eval_meter_ocr.dart [ground_truth.json] [model1,model2,...]
//
// - Key chỉ đọc từ biến môi trường GEMINI_API_KEY, không bao giờ in ra.
// - Mặc định: docs/meter_samples/elec_2026_11_ground_truth.json và chuỗi model
//   dự phòng mặc định của app (kDefaultGeminiModels).
// - Thoát mã 0 nếu đúng >= 9/10 (ngưỡng nghiệm thu), ngược lại mã 1.
import 'dart:convert';
import 'dart:io';

import 'package:quanlynhatro/services/ai/gemini_client.dart';
import 'package:quanlynhatro/services/ai/meter_ocr_service.dart';
import 'package:quanlynhatro/utils/meter_label.dart';

Future<void> main(List<String> args) async {
  final key = (Platform.environment['GEMINI_API_KEY'] ?? '').trim();
  if (key.isEmpty) {
    stderr.writeln('Thiếu biến môi trường GEMINI_API_KEY.');
    exit(2);
  }
  final gtPath = args.isNotEmpty
      ? args[0]
      : 'docs/meter_samples/elec_2026_11_ground_truth.json';
  final models = args.length > 1
      ? args[1].split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
      : kDefaultGeminiModels;

  final gt = jsonDecode(File(gtPath).readAsStringSync()) as Map<String, dynamic>;
  final dir = gt['image_dir'] as String;
  final samples = (gt['samples'] as List).cast<Map<String, dynamic>>();

  final client = GeminiClient();
  final svc = MeterOcrService(client: client, apiKey: key, models: models);
  stdout.writeln('Chuỗi model: ${models.join(' -> ')}');
  stdout.writeln('Ảnh: $dir (${samples.length} ảnh)\n');

  var ok = 0, labelOk = 0, failed = 0;
  final usedModels = <String, int>{};
  for (final s in samples) {
    final label = s['label'] as String;
    final expected = s['reading'] as int;
    final file = File('$dir/${s['file']}');
    final sw = Stopwatch()..start();
    try {
      final bytes = await compressMeterImage(file.readAsBytesSync());
      final r = await svc.readMeter(bytes, MeterType.electric);
      final good = r.reading == expected;
      final lbGood = normalizeMeterLabel(label) == (r.roomLabel ?? '');
      if (good) ok++;
      if (lbGood) labelOk++;
      usedModels[r.model ?? '?'] = (usedModels[r.model ?? '?'] ?? 0) + 1;
      stdout.writeln('${label.padRight(5)} gt=${expected.toString().padLeft(5)} '
          'ai=${r.reading.toString().padLeft(5)} ${good ? 'OK ' : 'SAI'} '
          'conf=${r.confidence} nhan=${r.roomLabel}${lbGood ? '' : ' (SAI NHAN)'} '
          'model=${r.model} ${sw.elapsedMilliseconds}ms'
          '${r.hasWarnings ? ' CANH_BAO=${r.warnings.length}' : ''}'
          '${r.note == null ? '' : ' note=${r.note}'}');
    } on GeminiException catch (e) {
      failed++;
      stdout.writeln('${label.padRight(5)} LỖI ${e.kind.name}: ${e.message} '
          '${sw.elapsedMilliseconds}ms');
      if (e.kind == GeminiErrorKind.invalidKey) break;
    }
  }
  client.close();

  stdout.writeln('\n=> đúng $ok/${samples.length}, nhãn đúng $labelOk/${samples.length}, '
      'lỗi gọi $failed. Model đã trả lời: $usedModels');
  exit(ok >= 9 ? 0 : 1);
}
