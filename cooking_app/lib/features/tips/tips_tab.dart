import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/tip_providers.dart';
import '../../models/tip.dart';
import '../shared_states.dart';
import 'ask_chef_sheet.dart';

/// Tab con "Mẹo bếp": tìm không dấu, lọc nhóm, danh sách mẹo + thay thế
/// nguyên liệu (offline); không thấy thì "Hỏi AI Chef" (cần key).
class TipsTab extends ConsumerStatefulWidget {
  const TipsTab({super.key});

  @override
  ConsumerState<TipsTab> createState() => _TipsTabState();
}

class _TipsTabState extends ConsumerState<TipsTab> {
  final _search = TextEditingController();
  TipFilter _filter = TipFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = ref.watch(tipContentProvider);
    return content.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: 'Không tải được mẹo bếp.',
        onRetry: () => ref.invalidate(tipContentProvider),
      ),
      data: _buildBody,
    );
  }

  Widget _buildBody(TipContent content) {
    final query = _search.text;
    final results = content.search(query, filter: _filter);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Tìm mẹo: khử tanh, thay giấm, cơm nhão…',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Xoá',
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final f in TipFilter.values)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              _AskChefCard(question: query.trim()),
              if (results.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: EmptyView(
                    message:
                        'Chưa có mẹo nào khớp. Hãy thử từ khoá khác hoặc '
                        'hỏi AI Chef.',
                    icon: Icons.lightbulb_outline,
                  ),
                ),
              for (final e in results) _EntryTile(entry: e),
            ],
          ),
        ),
      ],
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final TipEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final (icon, subtitle) = switch (e) {
      Tip() => (Icons.lightbulb_outline, e.category.label),
      Substitute() => (Icons.swap_horiz, 'Thay thế nguyên liệu'),
    };
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(e.title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/tips/${e.id}'),
      ),
    );
  }
}

class _AskChefCard extends StatelessWidget {
  const _AskChefCard({required this.question});

  final String question;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: ListTile(
        leading: const Icon(Icons.smart_toy_outlined, size: 32),
        title: const Text('Không thấy câu trả lời? Hỏi AI Chef'),
        subtitle: const Text('Cần API Key; trả lời ngắn gọn dưới 120 từ.'),
        onTap: () => showAskChefSheet(context, initialQuestion: question),
      ),
    );
  }
}
