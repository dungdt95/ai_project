import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'install_controller.dart';

/// Hiển thị tiến trình / lỗi / kết quả của lần nạp gói gần nhất (dùng ở Pack Manager và màn Drive).
class InstallBanner extends ConsumerWidget {
  const InstallBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(installControllerProvider);
    final ctl = ref.read(installControllerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    if (st.busy) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(st.label),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: st.progress),
              if (st.canCancel)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: ctl.cancel,
                    icon: const Icon(Icons.close),
                    label: const Text('Huỷ tải'),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    if (st.error != null) {
      return Card(
        color: scheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(child: Text(st.error!, style: TextStyle(color: scheme.onErrorContainer))),
                  IconButton(onPressed: ctl.dismiss, icon: const Icon(Icons.close), tooltip: 'Đóng'),
                ],
              ),
              for (final d in st.errorDetails)
                Padding(
                  padding: const EdgeInsets.only(left: 32, top: 2),
                  child: Text('• $d', style: TextStyle(color: scheme.onErrorContainer, fontSize: 12)),
                ),
            ],
          ),
        ),
      );
    }
    if (st.message != null) {
      return Card(
        color: scheme.secondaryContainer,
        child: ListTile(
          leading: Icon(Icons.check_circle_outline, color: scheme.onSecondaryContainer),
          title: Text(st.message!, style: TextStyle(color: scheme.onSecondaryContainer)),
          trailing: IconButton(onPressed: ctl.dismiss, icon: const Icon(Icons.close), tooltip: 'Đóng'),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
