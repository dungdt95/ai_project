import 'package:flutter_test/flutter_test.dart';
import 'package:tqmth_helper/core/utils/duplicate_checker.dart';
import 'package:tqmth_helper/core/utils/text_normalizer.dart';

void main() {
  group('text_normalizer', () {
    test('removes Vietnamese diacritics and lowercases', () {
      expect(removeVietnameseDiacritics('Trương Phi'), 'truong phi');
      expect(
          removeVietnameseDiacritics('Đào Viên Bùng Nổ'), 'dao vien bung no');
      expect(
          removeVietnameseDiacritics('Phá Trận Giải Vây'), 'pha tran giai vay');
      expect(removeVietnameseDiacritics(''), '');
    });

    test('normalizedContains matches accent-insensitive substrings', () {
      expect(
          normalizedContains('Lưu Bị — Đưa Dân Vượt Sông', 'luu bi'), isTrue);
      expect(normalizedContains('Ô Tôn #2 (Cứu Chủ)', 'cuu chu'), isTrue);
      expect(normalizedContains('Tôn Sách', 'gia cat'), isFalse);
      expect(normalizedContains('Quan Vũ', ''), isTrue);
    });
  });

  group('duplicate_checker', () {
    test('returns empty list when no resources overlap', () {
      final issues = findDuplicateIssues(const [
        TeamRef(
          teamName: 'Đội 1',
          units: [
            TeamUnitRef(
              generalName: 'Lưu Bị',
              tactics: ['Mặc Giáp Cầm Binh', 'Né Tránh Nhuệ Khí'],
              gearName: 'Giáp Tấm Quỳ Văn #1',
              horseName: 'Ô Tôn #2',
            ),
          ],
        ),
        TeamRef(
          teamName: 'Đội 2',
          units: [
            TeamUnitRef(
              generalName: 'Từ Thịnh',
              tactics: ['Hết Lòng Tương Trợ', 'Đúc Giáp Hạ Khiên'],
              gearName: 'Giáp Vai Huyền Thiết #1',
              horseName: 'Khoái Hằng #2',
            ),
          ],
        ),
      ]);
      expect(issues, isEmpty);
    });

    test('detects duplicate general, tactic, gear, and horse', () {
      final issues = findDuplicateIssues(const [
        TeamRef(
          teamName: 'Đội 1',
          units: [
            TeamUnitRef(
              generalName: 'Lưu Bị',
              tactics: ['Né Tránh Nhuệ Khí'],
              gearName: 'Cờ Ngà Voi',
              horseName: 'Xích Thố',
            ),
          ],
        ),
        TeamRef(
          teamName: 'Đội 2',
          units: [
            TeamUnitRef(
              generalName: 'Lưu Bị',
              tactics: ['Né Tránh Nhuệ Khí'],
              gearName: 'Cờ Ngà Voi',
              horseName: 'Xích Thố',
            ),
          ],
        ),
      ]);
      expect(issues.length, 4);
      expect(issues.map((e) => e.type).toSet(), DuplicateType.values.toSet());
    });
  });
}
