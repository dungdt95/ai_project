import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/languages.dart';

/// Chỉ số tab "Gói chủ đề" trong Khu phụ huynh (nút gợi ý tải gói nhảy tới đây).
const int kTopicPacksTabIndex = 3;

/// Khu phụ huynh (luôn tiếng Việt): chọn ngôn ngữ bé đang học bằng các thẻ lớn (cờ + tên Việt + tên bản ngữ).
/// Chọn ngôn ngữ chưa có chủ đề nào → hiện thẻ gợi ý kèm nút sang tab "Gói chủ đề".
class LanguageSection extends ConsumerWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(settingsProvider.select((s) => s.activeLanguage));
    final allTopics = ref.watch(allTopicsProvider);
    final activeCfg = LanguageRegistry.of(active);
    // Chỉ cảnh báo khi đã đọc xong danh sách (tránh nháy thẻ gợi ý lúc đang tải).
    final hasTopics = allTopics.value?.any((t) => t.lang == active);
    final showHint = hasTopics == false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('Ngôn ngữ học của bé', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final l in kSupportedLanguages)
              _LanguageCard(
                key: Key('language_card_${l.code}'),
                lang: l,
                selected: l.code == active,
                onTap: () => ref.read(settingsProvider.notifier).setActiveLanguage(l.code),
              ),
          ],
        ),
        if (showHint)
          Container(
            key: const Key('language_no_topics_hint'),
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.orange),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chưa có chủ đề ${activeCfg.nameViInline} nào trên máy.',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text('Hãy nạp gói chủ đề từ Google Drive hoặc từ file để bé có bài học nhé.'),
                const SizedBox(height: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
                  onPressed: () => DefaultTabController.maybeOf(context)?.animateTo(kTopicPacksTabIndex),
                  icon: const Icon(Icons.extension_outlined),
                  label: const Text('Mở tab Gói chủ đề'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LanguageCard extends StatelessWidget {
  const _LanguageCard({super.key, required this.lang, required this.selected, required this.onTap});
  final LanguageConfig lang;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 170,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.yellow.withValues(alpha: 0.35) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? AppColors.orange : Colors.black12, width: selected ? 3 : 1),
        ),
        child: Column(
          children: [
            Text(lang.flag, style: const TextStyle(fontSize: 40)),
            const SizedBox(height: 4),
            Text(lang.nameVi, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            Text(lang.nativeName, style: TextStyle(fontSize: 14, color: Colors.black54, locale: lang.locale)),
            if (selected) const Icon(Icons.check_circle, color: AppColors.teal, size: 20),
          ],
        ),
      ),
    );
  }
}
