import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'message_view.dart';

/// Màn chờ cho các milestone sau (video, game, kết quả, góc phụ huynh).
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title, this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: MessageView(
          title: 'Sắp có rồi nhé!',
          message: detail ?? 'Momo đang chuẩn bị phần này cho bé.',
          momoAsset: 'assets/images/common/momo_wave.png',
          actions: [
            FilledButton.icon(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/'),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Quay lại'),
            ),
          ],
        ),
      ),
    );
  }
}
