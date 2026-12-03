import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../learn/skill_tree_tab.dart';
import '../tips/tips_tab.dart';
import 'recipe_list_tab.dart';

/// Tab Khám phá gồm 3 tab con: Món ăn · Lộ trình học · Mẹo bếp (PLAN_PHASE3 §1).
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key, this.initialTab = 0});

  /// `?tab=learn|tips` trên `/recipes`; mặc định mở tab Món ăn.
  static int tabIndexFor(String? name) => switch (name) {
    'learn' => 1,
    'tips' => 2,
    _ => 0,
  };

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab.clamp(0, 2),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Khám phá'),
          actions: [
            IconButton(
              tooltip: 'Nhập công thức bằng AI',
              icon: const Icon(Icons.download_for_offline_outlined),
              onPressed: () => context.push('/import'),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Món ăn'),
              Tab(text: 'Lộ trình học'),
              Tab(text: 'Mẹo bếp'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [RecipeListTab(), SkillTreeTab(), TipsTab()],
        ),
      ),
    );
  }
}
