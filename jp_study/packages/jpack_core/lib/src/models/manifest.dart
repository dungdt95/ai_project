import '../errors.dart';
import '../json_obj.dart';

/// Số bản ghi từng loại trong gói; builder tự tính, importer kiểm khớp.
class PackCounts {
  const PackCounts({
    this.lessons = 0,
    this.vocabs = 0,
    this.kanjis = 0,
    this.grammars = 0,
    this.exams = 0,
    this.questions = 0,
    this.mediaFiles = 0,
  });

  final int lessons, vocabs, kanjis, grammars, exams, questions, mediaFiles;

  static PackCounts read(JsonObj r) => PackCounts(
        lessons: r.integer('lessons'),
        vocabs: r.integer('vocabs'),
        kanjis: r.integer('kanjis'),
        grammars: r.integer('grammars'),
        exams: r.integer('exams'),
        questions: r.integer('questions'),
        mediaFiles: r.integer('media_files'),
      );

  Map<String, Object?> toJson() => {
        'lessons': lessons,
        'vocabs': vocabs,
        'kanjis': kanjis,
        'grammars': grammars,
        'exams': exams,
        'questions': questions,
        'media_files': mediaFiles,
      };

  /// Danh sách khác biệt dạng `vocabs: khai báo 50, thực tế 49`.
  List<String> diff(PackCounts actual) {
    final a = toJson(), b = actual.toJson();
    return [
      for (final k in a.keys)
        if (a[k] != b[k]) '$k: khai báo ${a[k]}, thực tế ${b[k]}',
    ];
  }

  @override
  bool operator ==(Object other) => other is PackCounts && diff(other).isEmpty;

  @override
  int get hashCode => Object.hashAll(toJson().values);
}

const packTypes = {
  'course_pack',
  'vocab_pack',
  'kanji_pack',
  'grammar_pack',
  'exam_pack',
  'dictionary_pack',
};

const jlptLevels = ['N5', 'N4', 'N3', 'N2', 'N1'];

/// Phiên bản schema gói mà thư viện này hiểu.
const supportedSchemaVersion = 1;

class PackManifest {
  const PackManifest({
    required this.schemaVersion,
    required this.packId,
    required this.name,
    required this.version,
    required this.packType,
    required this.jlptLevel,
    required this.description,
    required this.author,
    required this.createdAt,
    required this.minAppSchema,
    required this.counts,
  });

  final int schemaVersion;
  final String packId, name, version, packType;
  final String? jlptLevel;
  final String description, author, createdAt;
  final int minAppSchema;

  /// `null` khi là nguồn chưa build (builder sẽ tự tính và ghi vào gói).
  final PackCounts? counts;

  static PackManifest read(JsonObj r) {
    final countsObj = r.obj('counts', required: false);
    return PackManifest(
      schemaVersion: r.integer('schema_version'),
      packId: r.str('pack_id'),
      name: r.str('name'),
      version: r.str('version'),
      packType: r.str('pack_type'),
      jlptLevel: r.strOrNull('jlpt_level'),
      description: r.strOrNull('description') ?? '',
      author: r.strOrNull('author') ?? '',
      createdAt: r.str('created_at'),
      minAppSchema: r.intOr('min_app_schema', 1),
      counts: countsObj == null ? null : PackCounts.read(countsObj),
    );
  }

  factory PackManifest.fromJson(Map<String, Object?> json, {String file = 'manifest.json', ErrorSink? sink}) {
    final s = sink ?? ErrorSink(throwOnFirst: true);
    return read(JsonObj(json, file, '', s));
  }

  PackManifest withCounts(PackCounts c) => PackManifest(
        schemaVersion: schemaVersion,
        packId: packId,
        name: name,
        version: version,
        packType: packType,
        jlptLevel: jlptLevel,
        description: description,
        author: author,
        createdAt: createdAt,
        minAppSchema: minAppSchema,
        counts: c,
      );

  Map<String, Object?> toJson() => {
        'schema_version': schemaVersion,
        'pack_id': packId,
        'name': name,
        'version': version,
        'pack_type': packType,
        'jlpt_level': jlptLevel,
        'description': description,
        'author': author,
        'created_at': createdAt,
        'min_app_schema': minAppSchema,
        if (counts != null) 'counts': counts!.toJson(),
      };
}
