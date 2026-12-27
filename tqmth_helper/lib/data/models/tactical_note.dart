import '../../core/utils/json_helpers.dart';

class TacticalNote {
  final int? id;
  final String title;
  final String category;
  final String content;
  final bool isPinned;

  const TacticalNote({
    this.id,
    required this.title,
    this.category = 'Khắc Chế',
    required this.content,
    this.isPinned = false,
  });

  factory TacticalNote.fromJson(Map<String, dynamic> json) {
    final title = readString(json, 'title').trim();
    if (title.isEmpty) {
      throw const FormatException('Thiếu tiêu đề ghi chú.');
    }
    return TacticalNote(
      id: json['id'] is int ? json['id'] as int : null,
      title: title,
      category: readString(json, 'category', fallback: 'Khắc Chế'),
      content: readString(json, 'content'),
      isPinned:
          readBool(json, 'isPinned', fallback: readBool(json, 'is_pinned')),
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'category': category,
        'content': content,
        'is_pinned': isPinned ? 1 : 0,
      };

  Map<String, dynamic> toJson() => {
        'title': title,
        'category': category,
        'content': content,
        'isPinned': isPinned,
      };

  TacticalNote copyWith({
    int? id,
    String? title,
    String? category,
    String? content,
    bool? isPinned,
  }) {
    return TacticalNote(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      content: content ?? this.content,
      isPinned: isPinned ?? this.isPinned,
    );
  }
}
