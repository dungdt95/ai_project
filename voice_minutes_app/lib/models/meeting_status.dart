/// Trạng thái xử lý của một cuộc họp trong vòng đời offline-first.
enum MeetingStatus {
  recorded('recorded', 'Đã ghi âm'),
  uploading('uploading', 'Đang tải lên'),
  processing('processing', 'Đang phân tích'),
  done('done', 'Hoàn tất'),
  failed('failed', 'Lỗi');

  const MeetingStatus(this.dbValue, this.labelVi);

  final String dbValue;
  final String labelVi;

  static MeetingStatus fromDbValue(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'uploading':
        return MeetingStatus.uploading;
      case 'processing':
        return MeetingStatus.processing;
      case 'done':
        return MeetingStatus.done;
      case 'failed':
        return MeetingStatus.failed;
      case 'recorded':
      default:
        return MeetingStatus.recorded;
    }
  }
}
