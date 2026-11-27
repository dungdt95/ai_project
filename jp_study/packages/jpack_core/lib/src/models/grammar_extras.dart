import '../errors.dart';
import '../json_obj.dart';

/// Một câu trong hội thoại mở đầu của mẫu ngữ pháp. `jp` có ruby `{漢字|かな}`;
/// `highlight` (tuỳ chọn) là cụm cần tô, phải là chuỗi con của `jp` đã bỏ ruby.
class DialogueLine {
  const DialogueLine({required this.speaker, required this.jp, required this.vi, this.highlight, this.audioRef});

  final String speaker, jp, vi;
  final String? highlight, audioRef;

  static DialogueLine read(JsonObj r) => DialogueLine(
    speaker: r.str('speaker'),
    jp: r.str('jp'),
    vi: r.str('vi'),
    highlight: r.strOrNull('highlight'),
    audioRef: r.strOrNull('audio_ref'),
  );

  Map<String, Object?> toJson() => {
    'speaker': speaker,
    'jp': jp,
    'vi': vi,
    if (highlight != null) 'highlight': highlight,
    if (audioRef != null) 'audio_ref': audioRef,
  };
}

/// Chuỗi biến đổi từng bước (vd 合格する → 合格できる → 合格できるように).
class MorphChain {
  const MorphChain({required this.label, required this.steps});

  final String label;
  final List<String> steps;

  static MorphChain read(JsonObj r) => MorphChain(label: r.str('label'), steps: r.strList('steps', required: true));

  Map<String, Object?> toJson() => {'label': label, 'steps': steps};
}

/// Cặp câu sai ❌ / đúng ✅ kèm lý do.
class CommonMistake {
  const CommonMistake({required this.wrongJp, required this.rightJp, required this.reasonVi});

  final String wrongJp, rightJp, reasonVi;

  static CommonMistake read(JsonObj r) =>
      CommonMistake(wrongJp: r.str('wrong_jp'), rightJp: r.str('right_jp'), reasonVi: r.str('reason_vi'));

  Map<String, Object?> toJson() => {'wrong_jp': wrongJp, 'right_jp': rightJp, 'reason_vi': reasonVi};
}

const drillTypes = ['build', 'cloze', 'spot_error'];

/// Bài luyện nhanh của mẫu ngữ pháp: [BuildDrill], [ClozeDrill] hoặc [SpotErrorDrill].
sealed class MiniDrill {
  const MiniDrill({required this.explanationVi});

  final String explanationVi;

  String get type;

  /// `null` (và ghi lỗi vào sink) nếu `type` thiếu/lạ.
  static MiniDrill? read(JsonObj r) {
    final type = r.str('type');
    switch (type) {
      case 'build':
        return BuildDrill.read(r);
      case 'cloze':
        return ClozeDrill.read(r);
      case 'spot_error':
        return SpotErrorDrill.read(r);
      case '':
        return null; // JsonObj đã báo thiếu/rỗng
      default:
        r.error('type', 'loại drill "$type" không hợp lệ (cho phép: ${drillTypes.join(', ')})');
        return null;
    }
  }

  Map<String, Object?> toJson();
}

/// Xếp các mảnh `chunks` (đã ở đúng thứ tự) thành câu theo nghĩa `vi`.
class BuildDrill extends MiniDrill {
  const BuildDrill({required this.chunks, required this.vi, required super.explanationVi});

  final List<String> chunks;
  final String vi;

  @override
  String get type => 'build';

  static BuildDrill read(JsonObj r) =>
      BuildDrill(chunks: r.strList('chunks', required: true), vi: r.str('vi'), explanationVi: r.str('explanation_vi'));

  @override
  Map<String, Object?> toJson() => {'type': type, 'chunks': chunks, 'vi': vi, 'explanation_vi': explanationVi};
}

/// Điền khuyết: `prompt_jp` có chỗ trống `（　）`, chọn 1 trong `options`.
class ClozeDrill extends MiniDrill {
  const ClozeDrill({
    required this.promptJp,
    required this.hintVi,
    required this.options,
    required this.correctIndex,
    required super.explanationVi,
  });

  final String promptJp;
  final String? hintVi;
  final List<String> options;
  final int correctIndex;

  @override
  String get type => 'cloze';

  static ClozeDrill read(JsonObj r) => ClozeDrill(
    promptJp: r.str('prompt_jp'),
    hintVi: r.strOrNull('hint_vi'),
    options: r.strList('options', required: true),
    correctIndex: r.integer('correct_index'),
    explanationVi: r.str('explanation_vi'),
  );

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'prompt_jp': promptJp,
    if (hintVi != null) 'hint_vi': hintVi,
    'options': options,
    'correct_index': correctIndex,
    'explanation_vi': explanationVi,
  };
}

/// Tìm mảnh sai `sentence_chunks[error_index]` và chọn cách sửa `correction`.
class SpotErrorDrill extends MiniDrill {
  const SpotErrorDrill({
    required this.sentenceChunks,
    required this.errorIndex,
    required this.correction,
    required super.explanationVi,
  });

  final List<String> sentenceChunks;
  final int errorIndex;
  final String correction;

  @override
  String get type => 'spot_error';

  static SpotErrorDrill read(JsonObj r) => SpotErrorDrill(
    sentenceChunks: r.strList('sentence_chunks', required: true),
    errorIndex: r.integer('error_index'),
    correction: r.str('correction'),
    explanationVi: r.str('explanation_vi'),
  );

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'sentence_chunks': sentenceChunks,
    'error_index': errorIndex,
    'correction': correction,
    'explanation_vi': explanationVi,
  };
}

/// Các trường mở rộng tuỳ chọn của một mẫu ngữ pháp (M10). Tất cả rỗng → coi như không có extras.
class GrammarExtras {
  const GrammarExtras({
    this.dialogue = const [],
    this.morphSteps = const [],
    this.commonMistakes = const [],
    this.miniDrills = const [],
  });

  final List<DialogueLine> dialogue;
  final List<MorphChain> morphSteps;
  final List<CommonMistake> commonMistakes;
  final List<MiniDrill> miniDrills;

  bool get isEmpty => dialogue.isEmpty && morphSteps.isEmpty && commonMistakes.isEmpty && miniDrills.isEmpty;

  /// Đọc từ object `grammar`; `null` nếu không có trường mở rộng nào.
  static GrammarExtras? read(JsonObj r) {
    final drills = <MiniDrill>[];
    for (final o in r.objList('mini_drills')) {
      final d = MiniDrill.read(o);
      if (d != null) drills.add(d);
    }
    final e = GrammarExtras(
      dialogue: r.objList('dialogue').map(DialogueLine.read).toList(),
      morphSteps: r.objList('morph_steps').map(MorphChain.read).toList(),
      commonMistakes: r.objList('common_mistakes').map(CommonMistake.read).toList(),
      miniDrills: drills,
    );
    return e.isEmpty ? null : e;
  }

  /// Đọc từ JSON đã lưu (vd `grammars.extras_json`); dữ liệu sai → ném [PackValidationError] (mặc định).
  static GrammarExtras? fromJson(Map<String, Object?> json, {String file = 'data/grammar.json', ErrorSink? sink}) =>
      read(JsonObj(json, file, '', sink ?? ErrorSink(throwOnFirst: true)));

  /// Chỉ chứa các trường có dữ liệu (dùng để ghi `grammars.extras_json` và dựng lại JSON gói).
  Map<String, Object?> toJson() => {
    if (dialogue.isNotEmpty) 'dialogue': [for (final d in dialogue) d.toJson()],
    if (morphSteps.isNotEmpty) 'morph_steps': [for (final m in morphSteps) m.toJson()],
    if (commonMistakes.isNotEmpty) 'common_mistakes': [for (final c in commonMistakes) c.toJson()],
    if (miniDrills.isNotEmpty) 'mini_drills': [for (final d in miniDrills) d.toJson()],
  };
}
