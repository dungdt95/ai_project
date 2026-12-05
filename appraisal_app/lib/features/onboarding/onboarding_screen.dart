import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/providers.dart';

/// Màn giới thiệu 1 trang: app làm gì, giới hạn của kết quả, ảnh gửi lên Gemini.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  Future<void> _accept(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(onboardingAcceptedProvider.notifier).accept();
      if (context.mounted) context.go(AppRoutes.home);
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không lưu được lựa chọn. Hãy thử lại.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 56,
                      color: scheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text('Giám Định AI', style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 8),
                    Text(
                      'Chụp ảnh cây cảnh, thú cưng, quần áo hay đồ vật để nhận '
                      'nhận xét tham khảo từ AI, và theo dõi theo thời gian.',
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 24),
                    const _Point(
                      icon: Icons.info_outline,
                      text:
                          'Kết quả chỉ để tham khảo, không thay thế bác sĩ thú y, '
                          'chuyên gia hay thẩm định viên.',
                    ),
                    const _Point(
                      icon: Icons.cloud_upload_outlined,
                      text:
                          'Khi bạn bấm phân tích, ảnh và câu trả lời được gửi tới '
                          'Google Gemini bằng API key của bạn. Ảnh gửi đi đã bỏ '
                          'thông tin vị trí.',
                    ),
                    const _Point(
                      icon: Icons.lock_outline,
                      text: 'Hồ sơ và ảnh lưu trên máy bạn. Xem và xoá chúng bất cứ lúc nào.',
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => _accept(context, ref),
                  child: const Text('Tôi hiểu'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
