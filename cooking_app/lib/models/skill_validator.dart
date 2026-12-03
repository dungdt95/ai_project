import 'skill.dart';

/// Nội dung lộ trình sai định dạng; [message] là tiếng Việt.
class SkillFormatException implements Exception {
  const SkillFormatException(this.path, this.message);

  final String path;
  final String message;

  @override
  String toString() => 'Nội dung lộ trình không hợp lệ ($path): $message';
}

/// Kiểm tra + chuẩn hoá JSON `skills_vi.json` (PLAN_PHASE3 §2.4). Thuần.
///
/// [recipeIds] / [tipIds] (nếu có) dùng kiểm tra chéo; truyền null để bỏ qua
/// (lúc chạy app không nạp lại seed chỉ để kiểm tra; test chạy trên file thật).
class SkillContentValidator {
  const SkillContentValidator._();

  static const int minSections = 3;
  static const int maxSections = 5;
  static const int minKeyPoints = 3;
  static const int maxKeyPoints = 6;

  static SkillContent parse(
    Object? json, {
    Set<String>? recipeIds,
    Set<String>? tipIds,
  }) {
    if (json is! Map) {
      throw const SkillFormatException(
        'skills',
        'File lộ trình học không đúng định dạng.',
      );
    }
    final version = json['contentVersion'];
    if (version is! int) {
      throw const SkillFormatException(
        'contentVersion',
        'Thiếu số phiên bản nội dung.',
      );
    }

    final levels = <SkillLevel>[];
    final levelIds = <String>{};
    final levelOrders = <int>{};
    final rawLevels = _list(json['levels'], 'levels');
    for (var i = 0; i < rawLevels.length; i++) {
      final p = 'levels[$i]';
      final m = _map(rawLevels[i], p);
      final id = _text(m['id'], '$p.id');
      if (!levelIds.add(id)) {
        throw SkillFormatException('$p.id', 'Mã cấp "$id" bị trùng.');
      }
      final order = _int(m['order'], '$p.order');
      if (!levelOrders.add(order)) {
        throw SkillFormatException('$p.order', 'Thứ tự cấp $order bị trùng.');
      }
      levels.add(
        SkillLevel(
          id: id,
          order: order,
          title: _text(m['title'], '$p.title'),
          description: _text(m['description'], '$p.description'),
        ),
      );
    }

    final skills = <Skill>[];
    final skillIds = <String>{};
    final orderKeys = <String>{};
    final rawSkills = _list(json['skills'], 'skills');
    for (var i = 0; i < rawSkills.length; i++) {
      final p = 'skills[$i]';
      final m = _map(rawSkills[i], p);
      final id = _text(m['id'], '$p.id');
      if (!skillIds.add(id)) {
        throw SkillFormatException('$p.id', 'Mã kỹ năng "$id" bị trùng.');
      }
      final levelId = _text(m['levelId'], '$p.levelId');
      if (!levelIds.contains(levelId)) {
        throw SkillFormatException(
          '$p.levelId',
          'Kỹ năng "$id" trỏ tới cấp "$levelId" không tồn tại.',
        );
      }
      final order = _int(m['order'], '$p.order', min: 1);
      if (!orderKeys.add('$levelId#$order')) {
        throw SkillFormatException(
          '$p.order',
          'Thứ tự $order bị trùng trong cấp "$levelId".',
        );
      }
      final minutes = _int(
        m['estimatedMinutes'],
        '$p.estimatedMinutes',
        min: 1,
        max: 240,
      );

      final rawSections = _list(m['sections'], '$p.sections');
      if (rawSections.length < minSections ||
          rawSections.length > maxSections) {
        throw SkillFormatException(
          '$p.sections',
          'Kỹ năng "$id" phải có từ $minSections đến $maxSections phần.',
        );
      }
      final sections = <SkillSection>[
        for (var s = 0; s < rawSections.length; s++)
          _section(rawSections[s], '$p.sections[$s]'),
      ];

      final keyPoints = _strings(m['keyPoints'], '$p.keyPoints');
      if (keyPoints.length < minKeyPoints || keyPoints.length > maxKeyPoints) {
        throw SkillFormatException(
          '$p.keyPoints',
          'Kỹ năng "$id" phải có từ $minKeyPoints đến $maxKeyPoints ý chính.',
        );
      }

      final practice = _strings(
        m['practiceRecipeIds'],
        '$p.practiceRecipeIds',
        allowEmpty: true,
      );
      if (practice.toSet().length != practice.length) {
        throw SkillFormatException(
          '$p.practiceRecipeIds',
          'Món thực hành của "$id" bị lặp.',
        );
      }
      if (recipeIds != null) {
        for (final r in practice) {
          if (!recipeIds.contains(r)) {
            throw SkillFormatException(
              '$p.practiceRecipeIds',
              'Món thực hành "$r" của "$id" không có trong thư viện món.',
            );
          }
        }
      }
      final related = _strings(
        m['relatedTipIds'],
        '$p.relatedTipIds',
        allowEmpty: true,
      );
      if (tipIds != null) {
        for (final t in related) {
          if (!tipIds.contains(t)) {
            throw SkillFormatException(
              '$p.relatedTipIds',
              'Mẹo liên quan "$t" của "$id" không tồn tại.',
            );
          }
        }
      }

      skills.add(
        Skill(
          id: id,
          levelId: levelId,
          order: order,
          title: _text(m['title'], '$p.title'),
          summary: _text(m['summary'], '$p.summary'),
          estimatedMinutes: minutes,
          sections: sections,
          keyPoints: keyPoints,
          practiceRecipeIds: practice,
          relatedTipIds: related,
        ),
      );
    }

    if (levels.isEmpty) {
      throw const SkillFormatException('levels', 'Chưa có cấp học nào.');
    }
    if (skills.isEmpty) {
      throw const SkillFormatException('skills', 'Chưa có kỹ năng nào.');
    }

    levels.sort((a, b) => a.order.compareTo(b.order));
    final levelRank = {for (final l in levels) l.id: l.order};
    skills.sort((a, b) {
      final c = levelRank[a.levelId]!.compareTo(levelRank[b.levelId]!);
      return c != 0 ? c : a.order.compareTo(b.order);
    });
    return SkillContent(
      contentVersion: version,
      levels: List.unmodifiable(levels),
      skills: List.unmodifiable(skills),
    );
  }

  static SkillSection _section(Object? raw, String p) {
    final m = _map(raw, p);
    final heading = _text(m['heading'], '$p.heading');
    final bodyRaw = m['body'];
    final body = bodyRaw == null ? null : _text(bodyRaw, '$p.body');
    final bullets = m['bullets'] == null
        ? const <String>[]
        : _strings(m['bullets'], '$p.bullets');
    if (body == null && bullets.isEmpty) {
      throw SkillFormatException(
        p,
        'Phần "$heading" phải có nội dung (body) hoặc danh sách (bullets).',
      );
    }
    return SkillSection(heading: heading, body: body, bullets: bullets);
  }

  static List<Object?> _list(Object? v, String path) {
    if (v is! List) {
      throw SkillFormatException(path, 'Phải là một danh sách.');
    }
    return v;
  }

  static Map<String, Object?> _map(Object? v, String path) {
    if (v is! Map) {
      throw SkillFormatException(path, 'Phải là một đối tượng.');
    }
    return v.cast<String, Object?>();
  }

  static String _text(Object? v, String path) {
    if (v is! String || v.trim().isEmpty) {
      throw SkillFormatException(path, 'Thiếu hoặc rỗng.');
    }
    return v.trim();
  }

  static int _int(Object? v, String path, {int min = 0, int? max}) {
    if (v is! int) throw SkillFormatException(path, 'Phải là số nguyên.');
    if (v < min || (max != null && v > max)) {
      throw SkillFormatException(path, 'Giá trị $v ngoài phạm vi cho phép.');
    }
    return v;
  }

  static List<String> _strings(
    Object? v,
    String path, {
    bool allowEmpty = false,
  }) {
    final list = _list(v, path);
    if (list.isEmpty && !allowEmpty) {
      throw SkillFormatException(path, 'Danh sách không được rỗng.');
    }
    return [for (var i = 0; i < list.length; i++) _text(list[i], '$path[$i]')];
  }
}
