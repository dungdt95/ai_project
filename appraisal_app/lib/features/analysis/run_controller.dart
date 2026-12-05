import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/gemini_client.dart';
import '../../data/analysis_service.dart';
import '../../data/providers.dart';
import '../home/home_providers.dart';
import '../item/item_providers.dart';

enum RunPhase { running, done, rejected, failed, cancelled }

class RunState {
  const RunState({
    required this.phase,
    this.step = AnalysisStep.preparing,
    this.message,
    this.itemId,
    this.missingKey = false,
  });

  final RunPhase phase;

  /// Bước đang chạy; các bước đứng trước coi như đã xong.
  final AnalysisStep step;

  /// Lý do bị từ chối hoặc thông báo lỗi tiếng Việt.
  final String? message;
  final String? itemId;
  final bool missingKey;
}

/// Chạy luồng nhận dạng + phân tích cho một lượt kiểm tra và báo tiến trình cho màn hình.
class RunController extends Notifier<RunState> {
  RunController(this.checkId);

  final String checkId;
  CancelToken? _token;
  bool _running = false;

  @override
  RunState build() {
    ref.onDispose(() => _token?.cancel());
    Future.microtask(start);
    return const RunState(phase: RunPhase.running);
  }

  Future<void> start() async {
    // Chặn chạy trùng (bấm Thử lại nhiều lần / start gọi hai lần).
    if (!ref.mounted || _running) return;
    _running = true;
    final token = _token = CancelToken();
    state = const RunState(phase: RunPhase.running);
    try {
      final outcome = await ref
          .read(analysisServiceProvider)
          .analyze(
            checkId,
            cancelToken: token,
            onStep: (s) {
              if (ref.mounted) {
                state = RunState(phase: RunPhase.running, step: s);
              }
            },
          );
      if (!ref.mounted) return;
      ref.invalidate(itemListProvider);
      final check = outcome.check;
      if (check != null) {
        ref.invalidate(selectedCheckProvider(check.itemId));
        ref.invalidate(itemDetailProvider(check.itemId));
        state = RunState(phase: RunPhase.done, itemId: check.itemId);
      } else {
        state = RunState(
          phase: RunPhase.rejected,
          message: outcome.rejectReason,
        );
      }
    } on AiCancelledException {
      if (ref.mounted) state = const RunState(phase: RunPhase.cancelled);
    } on MissingApiKeyException catch (e) {
      if (ref.mounted) {
        state = RunState(
          phase: RunPhase.failed,
          message: e.message,
          missingKey: true,
        );
      }
    } on AiException catch (e) {
      if (ref.mounted) {
        ref.invalidate(itemListProvider);
        state = RunState(phase: RunPhase.failed, message: e.message);
      }
    } on Object catch (e) {
      debugPrint('Lỗi chạy phân tích: $e');
      if (ref.mounted) {
        state = const RunState(
          phase: RunPhase.failed,
          message: 'Đã xảy ra lỗi khi phân tích. Hãy thử lại.',
        );
      }
    } finally {
      _running = false;
    }
  }

  void cancel() => _token?.cancel();
}

final runControllerProvider = NotifierProvider.autoDispose
    .family<RunController, RunState, String>(RunController.new);
