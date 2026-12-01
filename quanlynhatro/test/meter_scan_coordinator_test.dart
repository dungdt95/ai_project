import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/repositories/settings_repository.dart';
import 'package:quanlynhatro/services/ai/meter_ocr_service.dart';
import 'package:quanlynhatro/services/ai/meter_scan_coordinator.dart';
import 'package:quanlynhatro/services/media_store.dart';

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('qlnt_scan'));
  tearDown(() async => tmp.delete(recursive: true));

  test('chụp lại cùng phòng/tháng tạo file MỚI (tránh cache hiện ảnh cũ)',
      () async {
    final media = MediaStore(root: tmp);
    final c = MeterScanCoordinator(SettingsRepository(), media: media);
    final p1 = await c.saveMeterImage(
        Uint8List.fromList([1, 2, 3]), 5, MeterType.electric, 12, 2026);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    final p2 = await c.saveMeterImage(
        Uint8List.fromList([9, 9]), 5, MeterType.electric, 12, 2026);

    expect(p1, isNot(p2));
    expect(p1, startsWith('media/meters/2026_12/r5_elec_'));
    expect(await (await media.resolve(p1)).readAsBytes(), [1, 2, 3]);
    expect(await (await media.resolve(p2)).readAsBytes(), [9, 9]);
  });

  test('tên file ảnh công tơ theo phòng, loại và thời điểm', () {
    expect(MeterScanCoordinator.meterImageFileName(12, MeterType.water, 42),
        'r12_water_42.jpg');
  });
}
