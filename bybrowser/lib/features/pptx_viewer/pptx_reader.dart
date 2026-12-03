import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class PptxFormatException implements Exception {
  const PptxFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class PptxSlide {
  const PptxSlide({
    required this.index,
    required this.title,
    required this.paragraphs,
    required this.notes,
    required this.images,
  });

  /// Số thứ tự slide (1-based).
  final int index;
  final String? title;
  final List<String> paragraphs;
  final String? notes;
  final List<Uint8List> images;

  String toPlainText() {
    final buf = StringBuffer();
    if (title != null && title!.trim().isNotEmpty) {
      buf.writeln(title!.trim());
    }
    for (final p in paragraphs) {
      if (p.trim().isNotEmpty) buf.writeln(p.trim());
    }
    if (notes != null && notes!.trim().isNotEmpty) {
      buf.writeln('[Ghi chú diễn giả]');
      buf.writeln(notes!.trim());
    }
    return buf.toString().trim();
  }
}

class PptxDocument {
  const PptxDocument({required this.slides});

  final List<PptxSlide> slides;

  String toPlainText() {
    final buf = StringBuffer();
    for (final s in slides) {
      buf.writeln('--- Slide ${s.index} ---');
      final text = s.toPlainText();
      if (text.isNotEmpty) buf.writeln(text);
      buf.writeln();
    }
    return buf.toString().trim();
  }
}

/// Đọc file `.pptx` chỉ đọc bằng `archive` + `xml` (trích tiêu đề, nội dung,
/// ảnh nhúng và ghi chú diễn giả theo đúng thứ tự trình chiếu).
class PptxReader {
  PptxReader._();

  static PptxDocument read(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const PptxFormatException(
        'File không phải định dạng .pptx hợp lệ (không giải nén được).',
      );
    }

    final parts = <String, Uint8List>{};
    for (final f in archive) {
      if (f.isFile) {
        parts[f.name] = Uint8List.fromList(f.content);
      }
    }

    final slidePaths = _orderedSlidePaths(parts);
    if (slidePaths.isEmpty) {
      throw const PptxFormatException(
        'Không tìm thấy slide nào trong file .pptx.',
      );
    }

    final slides = <PptxSlide>[];
    for (var i = 0; i < slidePaths.length; i++) {
      final path = slidePaths[i];
      final xmlText = _decodeUtf8(parts[path]);
      if (xmlText == null) continue;
      final relsPath = _relsPathFor(path);
      final rels = _parseRels(_decodeUtf8(parts[relsPath]));
      final (title, paragraphs) = _parseSlideXml(xmlText);
      final images = _extractSlideImages(path, rels, parts);
      final notes = _extractNotes(path, rels, parts);
      slides.add(
        PptxSlide(
          index: i + 1,
          title: title,
          paragraphs: paragraphs,
          notes: notes,
          images: images,
        ),
      );
    }

    if (slides.isEmpty) {
      throw const PptxFormatException('Không đọc được nội dung slide nào.');
    }
    return PptxDocument(slides: slides);
  }

  static List<String> _orderedSlidePaths(Map<String, Uint8List> parts) {
    final presXml = _decodeUtf8(parts['ppt/presentation.xml']);
    final presRels = _parseRels(
      _decodeUtf8(parts['ppt/_rels/presentation.xml.rels']),
    );
    final ordered = <String>[];

    if (presXml != null) {
      try {
        final doc = XmlDocument.parse(presXml);
        for (final el in doc.descendants.whereType<XmlElement>()) {
          if (el.name.local != 'sldId') continue;
          final rid = el.attributes
              .where((a) => a.name.local == 'id')
              .map((a) => a.value)
              .firstOrNull;
          final target = rid == null ? null : presRels[rid]?.$1;
          if (target == null) continue;
          final resolved = _resolve('ppt/', target);
          if (parts.containsKey(resolved) && !ordered.contains(resolved)) {
            ordered.add(resolved);
          }
        }
      } catch (_) {
        // Fallback sang quét thư mục ppt/slides/ bên dưới.
      }
    }

    if (ordered.isNotEmpty) return ordered;

    final re = RegExp(r'^ppt/slides/slide(\d+)\.xml$');
    final matched = <(int, String)>[];
    for (final k in parts.keys) {
      final m = re.firstMatch(k);
      if (m != null) {
        matched.add((int.parse(m.group(1)!), k));
      }
    }
    matched.sort((a, b) => a.$1.compareTo(b.$1));
    return matched.map((e) => e.$2).toList();
  }

  static (String?, List<String>) _parseSlideXml(String xmlText) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(xmlText);
    } catch (_) {
      return (null, const []);
    }

    String? title;
    final paragraphs = <String>[];

    for (final sp in doc.descendants.whereType<XmlElement>()) {
      if (sp.name.local != 'sp') continue;
      final ph = sp.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'ph')
          .firstOrNull;
      final phType = ph?.getAttribute('type') ?? '';
      final isTitle = phType == 'title' || phType == 'ctrTitle';

      final spLines = _extractTextParagraphs(sp);
      if (spLines.isEmpty) continue;
      if (isTitle && title == null) {
        title = spLines.join(' ').trim();
      } else {
        paragraphs.addAll(spLines);
      }
    }

    // Đọc thêm text từ bảng (a:tbl) nếu có.
    for (final tbl in doc.descendants.whereType<XmlElement>()) {
      if (tbl.name.local != 'tbl') continue;
      for (final tr in tbl.descendants.whereType<XmlElement>()) {
        if (tr.name.local != 'tr') continue;
        final cells = <String>[];
        for (final tc in tr.childElements.where((e) => e.name.local == 'tc')) {
          cells.add(_extractTextParagraphs(tc).join(' ').trim());
        }
        final rowLine = cells.join(' | ').trim();
        if (rowLine.isNotEmpty) paragraphs.add(rowLine);
      }
    }

    return (title, paragraphs);
  }

  static List<String> _extractTextParagraphs(XmlElement root) {
    final lines = <String>[];
    for (final p in root.descendants.whereType<XmlElement>()) {
      if (p.name.local != 'p') continue;
      final buf = StringBuffer();
      for (final node in p.descendants.whereType<XmlElement>()) {
        if (node.name.local == 't') {
          buf.write(node.innerText);
        } else if (node.name.local == 'br') {
          buf.write('\n');
        }
      }
      final text = buf.toString().trim();
      if (text.isNotEmpty) lines.add(text);
    }
    return lines;
  }

  static List<Uint8List> _extractSlideImages(
    String slidePath,
    Map<String, (String, String)> rels,
    Map<String, Uint8List> parts,
  ) {
    final baseDir = slidePath.substring(0, slidePath.lastIndexOf('/') + 1);
    final images = <Uint8List>[];
    for (final entry in rels.values) {
      final (target, type) = entry;
      if (!type.endsWith('/image')) continue;
      final resolved = _resolve(baseDir, target);
      final ext = resolved.split('.').last.toLowerCase();
      if (ext != 'png' &&
          ext != 'jpg' &&
          ext != 'jpeg' &&
          ext != 'gif' &&
          ext != 'webp') {
        continue;
      }
      final data = parts[resolved];
      if (data != null && data.isNotEmpty) images.add(data);
    }
    return images;
  }

  static String? _extractNotes(
    String slidePath,
    Map<String, (String, String)> rels,
    Map<String, Uint8List> parts,
  ) {
    final baseDir = slidePath.substring(0, slidePath.lastIndexOf('/') + 1);
    for (final entry in rels.values) {
      final (target, type) = entry;
      if (!type.endsWith('/notesSlide')) continue;
      final resolved = _resolve(baseDir, target);
      final xmlText = _decodeUtf8(parts[resolved]);
      if (xmlText == null) continue;
      try {
        final doc = XmlDocument.parse(xmlText);
        final lines = <String>[];
        for (final sp in doc.descendants.whereType<XmlElement>()) {
          if (sp.name.local != 'sp') continue;
          final ph = sp.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'ph')
              .firstOrNull;
          final phType = ph?.getAttribute('type') ?? '';
          if (phType == 'sldNum') continue;
          lines.addAll(_extractTextParagraphs(sp));
        }
        final joined = lines.join('\n').trim();
        if (joined.isNotEmpty) return joined;
      } catch (_) {
        // Bỏ qua notes hỏng.
      }
    }
    return null;
  }

  static String _relsPathFor(String partPath) {
    final idx = partPath.lastIndexOf('/');
    final dir = idx < 0 ? '' : partPath.substring(0, idx + 1);
    final file = idx < 0 ? partPath : partPath.substring(idx + 1);
    return '${dir}_rels/$file.rels';
  }

  /// rId -> (target, type)
  static Map<String, (String, String)> _parseRels(String? xml) {
    final out = <String, (String, String)>{};
    if (xml == null || xml.isEmpty) return out;
    try {
      for (final el in XmlDocument.parse(xml).findAllElements('Relationship')) {
        final id = el.getAttribute('Id');
        final target = el.getAttribute('Target');
        final type = el.getAttribute('Type') ?? '';
        if (id != null && target != null) {
          out[id] = (target, type);
        }
      }
    } catch (_) {}
    return out;
  }

  static String _resolve(String baseDir, String target) {
    if (target.startsWith('/')) return target.substring(1);
    final segments = <String>[
      ...baseDir.split('/').where((s) => s.isNotEmpty),
      ...target.split('/').where((s) => s.isNotEmpty),
    ];
    final normalized = <String>[];
    for (final s in segments) {
      if (s == '.') continue;
      if (s == '..') {
        if (normalized.isNotEmpty) normalized.removeLast();
      } else {
        normalized.add(s);
      }
    }
    return normalized.join('/');
  }

  static String? _decodeUtf8(Uint8List? bytes) {
    if (bytes == null) return null;
    return utf8.decode(bytes, allowMalformed: true);
  }
}
