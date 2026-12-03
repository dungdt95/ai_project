import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/providers/app_providers.dart';
import '../../models/action_item.dart';
import '../../models/meeting.dart';
import '../../models/meeting_bookmark.dart';
import '../../models/meeting_chat_message.dart';
import '../../models/transcript_segment.dart';
import '../library/library_provider.dart';

class MeetingDetailData {
  const MeetingDetailData({
    required this.meeting,
    required this.segments,
    required this.actionItems,
    required this.bookmarks,
    required this.chatMessages,
    this.isAskingAi = false,
    this.chatError,
  });

  final Meeting meeting;
  final List<TranscriptSegment> segments;
  final List<ActionItem> actionItems;
  final List<MeetingBookmark> bookmarks;
  final List<MeetingChatMessage> chatMessages;
  final bool isAskingAi;
  final String? chatError;

  MeetingDetailData copyWith({
    Meeting? meeting,
    List<TranscriptSegment>? segments,
    List<ActionItem>? actionItems,
    List<MeetingBookmark>? bookmarks,
    List<MeetingChatMessage>? chatMessages,
    bool? isAskingAi,
    String? chatError,
    bool clearChatError = false,
  }) {
    return MeetingDetailData(
      meeting: meeting ?? this.meeting,
      segments: segments ?? this.segments,
      actionItems: actionItems ?? this.actionItems,
      bookmarks: bookmarks ?? this.bookmarks,
      chatMessages: chatMessages ?? this.chatMessages,
      isAskingAi: isAskingAi ?? this.isAskingAi,
      chatError: clearChatError ? null : (chatError ?? this.chatError),
    );
  }
}

class MeetingDetailController extends AsyncNotifier<MeetingDetailData> {
  MeetingDetailController(this.meetingId);

  final String meetingId;
  static const _uuid = Uuid();

  @override
  Future<MeetingDetailData> build() => _load();

  Future<MeetingDetailData> _load() async {
    final repo = ref.read(meetingRepositoryProvider);
    final meeting = await repo.getMeetingById(meetingId);
    if (meeting == null) {
      throw StateError('Không tìm thấy cuộc họp.');
    }
    final results = await Future.wait([
      repo.getSegments(meetingId),
      repo.getActionItems(meetingId),
      repo.getBookmarks(meetingId),
      repo.getChatMessages(meetingId),
    ]);

    return MeetingDetailData(
      meeting: meeting,
      segments: results[0] as List<TranscriptSegment>,
      actionItems: results[1] as List<ActionItem>,
      bookmarks: results[2] as List<MeetingBookmark>,
      chatMessages: results[3] as List<MeetingChatMessage>,
    );
  }

  Future<void> reload() async {
    final current = state.value;
    try {
      final loaded = await _load();
      state = AsyncData(
        loaded.copyWith(
          isAskingAi: current?.isAskingAi ?? false,
        ),
      );
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> toggleStar() async {
    await ref.read(meetingRepositoryProvider).toggleStar(meetingId);
    await reload();
    await ref.read(libraryMeetingsProvider.notifier).refresh();
  }

  Future<void> renameTitle(String newTitle) async {
    await ref
        .read(meetingRepositoryProvider)
        .updateMeetingTitle(meetingId, newTitle);
    await reload();
    await ref.read(libraryMeetingsProvider.notifier).refresh();
  }

  Future<void> updateTags(List<String> tags) async {
    await ref.read(meetingRepositoryProvider).updateMeetingTags(meetingId, tags);
    await reload();
    await ref.read(libraryMeetingsProvider.notifier).refresh();
  }

  Future<void> toggleActionItem(String actionItemId) async {
    final completed = await ref
        .read(meetingRepositoryProvider)
        .toggleActionItem(actionItemId);
    if (completed) {
      await ref
          .read(notificationServiceProvider)
          .cancelActionItemReminder(actionItemId);
    }
    await reload();
  }

  Future<void> setActionItemReminder(
    ActionItem item,
    DateTime? reminderAt,
  ) async {
    final current = state.value;
    final notifications = ref.read(notificationServiceProvider);
    final repo = ref.read(meetingRepositoryProvider);

    if (reminderAt != null) {
      await notifications.scheduleActionItemReminder(
        item: item,
        meetingTitle: current?.meeting.title ?? 'Cuộc họp',
        scheduledAt: reminderAt,
      );
    } else {
      await notifications.cancelActionItemReminder(item.id);
    }

    await repo.updateActionItemReminder(item.id, reminderAt);
    await reload();
  }

  Future<void> renameSpeaker({
    required String oldSpeakerLabel,
    required String newSpeakerLabel,
  }) async {
    await ref.read(meetingRepositoryProvider).renameSpeaker(
          meetingId,
          oldSpeakerLabel: oldSpeakerLabel,
          newSpeakerLabel: newSpeakerLabel,
        );
    await reload();
  }

  Future<void> analyzeMeeting() async {
    final current = state.value;
    if (current == null) return;
    await ref.read(meetingAnalysisCoordinatorProvider).analyzeMeeting(
      current.meeting,
      onDataChanged: () {
        reload();
        ref.read(libraryMeetingsProvider.notifier).refresh();
      },
    );
  }

  Future<void> askQuestion(String question) async {
    final current = state.value;
    final cleanQ = question.trim();
    if (current == null || cleanQ.isEmpty || current.isAskingAi) return;

    final repo = ref.read(meetingRepositoryProvider);
    final userMsg = MeetingChatMessage(
      id: _uuid.v4(),
      meetingId: meetingId,
      role: 'user',
      content: cleanQ,
      createdAt: DateTime.now(),
    );

    await repo.addChatMessage(userMsg);
    final updatedWithUser = current.copyWith(
      chatMessages: [...current.chatMessages, userMsg],
      isAskingAi: true,
      clearChatError: true,
    );
    state = AsyncData(updatedWithUser);

    try {
      final settings = ref.read(settingsProvider).value ??
          await ref.read(settingsServiceProvider).load();
      final answer = await ref.read(geminiMeetingServiceProvider).askMeetingQuestion(
            apiKey: settings.geminiApiKey,
            meeting: current.meeting,
            segments: current.segments,
            history: current.chatMessages,
            question: cleanQ,
          );

      final assistantMsg = MeetingChatMessage(
        id: _uuid.v4(),
        meetingId: meetingId,
        role: 'assistant',
        content: answer,
        createdAt: DateTime.now(),
      );
      await repo.addChatMessage(assistantMsg);

      final latest = state.value ?? updatedWithUser;
      state = AsyncData(
        latest.copyWith(
          chatMessages: [...latest.chatMessages, assistantMsg],
          isAskingAi: false,
        ),
      );
    } catch (e) {
      final latest = state.value ?? updatedWithUser;
      state = AsyncData(
        latest.copyWith(
          isAskingAi: false,
          chatError: e.toString(),
        ),
      );
    }
  }

  Future<void> clearChat() async {
    await ref.read(meetingRepositoryProvider).clearChatMessages(meetingId);
    await reload();
  }
}

final meetingDetailProvider = AsyncNotifierProvider.autoDispose
    .family<MeetingDetailController, MeetingDetailData, String>(
  MeetingDetailController.new,
);
