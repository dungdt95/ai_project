import 'dart:io';

import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart';

import '../exam_format.dart';
import '../../../core/widgets/ruby_text.dart';
import '../exam_audio_controller.dart';
import '../exam_room_controller.dart';

/// Ảnh minh hoạ (nếu có) + bộ điều khiển nghe của một câu `listening_mcq`.
/// Thi thật (phần nghe 1 lần): chỉ nút Phát bấm được 1 lần, không tua, không tạm dừng, ẩn script.
/// Luyện tập: phát lại, tua, tốc độ 0.75/1.0/1.25x, lặp A–B, xem script.
class ListeningPanel extends StatefulWidget {
  const ListeningPanel({super.key, required this.room, required this.question});

  final ExamRoomController room;
  final ListeningMcqQuestion question;

  @override
  State<ListeningPanel> createState() => _ListeningPanelState();
}

class _ListeningPanelState extends State<ListeningPanel> {
  bool _showScript = false;

  ExamRoomController get _room => widget.room;
  ListeningMcqQuestion get _q => widget.question;

  Future<void> _play() async {
    final err = await _room.playListening(_q);
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final single = _room.engine.isSinglePlay(_q.uid);
    final imagePath = _q.imageRef == null ? null : _room.resolveAudio(_room.data.mediaDir, _q.imageRef!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_q.promptJp != null && _q.promptJp!.isNotEmpty) ...[
          RubyText(_q.promptJp!, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
        ],
        if (imagePath != null) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: Image.file(
              File(imagePath),
              key: const ValueKey('listening_image'),
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 8),
        ],
        ListenableBuilder(
          listenable: _room.audio,
          builder: (context, _) => single ? _strict(context, _room.audio) : _free(context, _room.audio),
        ),
        if (!single) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            key: const ValueKey('toggle_script'),
            onPressed: () => setState(() => _showScript = !_showScript),
            icon: Icon(_showScript ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            label: Text(_showScript ? 'Ẩn script' : 'Hiện script'),
          ),
          if (_showScript) ...[
            RubyText(_q.scriptJp, key: const ValueKey('script_jp'), style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 6),
            Text(_q.scriptVi, key: const ValueKey('script_vi')),
          ],
        ],
      ],
    );
  }

  Widget _strict(BuildContext context, ExamAudioController a) {
    final played = _room.engine.hasPlayed(_q.uid);
    final progress = a.duration > Duration.zero ? a.position.inMilliseconds / a.duration.inMilliseconds : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('listen_play'),
          onPressed: played ? null : _play,
          icon: Icon(played ? Icons.check : Icons.play_arrow),
          label: Text(played ? (a.playing ? 'Đang phát…' : 'Đã phát') : 'Phát (chỉ 1 lần)'),
        ),
        if (played) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(value: progress?.clamp(0.0, 1.0)), // không tương tác: không tua được
        ],
        const SizedBox(height: 4),
        Text(
          'Thi thật: mỗi câu chỉ nghe 1 lần, không tua và không tạm dừng.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _free(BuildContext context, ExamAudioController a) {
    final maxMs = a.duration.inMilliseconds;
    final value = maxMs <= 0 ? 0.0 : a.position.inMilliseconds.clamp(0, maxMs).toDouble();
    final ab = a.ab;
    final abLabel = ab.a == null
        ? 'Đặt A'
        : ab.b == null
        ? 'Đặt B (A=${formatClock(ab.a!)})'
        : 'Xoá A–B';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton.filled(
              key: const ValueKey('listen_play'),
              iconSize: 32,
              onPressed: a.playing ? a.pause : _play,
              icon: Icon(a.playing ? Icons.pause : Icons.play_arrow),
              tooltip: a.playing ? 'Tạm dừng' : 'Phát',
            ),
            Expanded(
              child: Slider(
                key: const ValueKey('listen_seek'),
                value: value,
                max: maxMs <= 0 ? 1 : maxMs.toDouble(),
                onChanged: maxMs <= 0 ? null : (v) => a.seek(Duration(milliseconds: v.round())),
              ),
            ),
            Text('${formatClock(a.position)} / ${formatClock(a.duration)}'),
          ],
        ),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final s in ExamAudioController.speeds)
              ChoiceChip(
                key: ValueKey('speed_$s'),
                label: Text('${s}x'),
                selected: a.speed == s,
                onSelected: (_) => a.setSpeed(s),
              ),
            OutlinedButton(key: const ValueKey('ab_button'), onPressed: a.markAb, child: Text(abLabel)),
          ],
        ),
      ],
    );
  }
}
