import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../models/meeting.dart';
import '../../models/meeting_status.dart';
import '../../services/app_update_service.dart';
import 'library_provider.dart';

/// Màn hình Thư viện cuộc họp: tìm kiếm toàn văn, lọc nhãn/yêu thích, quản lý biên bản.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppUpdateService.checkAndPrompt(context);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(libraryFilterProvider);
    final meetingsAsync = ref.watch(libraryMeetingsProvider);
    final progressMap = ref.watch(analysisProgressProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Thư viện cuộc họp',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: () =>
                ref.read(libraryMeetingsProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                ref.read(libraryFilterProvider.notifier).setQuery(value);
              },
              decoration: InputDecoration(
                hintText: 'Tìm tiêu đề, nội dung tóm tắt, transcript...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: filter.query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        onPressed: () {
                          _searchController.clear();
                          ref.read(libraryFilterProvider.notifier).setQuery('');
                        },
                        icon: const Icon(Icons.close_rounded),
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: const Text('Tất cả'),
                    selected:
                        filter.selectedTag == null && !filter.starredOnly,
                    onSelected: (_) {
                      ref.read(libraryFilterProvider.notifier).resetAll();
                      _searchController.clear();
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    avatar: Icon(
                      filter.starredOnly
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 18,
                      color: filter.starredOnly ? Colors.amber.shade700 : null,
                    ),
                    label: const Text('Yêu thích'),
                    selected: filter.starredOnly,
                    onSelected: (_) => ref
                        .read(libraryFilterProvider.notifier)
                        .toggleStarredOnly(),
                  ),
                ),
                for (final tag in AppConfig.defaultTags)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(tag),
                      selected: filter.selectedTag == tag,
                      onSelected: (_) => ref
                          .read(libraryFilterProvider.notifier)
                          .toggleTag(tag),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: meetingsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Không thể tải thư viện cuộc họp: $err',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              ),
              data: (meetings) {
                if (meetings.isEmpty) {
                  return _EmptyLibraryView(
                    hasActiveFilter: filter.query.isNotEmpty ||
                        filter.selectedTag != null ||
                        filter.starredOnly,
                    onResetFilter: () {
                      _searchController.clear();
                      ref.read(libraryFilterProvider.notifier).resetAll();
                    },
                    onGoRecord: () => context.go('/recorder'),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(libraryMeetingsProvider.notifier).refresh(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: meetings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final meeting = meetings[index];
                      final progress = progressMap[meeting.id];
                      return _MeetingCard(
                        meeting: meeting,
                        progress: progress,
                        onTap: () => context.push('/meeting/${meeting.id}'),
                        onToggleStar: () => ref
                            .read(libraryMeetingsProvider.notifier)
                            .toggleStar(meeting.id),
                        onAnalyze: () => ref
                            .read(libraryMeetingsProvider.notifier)
                            .analyzeMeeting(meeting),
                        onDelete: () => _confirmDelete(context, meeting),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Meeting meeting) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa cuộc họp?'),
        content: Text(
          'Bạn có chắc muốn xóa "${meeting.title}" cùng file ghi âm cục bộ? Hành động này không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref
          .read(libraryMeetingsProvider.notifier)
          .deleteMeeting(meeting.id);
    }
  }
}

class _MeetingCard extends StatelessWidget {
  const _MeetingCard({
    required this.meeting,
    required this.progress,
    required this.onTap,
    required this.onToggleStar,
    required this.onAnalyze,
    required this.onDelete,
  });

  final Meeting meeting;
  final AnalysisProgress? progress;
  final VoidCallback onTap;
  final VoidCallback onToggleStar;
  final VoidCallback onAnalyze;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overview = meeting.summary?.overview ?? '';
    final canRetry = (meeting.status == MeetingStatus.recorded ||
            meeting.status == MeetingStatus.failed) &&
        meeting.audioPath != null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      meeting.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: meeting.isStarred ? 'Bỏ yêu thích' : 'Đánh dấu sao',
                    onPressed: onToggleStar,
                    icon: Icon(
                      meeting.isStarred
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: meeting.isStarred
                          ? Colors.amber.shade700
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    onSelected: (value) {
                      if (value == 'delete') onDelete();
                      if (value == 'analyze') onAnalyze();
                    },
                    itemBuilder: (ctx) => [
                      if (canRetry)
                        const PopupMenuItem(
                          value: 'analyze',
                          child: ListTile(
                            dense: true,
                            leading: Icon(Icons.auto_awesome_rounded),
                            title: Text('Phân tích AI'),
                          ),
                        ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.delete_outline_rounded,
                            color: scheme.error,
                          ),
                          title: Text(
                            'Xóa cuộc họp',
                            style: TextStyle(color: scheme.error),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${AppFormatters.formatDateTime(meeting.createdAt)}  •  ${AppFormatters.formatDurationMs(meeting.durationMs)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MeetingStatusBadge(status: meeting.status),
                  for (final lang in meeting.detectedLanguages)
                    LanguageBadge(languageCode: lang, compact: true),
                  for (final tag in meeting.tags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        tag,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              if (progress != null) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: progress!.progress > 0 && progress!.progress < 1
                      ? progress!.progress
                      : null,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 4),
                Text(
                  progress!.stage,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ] else if (overview.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  overview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ] else if (meeting.status == MeetingStatus.failed &&
                  meeting.errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  meeting.errorMessage!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              if (canRetry && progress == null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    onPressed: onAnalyze,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(
                      meeting.status == MeetingStatus.failed
                          ? 'Phân tích lại'
                          : 'Phân tích AI ngay',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyLibraryView extends StatelessWidget {
  const _EmptyLibraryView({
    required this.hasActiveFilter,
    required this.onResetFilter,
    required this.onGoRecord,
  });

  final bool hasActiveFilter;
  final VoidCallback onResetFilter;
  final VoidCallback onGoRecord;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasActiveFilter
                  ? Icons.search_off_rounded
                  : Icons.library_music_outlined,
              size: 64,
              color: scheme.primary.withAlpha(170),
            ),
            const SizedBox(height: 16),
            Text(
              hasActiveFilter
                  ? 'Không tìm thấy cuộc họp phù hợp'
                  : 'Chưa có cuộc họp nào',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasActiveFilter
                  ? 'Thử đổi từ khóa tìm kiếm hoặc bỏ bớt bộ lọc.'
                  : 'Bấm ghi âm cuộc họp mới hoặc import file .m4a, .mp3, .wav để AI bóc băng đa ngôn ngữ & tóm tắt tiếng Việt.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            if (hasActiveFilter)
              OutlinedButton.icon(
                onPressed: onResetFilter,
                icon: const Icon(Icons.filter_alt_off_rounded),
                label: const Text('Xóa bộ lọc'),
              )
            else
              FilledButton.icon(
                onPressed: onGoRecord,
                icon: const Icon(Icons.mic_rounded),
                label: const Text('Bắt đầu ghi âm'),
              ),
          ],
        ),
      ),
    );
  }
}
