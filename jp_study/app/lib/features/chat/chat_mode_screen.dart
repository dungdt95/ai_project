import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat_launcher.dart';

/// Chọn chế độ cho cuộc trò chuyện mới. Sentence Coach và Kaiwa nhập vai ở đợt sau (M13) nên hiện "Sắp có".
class ChatModeScreen extends ConsumerWidget {
  const ChatModeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn chế độ')),
      body: ListView(
        children: [
          ListTile(
            key: const ValueKey('mode_free'),
            leading: const Icon(Icons.chat_bubble_outline),
            title: const Text('Hỏi tự do'),
            subtitle: const Text('Hỏi Sensei về từ vựng, ngữ pháp, cách phân biệt sắc thái (cần mạng và API key)'),
            onTap: () async {
              await openFreeChat(context, ref);
            },
          ),
          ListTile(
            key: const ValueKey('mode_drill'),
            leading: const Icon(Icons.quiz_outlined),
            title: const Text('Đố nhanh Sổ lỗi sai'),
            subtitle: const Text('Bot đố từ câu bạn từng sai, ngữ pháp liên quan và từ hay quên (không cần mạng)'),
            onTap: () async {
              await openDrillChat(context, ref);
            },
          ),
          const ListTile(
            key: ValueKey('mode_coach'),
            enabled: false,
            leading: Icon(Icons.edit_note),
            title: Text('Sentence Coach'),
            subtitle: Text('Đặt câu rồi Sensei chấm và gợi ý'),
            trailing: Chip(label: Text('Sắp có')),
          ),
          const ListTile(
            key: ValueKey('mode_kaiwa'),
            enabled: false,
            leading: Icon(Icons.record_voice_over_outlined),
            title: Text('Kaiwa nhập vai'),
            subtitle: Text('Hội thoại theo tình huống: gọi món, hỏi đường...'),
            trailing: Chip(label: Text('Sắp có')),
          ),
        ],
      ),
    );
  }
}
