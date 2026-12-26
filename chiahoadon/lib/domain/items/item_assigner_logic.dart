/// Quy tắc chọn người tiếp theo khi gán món theo từng người.
class ItemAssignerLogic {
  const ItemAssignerLogic._();

  /// Xác định thành viên tiếp theo cần mở thẻ sau khi gán món cho
  /// [currentMemberId].
  ///
  /// - Nếu tắt tự động chuyển (`!autoAdvance`) hoặc người hiện tại đã có món
  ///   từ trước (`!wasUnassigned`, tức người dùng chủ động mở lại để thêm món
  ///   phụ như trà đá), giữ nguyên [currentMemberId].
  /// - Nếu người vừa gán món trước đó chưa có món (`wasUnassigned`) và đang
  ///   bật [autoAdvance], tìm người chưa có món tiếp theo sau
  ///   [currentMemberId] theo thứ tự [participantIds] (xoay vòng nếu phía
  ///   sau không còn). Nếu tất cả đã có món, giữ nguyên [currentMemberId] để
  ///   bố cục không bị giật.
  static String nextMemberAfterAssign({
    required List<String> participantIds,
    required List<String> unassignedIdsAfter,
    required String currentMemberId,
    required bool wasUnassigned,
    required bool autoAdvance,
  }) {
    if (!autoAdvance || !wasUnassigned) return currentMemberId;
    if (unassignedIdsAfter.isEmpty) return currentMemberId;

    final unassignedSet = unassignedIdsAfter.toSet();
    final currentIndex = participantIds.indexOf(currentMemberId);
    if (currentIndex == -1) {
      for (final id in participantIds) {
        if (unassignedSet.contains(id)) return id;
      }
      return currentMemberId;
    }

    for (var i = currentIndex + 1; i < participantIds.length; i++) {
      final candidate = participantIds[i];
      if (unassignedSet.contains(candidate)) return candidate;
    }

    for (var i = 0; i < currentIndex; i++) {
      final candidate = participantIds[i];
      if (unassignedSet.contains(candidate)) return candidate;
    }

    return currentMemberId;
  }
}
