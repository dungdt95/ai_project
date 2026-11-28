import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m11_providers.dart';
import '../../data/commute/commute_models.dart';
import 'commute_now_playing.dart';

/// Màn điều khiển Nghe rảnh tay (M11.2): chọn nguồn, tốc độ, khoảng nghỉ, hẹn giờ tắt và điều khiển phát.
/// Nghe thụ động: không ghi `review_logs`/`srs_cards`.
class CommuteScreen extends ConsumerStatefulWidget {
  const CommuteScreen({super.key});

  @override
  ConsumerState<CommuteScreen> createState() => _CommuteScreenState();
}

class _CommuteScreenState extends ConsumerState<CommuteScreen> {
  CommuteSource _source = CommuteSource.forgetful;
  String? _lessonUid;
  double _speed = 1.0;
  double _gapSeconds = defaultCommuteGap.inMilliseconds / 1000;
  int? _sleepMinutes;
  bool _loading = false, _ttsNoticed = false;
  String? _message;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Làm mới số phút còn lại của hẹn giờ tắt.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _sleepMinutes != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final player = ref.read(commutePlayerProvider);
    final load = ref.read(commutePlaylistLoaderProvider);
    if (_source == CommuteSource.lesson && _lessonUid == null) {
      setState(() => _message = 'Hãy chọn một bài học.');
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final playlist = await load(_source, lessonUid: _lessonUid);
      if (!mounted) return;
      if (playlist.isEmpty) {
        setState(() => _message = _emptyMessage(_source));
        return;
      }
      final sleep = _sleepMinutes; // start() dừng phiên cũ nên có thể xoá lựa chọn: giữ lại để áp dụng sau
      player
        ..setSpeed(_speed)
        ..setGap(Duration(milliseconds: (_gapSeconds * 1000).round()));
      await player.start(playlist);
      player.setSleepTimer(sleep);
      if (mounted) setState(() => _sleepMinutes = sleep);
    } on Object catch (e) {
      if (mounted) setState(() => _message = 'Không bắt đầu được: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static String _emptyMessage(CommuteSource s) => switch (s) {
    CommuteSource.lesson => 'Bài này chưa có mục nào để nghe (thiếu file âm thanh hoặc nghĩa).',
    CommuteSource.forgetful => 'Chưa có thẻ hay quên nào có âm thanh. Học và ôn thêm rồi quay lại nhé.',
    CommuteSource.due => 'Hiện không có thẻ nào đến hạn để nghe.',
  };

  void _setSleep(int? minutes) {
    final player = ref.read(commutePlayerProvider);
    setState(() => _sleepMinutes = minutes);
    if (player.state.isActive) player.setSleepTimer(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(commutePlayerProvider);
    ref.listen(commuteStateProvider, (_, next) {
      final s = next.asData?.value;
      if (s != null && s.isActive && s.ttsUnavailable && !_ttsNoticed) {
        _ttsNoticed = true;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            key: ValueKey('commute_tts_snack'),
            content: Text('Máy chưa có giọng đọc tiếng Việt: bỏ qua phần đọc nghĩa, nghĩa hiện trên thông báo.'),
          ),
        );
      }
      if (s != null && !s.isActive && _sleepMinutes != null && mounted) setState(() => _sleepMinutes = null);
    });
    final state = ref.watch(commuteStateProvider).asData?.value ?? player.state;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Nghe rảnh tay')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (state.isActive) CommuteNowPlaying(state: state, player: player),
          if (state.finished && !state.isActive)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Đã nghe hết danh sách.', key: ValueKey('commute_finished')),
            ),
          Text('Nguồn nội dung', style: text.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in CommuteSource.values)
                ChoiceChip(
                  key: ValueKey('commute_source_${s.name}'),
                  label: Text(s.label),
                  selected: _source == s,
                  onSelected: (_) => setState(() => _source = s),
                ),
            ],
          ),
          if (_source == CommuteSource.lesson) _lessonPicker(),
          const SizedBox(height: 16),
          Text('Tốc độ phát: ${_speed.toStringAsFixed(2)}x', style: text.titleSmall),
          Slider(
            key: const ValueKey('commute_speed'),
            value: _speed,
            min: commuteSpeedMin,
            max: commuteSpeedMax,
            divisions: 10,
            label: '${_speed.toStringAsFixed(2)}x',
            onChanged: (v) {
              setState(() => _speed = v);
              player.setSpeed(v);
            },
          ),
          Text('Khoảng nghỉ giữa từ và nghĩa: ${_gapSeconds.toStringAsFixed(1)} giây', style: text.titleSmall),
          Slider(
            key: const ValueKey('commute_gap'),
            value: _gapSeconds,
            min: commuteGapMin.inMilliseconds / 1000,
            max: commuteGapMax.inMilliseconds / 1000,
            divisions: 4,
            label: '${_gapSeconds.toStringAsFixed(1)} s',
            onChanged: (v) {
              setState(() => _gapSeconds = v);
              player.setGap(Duration(milliseconds: (v * 1000).round()));
            },
          ),
          const SizedBox(height: 8),
          _sleepPicker(player.sleepRemaining),
          const SizedBox(height: 16),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _message!,
                key: const ValueKey('commute_message'),
                style: TextStyle(color: _errorColor()),
              ),
            ),
          FilledButton.icon(
            key: const ValueKey('commute_start'),
            onPressed: _loading ? null : _start,
            icon: const Icon(Icons.headphones),
            label: Text(state.isActive ? 'Phát lại từ đầu' : 'Bắt đầu nghe'),
          ),
          const SizedBox(height: 12),
          Text('Nghe thụ động không tính vào lịch ôn tập hay chuỗi ngày học.', style: text.bodySmall),
        ],
      ),
    );
  }

  Color _errorColor() => Theme.of(context).colorScheme.error;

  Widget _lessonPicker() {
    final lessons = ref.watch(commuteLessonsProvider).asData?.value ?? const [];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DropdownButton<String>(
        key: const ValueKey('commute_lesson'),
        isExpanded: true,
        hint: const Text('Chọn bài học'),
        value: lessons.any((l) => l.lesson.uid == _lessonUid) ? _lessonUid : null,
        items: [
          for (final l in lessons)
            DropdownMenuItem(value: l.lesson.uid, child: Text('${l.pack.name} · ${l.lesson.title}')),
        ],
        onChanged: (v) => setState(() => _lessonUid = v),
      ),
    );
  }

  Widget _sleepPicker(Duration? remaining) {
    final text = Theme.of(context).textTheme;
    final left = remaining == null ? null : (remaining.inSeconds / 60).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          left == null || _sleepMinutes == null ? 'Hẹn giờ tắt' : 'Hẹn giờ tắt (còn $left phút)',
          style: text.titleSmall,
          key: const ValueKey('commute_sleep_label'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              key: const ValueKey('commute_sleep_off'),
              label: const Text('Tắt'),
              selected: _sleepMinutes == null,
              onSelected: (_) => _setSleep(null),
            ),
            for (final m in commuteSleepChoices)
              ChoiceChip(
                key: ValueKey('commute_sleep_$m'),
                label: Text('$m phút'),
                selected: _sleepMinutes == m,
                onSelected: (_) => _setSleep(m),
              ),
          ],
        ),
      ],
    );
  }
}
