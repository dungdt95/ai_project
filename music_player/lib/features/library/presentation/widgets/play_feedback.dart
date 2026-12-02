import 'package:flutter/material.dart';
import '../../../../core/audio/player_provider.dart';

/// Báo người dùng khi hàng đợi có bài mất file hoặc trình phát không nạp được bài.
/// Trả `true` nếu bài được chọn phát được (được phép mở NowPlaying).
bool showPlayFeedback(BuildContext context, PlayResult result) {
  final text = result.error ??
      (result.selectedMissing
          ? 'File bài hát không còn trên máy'
          : result.skipped > 0
              ? '${result.skipped} bài không còn trên máy đã bị bỏ qua'
              : null);
  if (text != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        duration: Duration(seconds: result.error != null ? 6 : 3),
      ));
  }
  return result.ok;
}
