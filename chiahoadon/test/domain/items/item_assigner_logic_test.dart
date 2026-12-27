import 'package:chiahoadon/domain/items/item_assigner_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ItemAssignerLogic.nextMemberAfterAssign', () {
    const participants = ['a', 'b', 'c', 'd'];

    test('giữ nguyên người hiện tại khi tắt tự chuyển', () {
      final next = ItemAssignerLogic.nextMemberAfterAssign(
        participantIds: participants,
        unassignedIdsAfter: const ['b', 'c', 'd'],
        currentMemberId: 'a',
        wasUnassigned: true,
        autoAdvance: false,
      );

      expect(next, 'a');
    });

    test('giữ nguyên người hiện tại khi người đó đã có món từ trước', () {
      final next = ItemAssignerLogic.nextMemberAfterAssign(
        participantIds: participants,
        unassignedIdsAfter: const ['c', 'd'],
        currentMemberId: 'a',
        wasUnassigned: false,
        autoAdvance: true,
      );

      expect(next, 'a');
    });

    test('chuyển tới người chưa có món kế tiếp theo thứ tự', () {
      final next = ItemAssignerLogic.nextMemberAfterAssign(
        participantIds: participants,
        unassignedIdsAfter: const ['c', 'd'],
        currentMemberId: 'b',
        wasUnassigned: true,
        autoAdvance: true,
      );

      expect(next, 'c');
    });

    test('xoay vòng về đầu nếu phía sau không còn người chưa có món', () {
      final next = ItemAssignerLogic.nextMemberAfterAssign(
        participantIds: participants,
        unassignedIdsAfter: const ['a', 'b'],
        currentMemberId: 'd',
        wasUnassigned: true,
        autoAdvance: true,
      );

      expect(next, 'a');
    });

    test('giữ nguyên người hiện tại khi tất cả đã có món', () {
      final next = ItemAssignerLogic.nextMemberAfterAssign(
        participantIds: participants,
        unassignedIdsAfter: const [],
        currentMemberId: 'd',
        wasUnassigned: true,
        autoAdvance: true,
      );

      expect(next, 'd');
    });

    test('xử lý an toàn khi currentMemberId không có trong danh sách', () {
      final next = ItemAssignerLogic.nextMemberAfterAssign(
        participantIds: participants,
        unassignedIdsAfter: const ['c', 'd'],
        currentMemberId: 'unknown',
        wasUnassigned: true,
        autoAdvance: true,
      );

      expect(next, 'c');
    });

    test(
      'bỏ qua người đã có món nằm giữa để nhảy tới người chưa có món kế tiếp',
      () {
        final next = ItemAssignerLogic.nextMemberAfterAssign(
          participantIds: participants,
          unassignedIdsAfter: const ['d'],
          currentMemberId: 'b',
          wasUnassigned: true,
          autoAdvance: true,
        );

        expect(next, 'd');
      },
    );

    test(
      'xoay vòng bỏ qua người cuối đã có món để quay về người đầu chưa có món',
      () {
        final next = ItemAssignerLogic.nextMemberAfterAssign(
          participantIds: participants,
          unassignedIdsAfter: const ['a'],
          currentMemberId: 'c',
          wasUnassigned: true,
          autoAdvance: true,
        );

        expect(next, 'a');
      },
    );

    test('trả về currentMemberId khi participantIds rỗng hoặc unassignedIdsAfter không khớp ai', () {
      expect(
        ItemAssignerLogic.nextMemberAfterAssign(
          participantIds: const [],
          unassignedIdsAfter: const ['a'],
          currentMemberId: 'a',
          wasUnassigned: true,
          autoAdvance: true,
        ),
        'a',
      );
      expect(
        ItemAssignerLogic.nextMemberAfterAssign(
          participantIds: participants,
          unassignedIdsAfter: const ['ghost'],
          currentMemberId: 'unknown',
          wasUnassigned: true,
          autoAdvance: true,
        ),
        'unknown',
      );
    });
  });
}
