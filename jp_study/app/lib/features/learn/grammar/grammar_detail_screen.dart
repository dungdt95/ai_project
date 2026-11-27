import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../learn_widgets.dart';
import 'grammar_tabs.dart';
import 'steps/grammar_steps_view.dart';

/// Chi tiết ngữ pháp. Mẫu có trường mở rộng (M10) học theo 4 bước (Tình huống -> Giải mã -> So sánh -> Luyện nhanh);
/// mẫu không có (gói cũ) giữ 3 tab M8: Hiểu nhanh -> Ví dụ & So sánh -> Luyện ngay.
class GrammarDetailScreen extends ConsumerWidget {
  const GrammarDetailScreen({super.key, required this.grammarUid});

  final String grammarUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(grammarProvider(grammarUid));
    if (v.asData?.value?.extras != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ngữ pháp')),
        body: GrammarStepsView(key: ValueKey('grammar_steps_$grammarUid'), item: v.asData!.value!),
      );
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ngữ pháp'),
          bottom: const TabBar(
            tabs: [
              Tab(key: ValueKey('grammar_tab_quick'), text: '1. Hiểu nhanh'),
              Tab(key: ValueKey('grammar_tab_examples'), text: '2. Ví dụ'),
              Tab(key: ValueKey('grammar_tab_practice'), text: '3. Luyện ngay'),
            ],
          ),
        ),
        body: asyncBody(
          v,
          (item) => TabBarView(
            children: [
              GrammarQuickTab(item: item),
              GrammarExamplesTab(item: item),
              GrammarPracticeTab(grammarUid: grammarUid),
            ],
          ),
        ),
      ),
    );
  }
}
