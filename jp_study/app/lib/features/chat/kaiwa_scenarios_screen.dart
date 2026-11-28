import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/chat/kaiwa_scenarios.dart';
import 'chat_launcher.dart';

/// Chọn kịch bản Kaiwa: thẻ gồm tiêu đề, cấp JLPT và mục tiêu của người học.
class KaiwaScenariosScreen extends ConsumerWidget {
  const KaiwaScenariosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn tình huống')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final s in kaiwaScenarios)
            Card(
              key: ValueKey('kaiwa_${s.id}'),
              child: ListTile(
                title: Text(s.titleVi),
                subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text('Mục tiêu: ${s.goalVi}')),
                trailing: Chip(label: Text(s.level)),
                onTap: () => openKaiwaChat(context, ref, s),
              ),
            ),
        ],
      ),
    );
  }
}
