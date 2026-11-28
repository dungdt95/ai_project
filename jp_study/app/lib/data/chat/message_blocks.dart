/// Tách tin nhắn của AI thành các khối hiển thị nhẹ (thay cho thư viện Markdown): đoạn, gạch đầu dòng,
/// `**đậm**`, dòng bắt đầu ❌/✅. Thuần Dart để test; widget chỉ việc vẽ.
library;

enum BlockKind { paragraph, bullet, bad, good }

/// Một đoạn chữ trong khối; [bold] khi nằm giữa cặp `**`.
class InlineRun {
  const InlineRun(this.text, {this.bold = false});

  final String text;
  final bool bold;

  @override
  bool operator ==(Object other) => other is InlineRun && other.text == text && other.bold == bold;

  @override
  int get hashCode => Object.hash(text, bold);

  @override
  String toString() => bold ? '**$text**' : text;
}

class MessageBlock {
  const MessageBlock(this.kind, this.runs);

  final BlockKind kind;
  final List<InlineRun> runs;

  String get plainText => runs.map((r) => r.text).join();

  @override
  bool operator ==(Object other) => other is MessageBlock && other.kind == kind && _same(other.runs, runs);

  @override
  int get hashCode => Object.hash(kind, Object.hashAll(runs));

  @override
  String toString() => '$kind$runs';
}

bool _same(List<InlineRun> a, List<InlineRun> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

final _bulletPrefix = RegExp(r'^\s*[-*•]\s+');

/// Tách [text] thành các khối. Dòng trống ngăn cách đoạn; các dòng thường liền nhau gộp thành một đoạn
/// (nối bằng `\n`); mỗi dòng gạch đầu dòng/❌/✅ là một khối riêng.
List<MessageBlock> parseMessageBlocks(String text) {
  final blocks = <MessageBlock>[];
  final para = <String>[];
  void flushPara() {
    if (para.isEmpty) return;
    blocks.add(MessageBlock(BlockKind.paragraph, parseInlineRuns(para.join('\n'))));
    para.clear();
  }

  for (final raw in text.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      flushPara();
      continue;
    }
    final t = line.trimLeft();
    if (t.startsWith('❌')) {
      flushPara();
      blocks.add(MessageBlock(BlockKind.bad, parseInlineRuns(t)));
    } else if (t.startsWith('✅')) {
      flushPara();
      blocks.add(MessageBlock(BlockKind.good, parseInlineRuns(t)));
    } else if (_bulletPrefix.hasMatch(line)) {
      flushPara();
      blocks.add(MessageBlock(BlockKind.bullet, parseInlineRuns(line.replaceFirst(_bulletPrefix, ''))));
    } else {
      para.add(line);
    }
  }
  flushPara();
  return blocks;
}

/// Tách `**đậm**`. Dấu `**` lẻ (không có cặp đóng) giữ nguyên như chữ thường; cặp rỗng `****` bị bỏ.
List<InlineRun> parseInlineRuns(String s) {
  final parts = s.split('**');
  // Với n dấu `**` thì chỉ n ~/ 2 cặp đầy đủ; phần "mở" cuối cùng không có cặp đóng là chữ thường.
  final lastClosedIndex = ((parts.length - 1) ~/ 2) * 2; // chỉ số lẻ lớn nhất có cặp đóng = lastClosedIndex - 1
  final out = <InlineRun>[];
  void add(String t, {required bool bold}) {
    if (t.isEmpty) return;
    if (out.isNotEmpty && out.last.bold == bold) {
      out[out.length - 1] = InlineRun(out.last.text + t, bold: bold);
    } else {
      out.add(InlineRun(t, bold: bold));
    }
  }

  for (var i = 0; i < parts.length; i++) {
    if (i.isOdd && i < lastClosedIndex) {
      add(parts[i], bold: true);
    } else if (i.isOdd) {
      add('**${parts[i]}', bold: false); // dấu mở không có dấu đóng
    } else {
      add(parts[i], bold: false);
    }
  }
  return out;
}
