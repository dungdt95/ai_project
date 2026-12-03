import 'dart:ui';

import 'package:share_plus/share_plus.dart';

import '../../models/action_item.dart';
import '../../models/meeting.dart';
import '../../models/meeting_bookmark.dart';
import '../../models/transcript_segment.dart';
import '../utils/formatters.dart';

/// Định dạng và chia sẻ biên bản cuộc họp dưới dạng Markdown sạch đẹp.
class ExportService {
  String formatMeetingMarkdown(
    Meeting meeting,
    List<TranscriptSegment> segments,
    List<ActionItem> actionItems, {
    List<MeetingBookmark> bookmarks = const [],
    bool includeReading = true,
  }) {
    final buf = StringBuffer();
    buf.writeln('# ${meeting.title}');
    buf.writeln();
    buf.writeln(
      '- **Thời gian:** ${AppFormatters.formatDateTime(meeting.createdAt)}',
    );
    buf.writeln(
      '- **Thời lượng:** ${AppFormatters.formatDurationMs(meeting.durationMs)}',
    );

    if (meeting.detectedLanguages.isNotEmpty) {
      final langs = meeting.detectedLanguages
          .map(AppFormatters.languageBadge)
          .join(', ');
      buf.writeln('- **Ngôn ngữ:** $langs');
    }
    if (meeting.tags.isNotEmpty) {
      buf.writeln('- **Nhãn:** ${meeting.tags.join(', ')}');
    }

    final summary = meeting.summary;
    if (summary != null) {
      buf.writeln();
      buf.writeln('## 1. Tóm tắt nhanh');
      buf.writeln(
        summary.overview.isNotEmpty ? summary.overview : '_Chưa có nội dung._',
      );

      if (summary.keyPoints.isNotEmpty) {
        buf.writeln();
        buf.writeln('## 2. Nội dung thảo luận chính');
        for (final point in summary.keyPoints) {
          buf.writeln('- $point');
        }
      }

      if (summary.decisions.isNotEmpty) {
        buf.writeln();
        buf.writeln('## 3. Quyết định đã chốt');
        for (final decision in summary.decisions) {
          buf.writeln('- $decision');
        }
      }

      final effectiveItems =
          actionItems.isNotEmpty ? actionItems : summary.actionItems;
      if (effectiveItems.isNotEmpty) {
        buf.writeln();
        buf.writeln('## 4. Đầu việc cần làm (Action Items)');
        for (final item in effectiveItems) {
          final check = item.isCompleted ? 'x' : ' ';
          final due = (item.dueDate != null && item.dueDate!.isNotEmpty)
              ? ' *(Hạn: ${item.dueDate})*'
              : '';
          buf.writeln('- [$check] **${item.assignee}**: ${item.task}$due');
        }
      }

      if (summary.openQuestions.isNotEmpty) {
        buf.writeln();
        buf.writeln('## 5. Vấn đề còn bỏ ngỏ');
        for (final q in summary.openQuestions) {
          buf.writeln('- $q');
        }
      }
    }

    if (bookmarks.isNotEmpty) {
      buf.writeln();
      buf.writeln('## Mốc đánh dấu quan trọng');
      for (final b in bookmarks) {
        final ts = AppFormatters.formatDurationMs(b.timestampMs);
        final note = b.note.isNotEmpty ? b.note : 'Mốc đánh dấu';
        buf.writeln('- `[$ts]` $note');
      }
    }

    if (segments.isNotEmpty) {
      buf.writeln();
      buf.writeln('## Transcript song ngữ');
      for (final seg in segments) {
        final ts = AppFormatters.formatDurationMs(seg.startMs);
        final badge = AppFormatters.languageBadge(seg.languageCode);
        buf.writeln();
        buf.writeln('**[$ts] ${seg.speakerLabel} ($badge)**');
        buf.writeln(seg.originalText);
        if (includeReading &&
            seg.languageCode == 'ja' &&
            seg.reading != null &&
            seg.reading!.isNotEmpty) {
          buf.writeln('_${seg.reading}_');
        }
        if (seg.viText.isNotEmpty && seg.viText != seg.originalText) {
          buf.writeln('> Tiếng Việt: ${seg.viText}');
        }
      }
    }

    return buf.toString().trimRight();
  }

  Future<ShareResult> shareMeetingMarkdown(
    Meeting meeting,
    List<TranscriptSegment> segments,
    List<ActionItem> actionItems, {
    List<MeetingBookmark> bookmarks = const [],
    bool includeReading = true,
    Rect? sharePositionOrigin,
  }) async {
    final markdown = formatMeetingMarkdown(
      meeting,
      segments,
      actionItems,
      bookmarks: bookmarks,
      includeReading: includeReading,
    );
    return SharePlus.instance.share(
      ShareParams(
        text: markdown,
        subject: meeting.title,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }
}
