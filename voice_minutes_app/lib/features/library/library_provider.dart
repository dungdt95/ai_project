import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../models/meeting.dart';
import '../../models/meeting_status.dart';

class LibraryFilter {
  const LibraryFilter({
    this.query = '',
    this.selectedTag,
    this.starredOnly = false,
    this.status,
  });

  final String query;
  final String? selectedTag;
  final bool starredOnly;
  final MeetingStatus? status;

  LibraryFilter copyWith({
    String? query,
    String? selectedTag,
    bool clearTag = false,
    bool? starredOnly,
    MeetingStatus? status,
    bool clearStatus = false,
  }) {
    return LibraryFilter(
      query: query ?? this.query,
      selectedTag: clearTag ? null : (selectedTag ?? this.selectedTag),
      starredOnly: starredOnly ?? this.starredOnly,
      status: clearStatus ? null : (status ?? this.status),
    );
  }
}

class LibraryFilterNotifier extends Notifier<LibraryFilter> {
  @override
  LibraryFilter build() => const LibraryFilter();

  void setQuery(String query) {
    state = state.copyWith(query: query);
  }

  void toggleTag(String? tag) {
    if (tag == null || state.selectedTag == tag) {
      state = state.copyWith(clearTag: true);
    } else {
      state = state.copyWith(selectedTag: tag);
    }
  }

  void toggleStarredOnly() {
    state = state.copyWith(starredOnly: !state.starredOnly);
  }

  void resetAll() {
    state = const LibraryFilter();
  }
}

final libraryFilterProvider =
    NotifierProvider<LibraryFilterNotifier, LibraryFilter>(
  LibraryFilterNotifier.new,
);

class LibraryMeetingsNotifier extends AsyncNotifier<List<Meeting>> {
  @override
  Future<List<Meeting>> build() async {
    final filter = ref.watch(libraryFilterProvider);
    final repo = ref.watch(meetingRepositoryProvider);
    return repo.getMeetings(
      query: filter.query,
      tag: filter.selectedTag,
      starredOnly: filter.starredOnly,
      status: filter.status,
    );
  }

  Future<void> refresh() async {
    final filter = ref.read(libraryFilterProvider);
    final repo = ref.read(meetingRepositoryProvider);
    state = AsyncData(
      await repo.getMeetings(
        query: filter.query,
        tag: filter.selectedTag,
        starredOnly: filter.starredOnly,
        status: filter.status,
      ),
    );
  }

  Future<void> toggleStar(String meetingId) async {
    await ref.read(meetingRepositoryProvider).toggleStar(meetingId);
    await refresh();
  }

  Future<void> deleteMeeting(String meetingId) async {
    final repo = ref.read(meetingRepositoryProvider);
    final items = await repo.getActionItems(meetingId);
    final notifications = ref.read(notificationServiceProvider);
    for (final item in items) {
      if (item.reminderAt != null) {
        await notifications.cancelActionItemReminder(item.id);
      }
    }
    await repo.deleteMeeting(meetingId);
    await refresh();
  }

  Future<bool> analyzeMeeting(Meeting meeting) {
    return ref.read(meetingAnalysisCoordinatorProvider).analyzeMeeting(
          meeting,
          onDataChanged: refresh,
        );
  }
}

final libraryMeetingsProvider =
    AsyncNotifierProvider<LibraryMeetingsNotifier, List<Meeting>>(
  LibraryMeetingsNotifier.new,
);
