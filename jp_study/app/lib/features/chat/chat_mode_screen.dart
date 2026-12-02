import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import 'chat_launcher.dart';

/// Chọn chế độ cho cuộc trò chuyện mới. Sentence Coach và Kaiwa cần API key (chưa có thì hiện hướng dẫn).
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
          ListTile(
            key: const ValueKey('mode_coach'),
            leading: const Icon(Icons.edit_note),
            title: const Text('Sentence Coach'),
            subtitle: const Text('Đặt câu với từ/mẫu đến hạn ôn rồi Sensei chấm và gợi ý (cần mạng và API key)'),
            onTap: () => openCoachChat(context, ref),
          ),
          ListTile(
            key: const ValueKey('mode_kaiwa'),
            leading: const Icon(Icons.record_voice_over_outlined),
            title: const Text('Kaiwa nhập vai'),
            subtitle: const Text('Hội thoại theo tình huống: gọi món, hỏi đường... (cần mạng và API key)'),
            onTap: () async {
              if (await ensureApiKey(context, ref) && context.mounted) await context.push(Routes.kaiwaScenarios);
            },
          ),
        ],
      ),
    );
  }
}
