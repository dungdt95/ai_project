import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/widgets/ruby_text.dart';

/// Màn hình chính tạm của M1: lối vào Pack Manager và Cài đặt. Các chức năng học thêm ở M2+.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(installedPacksProvider).asData?.value ?? const [];
    final enabled = packs.where((p) => p.isEnabled).length;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('JP Study')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('日本語を勉強しましょう', style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  RubyText('{毎朝|まいあさ}パンを{食|た}べます。', style: textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    packs.isEmpty
                        ? 'Chưa có gói nội dung nào. Hãy nạp gói .jpack để bắt đầu.'
                        : 'Đã cài ${packs.length} gói ($enabled đang bật).',
                  ),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: const Text('Quản lý gói nội dung'),
            subtitle: const Text('Nạp từ file hoặc Google Drive, bật/tắt, xoá'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.packs),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Cài đặt'),
            subtitle: const Text('Giao diện, furigana'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.settings),
          ),
        ],
      ),
    );
  }
}
