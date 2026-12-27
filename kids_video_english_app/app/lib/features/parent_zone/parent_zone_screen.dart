import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../services/app_update_service.dart';
import 'progress_tab.dart';
import 'topic_packs_tab.dart';

/// Góc phụ huynh: xem tiến độ của bé và nạp/gỡ gói chủ đề.
class ParentZoneScreen extends StatelessWidget {
  const ParentZoneScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Về trang chủ',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          title: const Text('Góc phụ huynh'),
          actions: [
            IconButton(
              tooltip: 'Kiểm tra cập nhật',
              icon: const Icon(Icons.system_update_outlined),
              onPressed: () =>
                  AppUpdateService.checkAndPrompt(context, manual: true),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Tiến độ'),
              Tab(text: 'Chủ đề'),
            ],
          ),
        ),
        body: const SafeArea(
          top: false,
          child: TabBarView(children: [ProgressTab(), TopicPacksTab()]),
        ),
      ),
    );
  }
}
