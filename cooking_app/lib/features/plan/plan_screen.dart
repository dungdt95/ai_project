import 'package:flutter/material.dart';

import 'shopping_tab.dart';
import 'week_plan_tab.dart';

/// Tab Thực đơn: thực đơn tuần và danh sách đi chợ (PLAN_PHASE2 §4).
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Thực đơn'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Thực đơn tuần'),
            Tab(text: 'Đi chợ'),
          ],
        ),
      ),
      body: const TabBarView(children: [WeekPlanTab(), ShoppingTab()]),
    ),
  );
}
