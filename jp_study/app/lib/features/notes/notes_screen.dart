import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m5_providers.dart';
import '../../app/providers.dart';
import 'note_editor.dart';

/// Sổ tay cá nhân: danh sách, thêm/sửa/xoá; ghi chú có thể đưa vào ôn tập SRS.
class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(notesProvider);
    final inReview = ref.watch(srsCardUidsProvider).asData?.value ?? const <String>{};
    return Scaffold(
      appBar: AppBar(title: const Text('Sổ tay')),
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('notes_add'),
        tooltip: 'Thêm ghi chú',
        onPressed: () => showNoteEditor(context),
        child: const Icon(Icons.add),
      ),
      body: notes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không đọc được sổ tay: $e')),
        data: (list) => list.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Sổ tay trống. Bấm + để thêm từ hoặc mẫu câu bạn gặp ngoài đời.',
                    key: ValueKey('notes_empty'),
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.only(bottom: 88),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final n = list[i];
                  return ListTile(
                    key: ValueKey('note_${n.uid}'),
                    leading: Icon(n.itemType == 'grammar' ? Icons.rule : Icons.translate),
                    title: Text(n.title),
                    subtitle: Text([?n.reading, ?n.meaningVi].join(' · ')),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (inReview.contains(n.uid)) const Icon(Icons.replay_circle_filled_outlined, size: 20),
                        IconButton(
                          key: ValueKey('delete_${n.uid}'),
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Xoá',
                          onPressed: () => confirmAndDeleteNote(context, ref, n),
                        ),
                      ],
                    ),
                    onTap: () => showNoteEditor(context, note: n),
                  );
                },
              ),
      ),
    );
  }
}
