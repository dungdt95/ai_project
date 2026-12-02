import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/providers.dart';
import '../../core/widgets/ruby_text.dart';

/// Nút phát audio cục bộ. File thiếu/lỗi -> SnackBar tiếng Việt (không crash).
class AudioButton extends ConsumerWidget {
  const AudioButton({super.key, required this.mediaDir, required this.audioRef, this.tooltip = 'Nghe'});

  final String mediaDir;
  final String? audioRef;
  final String tooltip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: tooltip,
      icon: const Icon(Icons.volume_up_outlined),
      onPressed: audioRef == null
          ? null
          : () async {
              final messenger = ScaffoldMessenger.of(context);
              final err = await ref.read(packAudioPlayerProvider).play(mediaDir, audioRef);
              if (err != null) {
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(err)));
              }
            },
    );
  }
}

/// Nút "Thêm vào ôn tập" / trạng thái "Đã trong ôn tập" cho một mục (`itemType`: vocab|kanji|grammar).
class AddToReviewButton extends ConsumerWidget {
  const AddToReviewButton({super.key, required this.uid, required this.itemType});

  final String uid;
  final String itemType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inReview = ref.watch(srsCardUidsProvider).asData?.value.contains(uid) ?? false;
    if (inReview) {
      return FilledButton.tonalIcon(
        key: const ValueKey('in_review'),
        onPressed: null,
        icon: const Icon(Icons.check),
        label: const Text('Đã trong ôn tập'),
      );
    }
    return FilledButton.icon(
      key: const ValueKey('add_review'),
      icon: const Icon(Icons.add),
      label: const Text('Thêm vào ôn tập'),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        await ref.read(srsRepositoryProvider).addCard(uid, itemType);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Đã thêm vào ôn tập.')));
      },
    );
  }
}

/// Thông báo kết quả sau khi thêm nhiều thẻ.
void showAddedSnack(BuildContext context, int added, int total) {
  final skipped = total - added;
  final msg = added == 0
      ? 'Tất cả $total mục đã có trong ôn tập.'
      : 'Đã thêm $added thẻ vào ôn tập${skipped > 0 ? ' ($skipped thẻ đã có sẵn)' : ''}.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Một câu ví dụ: ruby + nghĩa + nút nghe (nếu có audio).
/// Có [grammarPattern] thì tô cụm ngữ pháp trong câu: ưu tiên `example.highlight` (M10) nếu có,
/// không thì heuristic theo pattern (M7); không khớp thì không tô.
class ExampleTile extends StatelessWidget {
  const ExampleTile({super.key, required this.example, required this.mediaDir, this.grammarPattern});

  final Example example;
  final String mediaDir;
  final String? grammarPattern;

  @override
  Widget build(BuildContext context) {
    final range = grammarPattern == null && example.highlight == null
        ? null
        : grammarHighlightRange(example.jp, pattern: grammarPattern ?? '', highlight: example.highlight);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RubyText(
                  example.jp,
                  style: Theme.of(context).textTheme.titleMedium,
                  highlight: range == null ? null : TextRange(start: range.start, end: range.end),
                ),
                const SizedBox(height: 2),
                Text(example.vi, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          if (example.audioRef != null)
            AudioButton(mediaDir: mediaDir, audioRef: example.audioRef, tooltip: 'Nghe câu ví dụ'),
        ],
      ),
    );
  }
}

/// Dòng "Nhãn: giá trị" cho màn chi tiết; bỏ qua nếu giá trị rỗng.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    if (value == null || value!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value!, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}

/// Tải dữ liệu bất đồng bộ + xử lý loading/lỗi/không có (gói bị tắt hoặc bị xoá).
Widget asyncBody<T>(AsyncValue<T?> v, Widget Function(T data) builder) => v.when(
  loading: () => const Center(child: CircularProgressIndicator()),
  error: (e, _) => Center(
    child: Padding(padding: const EdgeInsets.all(24), child: Text('Không tải được nội dung: $e')),
  ),
  data: (d) => d == null
      ? const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Không tìm thấy nội dung. Gói chứa mục này có thể đã bị tắt hoặc xoá.',
              textAlign: TextAlign.center,
            ),
          ),
        )
      : builder(d),
);
