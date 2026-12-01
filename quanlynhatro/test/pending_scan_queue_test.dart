import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/services/ai/meter_ocr_service.dart';
import 'package:quanlynhatro/services/ai/pending_scan_queue.dart';

void main() {
  late String? store;
  late PendingScanQueue q;
  setUp(() {
    store = null;
    q = PendingScanQueue(
        read: () async => store, write: (v) async => store = v);
  });

  PendingScan item(String id, {int? room = 1, int month = 12}) => PendingScan(
        id: id,
        imagePath: 'media/pending/$id.jpg',
        roomId: room,
        meterType: MeterType.electric,
        month: month,
        year: 2026,
        createdAt: DateTime(2026, 12, 1),
      );

  test('thêm, đọc lại, lọc theo tháng, xóa', () async {
    expect(await q.all(), isEmpty);
    await q.add(item('a'));
    await q.add(item('b', room: null)); // chụp hàng loạt chưa biết phòng
    await q.add(item('c', month: 11));
    final all = await q.all();
    expect(all.map((e) => e.id), ['a', 'b', 'c']);
    expect(all[1].roomId, isNull);
    expect(all[0].meterType, MeterType.electric);
    expect((await q.forMonth(12, 2026)).map((e) => e.id), ['a', 'b']);
    await q.remove('a');
    expect((await q.all()).map((e) => e.id), ['b', 'c']);
  });

  test('dữ liệu hỏng không làm app lỗi', () async {
    store = 'không phải json';
    expect(await q.all(), isEmpty);
    store = '[{"id":1}, 5]';
    expect(await q.all(), isEmpty);
  });
}
