import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/utils/meter_label.dart';

void main() {
  group('normalizeMeterLabel', () {
    test('bỏ khoảng trắng, viết hoa', () {
      expect(normalizeMeterLabel('T2 - 2'), 'T2-2');
      expect(normalizeMeterLabel(' t2-1 '), 'T2-1');
      expect(normalizeMeterLabel('t 6 – 2'), 'T6-2'); // gạch en-dash
      expect(normalizeMeterLabel(null), '');
      expect(normalizeMeterLabel('   '), '');
    });
  });

  group('suggestMeterLabel', () {
    test('{tầng}0{n} -> T{tầng}-{n}, riêng 101 -> T1', () {
      expect(suggestMeterLabel('101'), 'T1');
      expect(suggestMeterLabel('102'), 'T1-2');
      expect(suggestMeterLabel('201'), 'T2-1');
      expect(suggestMeterLabel('502'), 'T5-2');
      expect(suggestMeterLabel('601'), 'T6-1'); // gợi ý; thực tế T6-2
    });
    test('không khớp dạng -> null', () {
      expect(suggestMeterLabel('P.A'), isNull);
      expect(suggestMeterLabel('1001'), isNull);
      expect(suggestMeterLabel('210'), isNull);
      expect(suggestMeterLabel(''), isNull);
      expect(suggestMeterLabel(null), isNull);
    });
  });

  group('matchRoomByLabel với dữ liệu thật (ground truth 2026-11)', () {
    final gt = jsonDecode(
            File('docs/meter_samples/elec_2026_11_ground_truth.json')
                .readAsStringSync()) as Map<String, dynamic>;
    final samples = (gt['samples'] as List).cast<Map<String, dynamic>>();

    // Nhãn chủ nhà: gợi ý theo số phòng, riêng 601 đã sửa tay thành T6-2.
    final rooms = [
      for (final s in samples)
        Room(
          id: int.parse(s['room'] as String),
          roomNumber: s['room'] as String,
          baseRent: 1,
          meterLabel: s['room'] == '601'
              ? 'T6-2'
              : suggestMeterLabel(s['room'] as String),
        ),
    ];

    test('mọi nhãn trong bộ ảnh mẫu khớp đúng phòng', () {
      expect(samples, hasLength(10));
      for (final s in samples) {
        final found = matchRoomByLabel<Room>(
            s['label'] as String, rooms, (r) => r.meterLabel);
        expect(found?.roomNumber, s['room'], reason: 'nhãn ${s['label']}');
      }
    });

    test('T2 - 2 (AI trả có khoảng trắng) -> T2-2 -> phòng 202', () {
      expect(
          matchRoomByLabel<Room>('T2 - 2', rooms, (r) => r.meterLabel)
              ?.roomNumber,
          '202');
    });

    test('phòng 601 có nhãn T6-2 khớp nhãn T6-2', () {
      expect(
          matchRoomByLabel<Room>('T6-2', rooms, (r) => r.meterLabel)
              ?.roomNumber,
          '601');
      expect(
          matchRoomByLabel<Room>('t6 -2', rooms, (r) => r.meterLabel)
              ?.roomNumber,
          '601');
    });

    test('nhãn lạ / rỗng / trùng nhiều phòng -> null', () {
      expect(
          matchRoomByLabel<Room>('T9-9', rooms, (r) => r.meterLabel), isNull);
      expect(matchRoomByLabel<Room>('', rooms, (r) => r.meterLabel), isNull);
      expect(matchRoomByLabel<Room>(null, rooms, (r) => r.meterLabel), isNull);
      final dup = [
        Room(id: 1, roomNumber: 'A', baseRent: 1, meterLabel: 'T1'),
        Room(id: 2, roomNumber: 'B', baseRent: 1, meterLabel: 't1'),
      ];
      expect(matchRoomByLabel<Room>('T1', dup, (r) => r.meterLabel), isNull);
    });
  });

  test('Room.meterLabel đi qua toMap/fromMap/copyWith', () {
    final r = Room(roomNumber: '201', baseRent: 1, meterLabel: 'T2-1');
    expect(Room.fromMap({...r.toMap(), 'id': 1}).meterLabel, 'T2-1');
    expect(r.copyWith(meterLabel: 'T2-2').meterLabel, 'T2-2');
    expect(r.copyWith(clearMeterLabel: true).meterLabel, isNull);
    expect(
        Room.fromMap({'room_number': '1', 'base_rent': 1}).meterLabel, isNull);
  });
}
