import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/widgets/ruby_text.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final ctl = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Hiển thị furigana'),
            subtitle: const Text('Chữ đọc nhỏ phía trên chữ Hán, áp dụng toàn app'),
            value: s.showFurigana,
            onChanged: ctl.setShowFurigana,
          ),
          SwitchListTile(
            key: const ValueKey('auto_play_switch'),
            title: const Text('Tự phát âm flashcard'),
            subtitle: const Text('Phát audio của từ khi hiện thẻ'),
            value: s.autoPlayAudio,
            onChanged: ctl.setAutoPlayAudio,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: RubyText('{毎朝|まいあさ}パンを{食|た}べます。', style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('Ôn tập', style: Theme.of(context).textTheme.titleSmall),
          ),
          ListTile(
            title: Text('Thẻ mới mỗi ngày: ${s.dailyNewCards}'),
            subtitle: Slider(
              key: const ValueKey('daily_new_slider'),
              value: s.dailyNewCards.toDouble().clamp(0, 100),
              max: 100,
              divisions: 20,
              label: '${s.dailyNewCards}',
              onChanged: (v) => ctl.setDailyNewCards(v.round()),
            ),
          ),
          ListTile(
            title: Text('Mức nhớ mong muốn: ${(s.targetRetention * 100).round()}%'),
            subtitle: Slider(
              key: const ValueKey('retention_slider'),
              value: s.targetRetention,
              min: 0.7,
              max: 0.99,
              divisions: 29,
              label: '${(s.targetRetention * 100).round()}%',
              onChanged: ctl.setTargetRetention,
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text('Giao diện', style: Theme.of(context).textTheme.titleSmall),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Theo máy'), icon: Icon(Icons.brightness_auto)),
                ButtonSegment(value: ThemeMode.light, label: Text('Sáng'), icon: Icon(Icons.light_mode)),
                ButtonSegment(value: ThemeMode.dark, label: Text('Tối'), icon: Icon(Icons.dark_mode)),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => ctl.setThemeMode(v.single),
            ),
          ),
          const Divider(),
          ListTile(
            key: const ValueKey('settings_backup'),
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Sao lưu & khôi phục'),
            subtitle: const Text('File .jpbackup hoặc Google Drive'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.backup),
          ),
        ],
      ),
    );
  }
}
