import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/m5_providers.dart';
import '../../app/router.dart';
import '../../app/study_providers.dart';
import '../../data/srs/review_service.dart';
import '../../services/app_update_service.dart';
import '../notes/note_editor.dart';
import 'widgets/home_header.dart';
import 'widgets/home_primary_cta.dart';
import 'widgets/pack_progress_card.dart';
import 'widgets/quick_actions_row.dart';

/// Màn hình chính (M6.7): lời chào + chuỗi + mục tiêu ngày, 1 nút chính "Tiếp tục ôn", Học nhanh, tiến độ gói;
/// bên dưới là các lối vào cũ (Học, Ôn tập, Quiz, Sổ lỗi sai, Thi thử, Sổ tay, Thống kê, Sao lưu, Gói, Cài đặt).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppUpdateService.checkAndPrompt(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(reviewQueueProvider(ReviewTypeFilter.all)).asData?.value;
    final mistakes = ref.watch(unresolvedMistakeCountProvider).asData?.value ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('JP Study')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('home_quick_add'),
        onPressed: () => showNoteEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Ghi nhanh'),
      ),
      // Column trong SingleChildScrollView (không lazy) để mọi tiện ích cũ luôn được dựng và tìm được theo key.
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 12, bottom: 88),
        child: Column(
          children: [
            if (ref.watch(backupReminderProvider))
              Card(
                key: const ValueKey('backup_banner'),
                color: Theme.of(context).colorScheme.tertiaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Đã lâu chưa sao lưu dữ liệu học'),
                  subtitle: const Text('Sao lưu để không mất thẻ ôn, điểm thi và sổ tay khi đổi máy.'),
                  onTap: () => context.push(Routes.backup),
                  trailing: IconButton(
                    key: const ValueKey('backup_banner_dismiss'),
                    icon: const Icon(Icons.close),
                    tooltip: 'Để sau',
                    onPressed: () => ref.read(backupReminderDismissedProvider.notifier).dismiss(),
                  ),
                ),
              ),
            const HomeHeader(),
            const HomePrimaryCta(),
            const QuickActionsRow(),
            const SizedBox(height: 8),
            const PackProgressCard(),
            ListTile(
              key: const ValueKey('home_learn'),
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Học'),
              subtitle: const Text('Bài học, từ vựng, Kanji, ngữ pháp, flashcard, bài tập'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.learn),
            ),
            ListTile(
              key: const ValueKey('home_review'),
              leading: const Icon(Icons.replay_circle_filled_outlined),
              title: const Text('Ôn tập'),
              subtitle: Text(
                '${queue?.due.length ?? 0} thẻ đến hạn · ${queue?.fresh.length ?? 0} thẻ mới hôm nay',
                key: const ValueKey('home_review_counts'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.review),
            ),
            ListTile(
              key: const ValueKey('home_quiz'),
              leading: const Icon(Icons.quiz_outlined),
              title: const Text('Quick Quiz'),
              subtitle: const Text('Tự sinh câu hỏi từ từ vựng và Kanji'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.quiz),
            ),
            ListTile(
              key: const ValueKey('home_mistakes'),
              leading: const Icon(Icons.error_outline),
              title: const Text('Sổ lỗi sai'),
              subtitle: Text('$mistakes câu chưa giải quyết', key: const ValueKey('home_mistake_count')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.mistakes),
            ),
            ListTile(
              key: const ValueKey('home_exam'),
              leading: const Icon(Icons.assignment_outlined),
              title: const Text('Thi thử JLPT'),
              subtitle: const Text('Đề thi offline: Thi thật có giờ hoặc Luyện tập'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.exam),
            ),
            ListTile(
              key: const ValueKey('home_notes'),
              leading: const Icon(Icons.edit_note),
              title: const Text('Sổ tay'),
              subtitle: const Text('Từ và mẫu câu bạn tự ghi, có thể đưa vào ôn tập'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.notes),
            ),
            ListTile(
              key: const ValueKey('home_stats'),
              leading: const Icon(Icons.insights_outlined),
              title: const Text('Thống kê'),
              subtitle: const Text('Heatmap ôn tập, chuỗi ngày, tỷ lệ nhớ, điểm thi'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.stats),
            ),
            ListTile(
              key: const ValueKey('home_backup'),
              leading: const Icon(Icons.backup_outlined),
              title: const Text('Sao lưu & khôi phục'),
              subtitle: const Text('File .jpbackup hoặc Google Drive'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.backup),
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
              subtitle: const Text('Giao diện, furigana, thẻ mới mỗi ngày, mức nhớ'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.settings),
            ),
          ],
        ),
      ),
    );
  }
}
