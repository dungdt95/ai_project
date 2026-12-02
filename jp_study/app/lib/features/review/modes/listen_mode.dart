import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/srs/review_card_plan.dart';
import '../../../data/srs/review_mode.dart';
import '../../../data/srs/review_service.dart';
import 'card_back.dart';
import 'mode_face.dart';

/// Chế độ nghe (M7.3): ẩn chữ, tự phát audio từ ngay khi hiện thẻ (luôn tự phát, không phụ thuộc cài đặt tự phát
/// của flashcard), có nút phát lại. Mặt sau như lật thẻ nhưng hiện thêm từ.
class ListenModeFace extends ConsumerStatefulWidget {
  const ListenModeFace({super.key, required this.entry, required this.revealed, required this.plan});

  final ReviewEntry entry;
  final bool revealed;
  final CardPlan plan;

  @override
  ConsumerState<ListenModeFace> createState() => _ListenModeFaceState();
}

class _ListenModeFaceState extends ConsumerState<ListenModeFace> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _play();
    });
  }

  Future<void> _play() async {
    final plan = widget.plan;
    final mediaDir = plan.mediaDir;
    if (mediaDir == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final err = await ref.read(packAudioPlayerProvider).play(mediaDir, plan.audioRef);
    if (err != null && messenger != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(vocabProvider(widget.entry.uid)).asData?.value;
    if (v == null) return const MissingFace();
    final scheme = Theme.of(context).colorScheme;
    return ModeFace(
      mode: ReviewMode.listen,
      revealed: widget.revealed,
      front: Column(
        key: const ValueKey('card_front'),
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(Icons.hearing, size: 72, color: scheme.primary),
          Text('Nghe và nhớ lại từ này', style: Theme.of(context).textTheme.titleMedium),
          FilledButton.tonalIcon(
            key: const ValueKey('listen_replay'),
            onPressed: _play,
            icon: const Icon(Icons.replay),
            label: const Text('Phát lại'),
          ),
        ],
      ),
      back: vocabBack(context, v, withHead: true),
    );
  }
}
