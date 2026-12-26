import 'package:chiahoadon/core/utils/vn_text.dart';
import 'package:chiahoadon/domain/items/item_preset_ranker.dart';
import 'package:chiahoadon/domain/models/bill.dart';
import 'package:chiahoadon/domain/models/bill_item.dart';
import 'package:chiahoadon/domain/models/enums.dart';
import 'package:chiahoadon/domain/models/item_preset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ItemPreset preset(String name, {bool isPinned = false, int sortOrder = 0}) =>
      ItemPreset(
        id: name,
        name: name,
        nameNorm: VnText.normalize(name),
        unitPrice: 30000,
        isPinned: isPinned,
        sortOrder: sortOrder,
        createdAt: 0,
        updatedAt: 0,
      );

  Bill billWithItems(List<BillItem> items) => Bill(
    id: 'b1',
    title: 'Ăn trưa',
    billDate: 0,
    splitType: SplitType.itemized,
    inputMode: InputMode.items,
    createdAt: 0,
    updatedAt: 0,
    items: items,
  );

  group('ItemPresetRanker.countFrequencies', () {
    test('đếm tổng số phần weightNum và mặc định 1 khi participants rỗng', () {
      final bills = [
        billWithItems(const [
          BillItem(
            id: 'i1',
            name: 'Cơm sườn',
            unitPrice: 45000,
            participants: [
              ItemParticipant(memberId: 'm1', weightNum: 2),
              ItemParticipant(memberId: 'm2', weightNum: 1),
            ],
          ),
          BillItem(
            id: 'i2',
            name: 'CƠM SƯỜN',
            unitPrice: 45000,
            participants: [],
          ),
          BillItem(
            id: 'i3',
            name: 'Bún bò',
            unitPrice: 50000,
            participants: [ItemParticipant(memberId: 'm1')],
          ),
        ]),
      ];

      final freq = ItemPresetRanker.countFrequencies(bills);

      expect(freq['com suon'], 4);
      expect(freq['bun bo'], 1);
    });

    test('trả về map rỗng khi chưa có hóa đơn', () {
      expect(ItemPresetRanker.countFrequencies(const []), isEmpty);
    });

    test('bỏ dấu tiếng Việt và bỏ qua tên món rỗng/chỉ có khoảng trắng', () {
      final bills = [
        billWithItems(const [
          BillItem(
            id: 'i1',
            name: '  bun   bo  ',
            unitPrice: 50000,
            participants: [ItemParticipant(memberId: 'm1', weightNum: 2)],
          ),
          BillItem(
            id: 'i2',
            name: 'Bún Bò',
            unitPrice: 50000,
            participants: [ItemParticipant(memberId: 'm2', weightNum: 1)],
          ),
          BillItem(
            id: 'i3',
            name: 'Đậu hũ',
            unitPrice: 20000,
            participants: [ItemParticipant(memberId: 'm1', weightNum: 3)],
          ),
          BillItem(
            id: 'i4',
            name: 'dau hu',
            unitPrice: 20000,
            participants: [ItemParticipant(memberId: 'm2', weightNum: 1)],
          ),
          BillItem(
            id: 'i5',
            name: '   ',
            unitPrice: 10000,
            participants: [ItemParticipant(memberId: 'm1')],
          ),
        ]),
      ];

      final freq = ItemPresetRanker.countFrequencies(bills);

      expect(freq, {'bun bo': 3, 'dau hu': 4});
    });
  });

  group('ItemPresetRanker.rank', () {
    test('món ghim sao luôn lên đầu bất kể tần suất', () {
      final presets = [
        preset('Bún bò'),
        preset('Trà đá', isPinned: true),
        preset('Cơm sườn'),
      ];

      final ranked = ItemPresetRanker.rank(presets, const {
        'bun bo': 10,
        'com suon': 5,
      });

      expect(ranked.map((e) => e.name).toList(), [
        'Trà đá',
        'Bún bò',
        'Cơm sườn',
      ]);
    });

    test('trong cùng nhóm ghim thì sắp theo tần suất giảm dần', () {
      final presets = [
        preset('Phở bò', isPinned: true),
        preset('Cà phê', isPinned: true),
        preset('Bún chả'),
        preset('Cơm tấm'),
      ];

      final ranked = ItemPresetRanker.rank(presets, const {
        'ca phe': 8,
        'pho bo': 3,
        'com tam': 4,
        'bun cha': 1,
      });

      expect(ranked.map((e) => e.name).toList(), [
        'Cà phê',
        'Phở bò',
        'Cơm tấm',
        'Bún chả',
      ]);
    });

    test('kết hợp countFrequencies + rank: bỏ dấu khớp tên, ghim thắng tần suất cao hơn, cùng ghim thì nhiều phần (weightNum) hơn đứng trên', () {
      final bills = [
        // Trà đá (chưa ghim) được gọi nhiều nhất: 10 phần.
        billWithItems(const [
          BillItem(
            id: 'b1-i1',
            name: 'tra da',
            unitPrice: 5000,
            participants: [ItemParticipant(memberId: 'm1', weightNum: 10)],
          ),
          // Cà phê sữa (ghim) xuất hiện 2 lần nhưng tổng chỉ 2 phần.
          BillItem(
            id: 'b1-i2',
            name: 'ca phe sua',
            unitPrice: 25000,
            participants: [ItemParticipant(memberId: 'm1', weightNum: 1)],
          ),
          // Phở bò (ghim) chỉ xuất hiện 1 lần nhưng gọi 4 phần (weightNum: 4).
          BillItem(
            id: 'b1-i3',
            name: 'pho bo',
            unitPrice: 55000,
            participants: [ItemParticipant(memberId: 'm2', weightNum: 4)],
          ),
        ]),
        billWithItems(const [
          BillItem(
            id: 'b2-i1',
            name: 'Cà Phê Sữa',
            unitPrice: 25000,
            participants: [ItemParticipant(memberId: 'm1', weightNum: 1)],
          ),
        ]),
      ];

      final presets = [
        preset('Trà đá'),
        preset('Cà phê sữa', isPinned: true),
        preset('Phở bò', isPinned: true),
        preset('Bánh mì'),
      ];

      final freq = ItemPresetRanker.countFrequencies(bills);
      final ranked = ItemPresetRanker.rank(presets, freq);

      expect(ranked.map((e) => e.name).toList(), [
        'Phở bò',
        'Cà phê sữa',
        'Trà đá',
        'Bánh mì',
      ]);
    });

    test('hòa tần suất thì theo sortOrder tăng dần rồi nameNorm tăng dần', () {
      final presets = [
        preset('Trà đá', sortOrder: 1),
        preset('Bún bò', sortOrder: 0),
        preset('Bánh mì', sortOrder: 0),
      ];

      final ranked = ItemPresetRanker.rank(presets, const {});

      expect(ranked.map((e) => e.name).toList(), [
        'Bánh mì',
        'Bún bò',
        'Trà đá',
      ]);
    });

    test('danh sách rỗng hoặc 1 phần tử trả về nguyên vẹn', () {
      expect(ItemPresetRanker.rank(const [], const {'a': 1}), isEmpty);
      final single = [preset('Phở bò')];
      expect(ItemPresetRanker.rank(single, const {'pho bo': 5}), single);
    });
  });
}
