import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../library/domain/song.dart';
import '../domain/lrc_parser.dart';
import '../domain/lyrics_data.dart';
import '../domain/lyrics_editor_ops.dart';
import 'lyrics_provider.dart';
import 'tap_sync_screen.dart';

/// Trình chỉnh sửa lời bài hát toàn màn hình, tối ưu thao tác chạm trên điện thoại:
/// - Chế độ **Danh sách câu**: chọn 1 câu hoặc nhiều câu (có nút "Chọn cả đoạn"),
///   Sao chép, Nhân đôi, Xoá, kéo thả đổi thứ tự, và chạm "+ Dán vào đây" đúng vị trí mong muốn.
/// - Chế độ **Văn bản thô**: dán nhanh nguyên bài lời mới từ Chrome/Zalo hoặc sửa `.lrc`.
class LyricsEditorScreen extends ConsumerStatefulWidget {
  const LyricsEditorScreen({
    super.key,
    required this.song,
    this.initialRaw = '',
  });

  final Song song;
  final String initialRaw;

  @override
  ConsumerState<LyricsEditorScreen> createState() => _LyricsEditorScreenState();
}

class _LyricsEditorScreenState extends ConsumerState<LyricsEditorScreen> {
  static const _maxUndo = 30;

  late List<String> _lines;
  final List<List<String>> _undoStack = [];
  final Set<int> _selected = {};
  List<String> _clipboard = [];

  bool _rawMode = false;
  late final TextEditingController _rawCtrl;

  @override
  void initState() {
    super.initState();
    _lines = extractPlainLines(widget.initialRaw);
    _rawCtrl = TextEditingController(
      text: widget.initialRaw.trim().isEmpty
          ? ''
          : _lines.join('\n'),
    );
    // Nếu chưa có câu nào thì mở sẵn chế độ Văn bản để người dùng dán nhanh nguyên bài.
    if (_lines.isEmpty) _rawMode = true;
  }

  @override
  void dispose() {
    _rawCtrl.dispose();
    super.dispose();
  }

  void _commit(List<String> next, {bool clearSelection = false}) {
    _undoStack.add([..._lines]);
    if (_undoStack.length > _maxUndo) _undoStack.removeAt(0);
    setState(() {
      _lines = next;
      if (clearSelection) _selected.clear();
    });
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _lines = _undoStack.removeLast();
      _selected.clear();
    });
  }

  void _toggleMode() {
    if (_rawMode) {
      final parsed = extractPlainLines(_rawCtrl.text);
      setState(() {
        _lines = parsed;
        _selected.clear();
        _rawMode = false;
      });
    } else {
      _rawCtrl.text = _lines.join('\n');
      setState(() {
        _selected.clear();
        _rawMode = true;
      });
    }
  }

  void _toggleSelect(int index) {
    setState(() {
      if (_selected.contains(index)) {
        _selected.remove(index);
      } else {
        _selected.add(index);
      }
    });
  }

  bool get _canExpandRange {
    if (_selected.length < 2) return false;
    final sorted = _selected.toList()..sort();
    return (sorted.last - sorted.first + 1) > _selected.length;
  }

  void _expandRange() {
    setState(() {
      final expanded = expandRangeSelection(_selected, _lines.length);
      _selected
        ..clear()
        ..addAll(expanded);
    });
  }

  void _copySelected() {
    final copied = copySelectedLines(_lines, _selected);
    if (copied.isEmpty) return;
    Clipboard.setData(ClipboardData(text: copied.join('\n')));
    setState(() {
      _clipboard = copied;
      _selected.clear();
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(
            'Đã sao chép ${copied.length} câu — chạm "+ Dán vào đây" ở vị trí bạn muốn'),
        duration: const Duration(seconds: 2),
      ));
  }

  void _duplicateSelected() {
    if (_selected.isEmpty) return;
    final count = _selected.length;
    _commit(duplicateSelectedLines(_lines, _selected), clearSelection: true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Đã nhân đôi $count câu ngay phía dưới'),
        duration: const Duration(seconds: 2),
      ));
  }

  void _deleteSelected() {
    if (_selected.isEmpty) return;
    final count = _selected.length;
    _commit(deleteSelectedLines(_lines, _selected), clearSelection: true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Đã xoá $count câu'),
        duration: const Duration(seconds: 2),
      ));
  }

  void _pasteAt(int index) {
    if (_clipboard.isEmpty) return;
    final count = _clipboard.length;
    _commit(pasteLinesAt(_lines, _clipboard, index));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Đã dán $count câu vào vị trí ${index + 1}'),
        duration: const Duration(seconds: 1),
      ));
  }

  Future<void> _editSingleLine(int index) async {
    final ctrl = TextEditingController(text: _lines[index]);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: Text('Sửa câu ${index + 1}',
            style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 5,
          minLines: 2,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: const InputDecoration(
            hintText: 'Nhập nội dung câu (nhấn Enter để tách nhiều câu)...',
            hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
            filled: true,
            fillColor: Color(0xFF1A1A1A),
            border: OutlineInputBorder(borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Huỷ', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Cập nhật',
                style: TextStyle(
                    color: Color(0xFF1DB954), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated == null || !mounted) return;
    _commit(editLineAt(_lines, index, updated));
  }

  Future<void> _addNewLine() async {
    final ctrl = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text('Thêm câu mới',
            style: TextStyle(color: Colors.white, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 5,
          minLines: 2,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: const InputDecoration(
            hintText: 'Nhập 1 hoặc nhiều câu (mỗi dòng 1 câu)...',
            hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
            filled: true,
            fillColor: Color(0xFF1A1A1A),
            border: OutlineInputBorder(borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Huỷ', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Thêm',
                style: TextStyle(
                    color: Color(0xFF1DB954), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (added == null || !mounted) return;
    final parts = extractPlainLines(added);
    if (parts.isEmpty) return;
    _commit(pasteLinesAt(_lines, parts, _lines.length));
  }

  Future<void> _save({required bool openTapSync}) async {
    final rawText = _rawMode ? _rawCtrl.text.trim() : _lines.join('\n');
    final plainLines = extractPlainLines(rawText);
    if (plainLines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lời bài hát đang trống')),
      );
      return;
    }

    if (openTapSync) {
      // Lưu trước bản nháp lời thường để không mất công sửa nếu người dùng thoát giữa chừng.
      await ref.read(lyricsProvider.notifier).save(
            widget.song.id,
            LyricsEntry(
              raw: plainLines.join('\n'),
              offsetMs: 0,
              useSynced: false,
              source: 'manual',
            ),
          );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => TapSyncScreen(song: widget.song, lines: plainLines),
      ));
      return;
    }

    final parsed = parseLrc(rawText);
    await ref.read(lyricsProvider.notifier).save(
          widget.song.id,
          LyricsEntry(
            raw: rawText,
            offsetMs: 0,
            useSynced: parsed.hasTimestamps,
            source: 'manual',
          ),
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu lời bài hát')),
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSelection = !_rawMode && _selected.isNotEmpty;
    final hasClipboard = !_rawMode && _clipboard.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasSelection
                  ? 'Đã chọn ${_selected.length} câu'
                  : 'Chỉnh sửa lời',
              style: const TextStyle(fontSize: 16),
            ),
            Text(
              _rawMode
                  ? 'Chế độ văn bản thô'
                  : '${_lines.length} câu · Chạm ô vuông để chọn đoạn',
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
        actions: [
          if (!_rawMode && _undoStack.isNotEmpty)
            IconButton(
              tooltip: 'Hoàn tác',
              icon: const Icon(Icons.undo, color: Colors.amber),
              onPressed: _undo,
            ),
          TextButton.icon(
            onPressed: _toggleMode,
            icon: Icon(
              _rawMode ? Icons.view_list_rounded : Icons.notes_rounded,
              size: 18,
              color: const Color(0xFF1DB954),
            ),
            label: Text(
              _rawMode ? 'Từng câu' : 'Văn bản',
              style: const TextStyle(color: Color(0xFF1DB954), fontSize: 12),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Thanh thao tác khi đang chọn 1 hoặc nhiều câu ─────────────────
          if (hasSelection)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              color: const Color(0xFF1E2D24),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (_canExpandRange) ...[
                      _ActionChip(
                        icon: Icons.select_all,
                        label: 'Chọn cả đoạn',
                        color: Colors.amber,
                        onTap: _expandRange,
                      ),
                      const SizedBox(width: 8),
                    ],
                    _ActionChip(
                      icon: Icons.copy,
                      label: 'Sao chép',
                      color: const Color(0xFF1DB954),
                      onTap: _copySelected,
                    ),
                    const SizedBox(width: 8),
                    _ActionChip(
                      icon: Icons.control_point_duplicate,
                      label: 'Nhân đôi',
                      color: Colors.lightBlueAccent,
                      onTap: _duplicateSelected,
                    ),
                    const SizedBox(width: 8),
                    _ActionChip(
                      icon: Icons.delete_outline,
                      label: 'Xoá',
                      color: Colors.redAccent,
                      onTap: _deleteSelected,
                    ),
                    const SizedBox(width: 8),
                    _ActionChip(
                      icon: Icons.close,
                      label: 'Bỏ chọn',
                      color: Colors.white60,
                      onTap: () => setState(() => _selected.clear()),
                    ),
                  ],
                ),
              ),
            ),

          // ── Banner bộ nhớ đệm khi đã sao chép câu/đoạn ────────────────────
          if (hasClipboard)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFF1DB954).withValues(alpha: 0.16),
              child: Row(
                children: [
                  const Icon(Icons.content_paste,
                      color: Color(0xFF1DB954), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Đang giữ ${_clipboard.length} câu — chạm "+ Dán" tại vị trí muốn chèn',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _pasteAt(0),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Dán đầu bài',
                        style: TextStyle(
                            color: Color(0xFF1DB954),
                            fontSize: 12,
                            fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    tooltip: 'Xoá bộ nhớ dán',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close,
                        size: 18, color: Colors.white54),
                    onPressed: () => setState(() => _clipboard = []),
                  ),
                ],
              ),
            ),

          // ── Vùng nội dung chính ───────────────────────────────────────────
          Expanded(
            child: _rawMode ? _buildRawEditor() : _buildLineEditor(hasClipboard),
          ),

          // ── Thanh lưu & bắt nhịp ở chân màn hình ──────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              border: Border(top: BorderSide(color: Colors.white12)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _save(openTapSync: false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Lưu lời'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () => _save(openTapSync: true),
                      icon: const Icon(Icons.touch_app, size: 20),
                      label: const Text(
                        'Lưu & Bắt nhịp tay',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1DB954),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRawEditor() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: TextField(
        controller: _rawCtrl,
        maxLines: null,
        expands: true,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.5),
        decoration: InputDecoration(
          hintText:
              'Dán toàn bộ lời bài hát vào đây (mỗi dòng 1 câu), sau đó bấm "Từng câu" ở góc trên để dễ chọn đoạn copy/paste...',
          hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
          filled: true,
          fillColor: const Color(0xFF1B1B1B),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.all(14),
        ),
      ),
    );
  }

  Widget _buildLineEditor(bool hasClipboard) {
    if (_lines.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Chưa có câu nào',
                style: TextStyle(color: Colors.white54)),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _addNewLine,
              icon: const Icon(Icons.add),
              label: const Text('Thêm câu mới'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1DB954),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            itemCount: _lines.length,
            onReorder: (oldIdx, newIdx) {
              _commit(reorderLine(_lines, oldIdx, newIdx),
                  clearSelection: true);
            },
            itemBuilder: (ctx, i) {
              final selected = _selected.contains(i);
              return Column(
                key: ValueKey('line_${i}_${_lines[i]}'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFF1DB954).withValues(alpha: 0.18)
                          : const Color(0xFF1C1C1C),
                      borderRadius: BorderRadius.circular(10),
                      border: selected
                          ? Border.all(
                              color: const Color(0xFF1DB954), width: 1.2)
                          : null,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        if (_selected.isNotEmpty) {
                          _toggleSelect(i);
                        } else {
                          _editSingleLine(i);
                        }
                      },
                      onLongPress: () => _toggleSelect(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 6),
                        child: Row(
                          children: [
                            Checkbox(
                              value: selected,
                              activeColor: const Color(0xFF1DB954),
                              side: const BorderSide(color: Colors.white38),
                              visualDensity: VisualDensity.compact,
                              onChanged: (_) => _toggleSelect(i),
                            ),
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 11),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                _lines[i],
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    height: 1.35),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Sửa câu này',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.edit_outlined,
                                  size: 18, color: Colors.white38),
                              onPressed: () => _editSingleLine(i),
                            ),
                            ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 6),
                                child: Icon(Icons.drag_handle,
                                    color: Colors.white38, size: 20),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (hasClipboard)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8, bottom: 2),
                        child: TextButton.icon(
                          onPressed: () => _pasteAt(i + 1),
                          icon: const Icon(Icons.add,
                              size: 14, color: Color(0xFF1DB954)),
                          label: Text(
                            'Dán ${_clipboard.length} câu vào đây',
                            style: const TextStyle(
                                color: Color(0xFF1DB954), fontSize: 11.5),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            backgroundColor: const Color(0xFF1DB954)
                                .withValues(alpha: 0.12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: _addNewLine,
              icon: const Icon(Icons.add, color: Colors.white70, size: 18),
              label: const Text('Thêm câu vào cuối bài',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
