import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/sleep_timer.dart';
import '../../../core/audio/sleep_timer_provider.dart';

const _accent = Color(0xFF1DB954);

String _fmt(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Nút đồng hồ trên AppBar; chỉ widget này (và [_Countdown]) rebuild theo hẹn giờ.
class SleepTimerButton extends ConsumerWidget {
  const SleepTimerButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(sleepTimerProvider.select((s) => s.mode));
    final active = mode != SleepTimerMode.off;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mode == SleepTimerMode.timed) const _Countdown(),
        IconButton(
          tooltip: 'Hẹn giờ tắt',
          icon: Icon(active ? Icons.bedtime : Icons.bedtime_outlined,
              color: active ? _accent : Colors.white60),
          onPressed: () => _showSheet(context),
        ),
      ],
    );
  }

  void _showSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF282828),
      builder: (_) => const _SleepSheet(),
    );
  }
}

class _Countdown extends ConsumerWidget {
  const _Countdown();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remaining = ref.watch(sleepRemainingProvider).valueOrNull ?? Duration.zero;
    return Text(_fmt(remaining),
        style: const TextStyle(color: _accent, fontSize: 13, fontWeight: FontWeight.w600));
  }
}

class _SleepSheet extends ConsumerWidget {
  const _SleepSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(sleepTimerProvider.select((s) => s.mode));
    final timer = ref.read(sleepTimerProvider.notifier);

    Widget option(String label, VoidCallback onTap, {bool selected = false}) => ListTile(
          title: Text(label, style: TextStyle(color: selected ? _accent : Colors.white)),
          trailing: selected ? const Icon(Icons.check, color: _accent) : null,
          onTap: () {
            onTap();
            Navigator.of(context).pop();
          },
        );

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Hẹn giờ tắt',
                  style: TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
          if (mode == SleepTimerMode.timed)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Align(alignment: Alignment.centerLeft, child: _Countdown()),
            ),
          for (final m in const [15, 30, 60])
            option('$m phút', () => timer.startTimed(Duration(minutes: m))),
          option('Hết bài hiện tại', timer.startEndOfTrack,
              selected: mode == SleepTimerMode.endOfTrack),
          if (mode != SleepTimerMode.off) option('Tắt hẹn giờ', timer.cancel),
        ],
      ),
    );
  }
}
