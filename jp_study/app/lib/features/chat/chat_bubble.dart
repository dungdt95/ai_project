import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart' show stripRubyLenient;

import '../../app/m5_providers.dart' show notesRepositoryProvider;
import '../../core/widgets/ruby_text.dart';
import '../../data/chat/chat_models.dart';
import '../../data/chat/coach_verdict.dart';
import 'chat_speak_button.dart';
import 'chat_tokens.dart';
import 'message_text.dart';

/// Bong bóng một tin nhắn. [id] null = tin đang stream (chưa ghi DB).
class ChatBubble extends ConsumerWidget {
  const ChatBubble({
    super.key,
    required this.id,
    required this.role,
    required this.text,
    required this.status,
    this.speakable = false,
    this.coachMode = false,
  });

  final int? id;
  final String role, status, text;

  /// Hiện nút loa đọc tiếng Nhật trên tin của bot (chế độ AI).
  final bool speakable;

  /// Sentence Coach: hiện nhãn đánh giá (chip màu) nếu đọc được dòng `Đánh giá:`.
  final bool coachMode;

  bool get _isUser => role == ChatRole.user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    if (role == ChatRole.systemNote) {
      final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
        // Ghi chú có ruby (giới thiệu mục Coach/Kaiwa) hiện từng dòng bằng RubyText; không có ruby giữ nguyên Text.
        child: text.contains('{') && text.contains('|')
            ? Column(
                key: ValueKey('msg_$id'),
                children: [
                  for (final line in text.split('\n'))
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [RubyText(line, style: style, lenient: true)],
                    ),
                ],
              )
            : Text(text, key: ValueKey('msg_$id'), textAlign: TextAlign.center, style: style),
      );
    }
    final isError = status == ChatStatus.error;
    final bg = _isUser
        ? scheme.primaryContainer
        : isError
        ? scheme.errorContainer
        : scheme.surfaceContainerHighest;
    final fg = _isUser
        ? scheme.onPrimaryContainer
        : isError
        ? scheme.onErrorContainer
        : scheme.onSurface;
    final base = Theme.of(context).textTheme.bodyLarge?.copyWith(color: fg) ?? TextStyle(color: fg);
    final canAct = !_isUser && !isError && id != null && text.trim().isNotEmpty;
    final verdict = coachMode && !_isUser && !isError ? parseCoachVerdict(text) : null;
    return Align(
      alignment: _isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.88),
        child: Container(
          key: ValueKey(id == null ? 'msg_streaming' : 'msg_$id'),
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (verdict != null) _VerdictChip(verdict, id: id),
              if (_isUser || isError)
                Text(text, style: base)
              else if (verdict != null)
                ChatMessageText(withoutVerdictLine(text), style: base)
              else
                ChatMessageText(text, style: base),
              if (status == ChatStatus.partial)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('(chưa hoàn tất)', style: base.copyWith(fontSize: 12, fontStyle: FontStyle.italic)),
                ),
              if (canAct)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: ValueKey('copy_$id'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Chép',
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        await Clipboard.setData(ClipboardData(text: stripRubyLenient(text)));
                        messenger.showSnackBar(const SnackBar(content: Text('Đã chép tin nhắn.')));
                      },
                    ),
                    if (speakable) SpeakButton(id: id!, text: text),
                    IconButton(
                      key: ValueKey('save_note_$id'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Lưu vào Sổ tay',
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      onPressed: () => showSaveToNotesDialog(context, ref, text),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nhãn đánh giá của Sentence Coach (chip màu).
class _VerdictChip extends StatelessWidget {
  const _VerdictChip(this.verdict, {required this.id});

  final CoachVerdict verdict;
  final int? id;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        key: ValueKey('coach_verdict_${id ?? 'streaming'}'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: CoachColors.background(scheme, verdict),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          verdict.label,
          style: TextStyle(fontWeight: FontWeight.bold, color: CoachColors.foreground(scheme, verdict)),
        ),
      ),
    );
  }
}

/// Tiêu đề gợi ý cho ghi chú: dòng đầu tiên đã bỏ ruby, `**`, ❌/✅, tối đa 40 ký tự.
String suggestNoteTitle(String message) {
  final first = message
      .split('\n')
      .map((l) => stripRubyLenient(l).replaceAll('**', '').replaceAll(RegExp(r'^[\s•*\-❌✅]+'), '').trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => 'Ghi chú từ Sensei');
  return first.length > 40 ? '${first.substring(0, 40)}…' : first;
}

/// Hộp thoại "Lưu vào Sổ tay": tạo `personal_notes` với nội dung tin nhắn đã bỏ ruby làm `note`.
Future<void> showSaveToNotesDialog(BuildContext context, WidgetRef ref, String message) async {
  final title = TextEditingController(text: suggestNoteTitle(message));
  var kind = 'grammar';
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Lưu vào Sổ tay'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('note_title_field'),
              controller: title,
              decoration: const InputDecoration(labelText: 'Tiêu đề'),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'grammar', label: Text('Ngữ pháp')),
                ButtonSegment(value: 'vocab', label: Text('Từ vựng')),
              ],
              selected: {kind},
              onSelectionChanged: (v) => setState(() => kind = v.single),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(
            key: const ValueKey('note_save'),
            onPressed: () => Navigator.pop(ctx, title.text.trim().isNotEmpty),
            child: const Text('Lưu'),
          ),
        ],
      ),
    ),
  );
  final t = title.text.trim();
  if (ok != true) return;
  await ref.read(notesRepositoryProvider).add(itemType: kind, title: t, note: stripRubyLenient(message).trim());
  messenger.showSnackBar(const SnackBar(content: Text('Đã lưu vào Sổ tay.')));
}
