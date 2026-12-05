import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/image/image_picker_service.dart';
import '../../core/router/app_router.dart';
import '../../data/providers.dart';
import '../../models/analysis_result.dart';
import '../../models/identify_result.dart';
import '../shared/ai_gate.dart';
import '../shared/error_view.dart';
import '../shared/safety_banner.dart';
import 'capture_controller.dart';
import 'photo_slot_card.dart';
import 'question_form.dart';

/// Màn Chụp & ngữ cảnh: ô ảnh sinh từ danh mục + câu hỏi tuỳ chọn, tự lưu nháp.
class CaptureScreen extends ConsumerWidget {
  const CaptureScreen({super.key, required this.checkId});

  final String checkId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(captureControllerProvider(checkId));
    return Scaffold(
      appBar: AppBar(title: Text(async.value?.category.name ?? 'Chụp ảnh')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: friendlyError(e, fallback: 'Không mở được lượt kiểm tra.'),
          onRetry: () => ref.invalidate(captureControllerProvider(checkId)),
        ),
        data: (state) => _CaptureBody(checkId: checkId, state: state),
      ),
    );
  }
}

class _CaptureBody extends ConsumerStatefulWidget {
  const _CaptureBody({required this.checkId, required this.state});

  final String checkId;
  final CaptureState state;

  @override
  ConsumerState<_CaptureBody> createState() => _CaptureBodyState();
}

class _CaptureBodyState extends ConsumerState<_CaptureBody> {
  CancelToken? _identifyToken;

  String get checkId => widget.checkId;
  CaptureState get state => widget.state;

  @override
  void dispose() {
    _identifyToken?.cancel();
    super.dispose();
  }

  CaptureController _controller(WidgetRef ref) =>
      ref.read(captureControllerProvider(checkId).notifier);

  bool get _identifying => state.busy.contains(CaptureController.identifyKey);

  /// Nhận dạng (bước 1); xử lý đổi danh mục / từ chối / lỗi.
  Future<void> _identify(BuildContext context, WidgetRef ref) async {
    if (_identifying) {
      _identifyToken?.cancel();
      return;
    }
    if (state.photos.isEmpty) {
      _snack(context, 'Hãy thêm ít nhất một ảnh để nhận dạng.');
      return;
    }
    if (!await ensureAiReady(context, ref) || !context.mounted) return;
    final token = _identifyToken = CancelToken();
    final controller = _controller(ref);
    try {
      final outcome = await controller.identify(cancelToken: token);
      if (!context.mounted) return;
      final rejected = outcome.rejectReason;
      if (rejected != null) {
        await _info(context, 'Không nhận dạng được', rejected);
        return;
      }
      final result = outcome.result;
      if (result != null && result.categoryId != state.item.categoryId) {
        await _offerCategoryChange(context, result);
      }
    } on AiCancelledException {
      // Người dùng chủ động huỷ: không báo lỗi.
    } on AiException catch (e) {
      if (context.mounted) _snack(context, e.message);
    } on Object catch (e) {
      debugPrint('Lỗi nhận dạng: $e');
      if (context.mounted) {
        _snack(context, 'Không nhận dạng được. Hãy thử lại.');
      }
    }
  }

  Future<void> _offerCategoryChange(
    BuildContext context,
    IdentifyResult result,
  ) async {
    final catalog = ref.read(categoryCatalogProvider).value;
    final target = catalog?.byId(result.categoryId);
    if (target == null) return;
    final change = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi danh mục?'),
        content: Text(
          'AI nhận ra đây là "${result.name}", thuộc danh mục "${target.name}" '
          'thay vì "${state.category.name}". Đổi danh mục để dùng đúng ô ảnh '
          'và câu hỏi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Giữ nguyên'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Đổi sang ${target.name}'),
          ),
        ],
      ),
    );
    if (change == true && context.mounted) {
      await _controller(ref).changeCategory(target.id);
    }
  }

  Future<void> _info(BuildContext context, String title, String message) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  /// Phân tích (bước 1 nếu cần + bước 2): thiếu ô bắt buộc → xác nhận kèm cảnh báo.
  Future<void> _analyze(BuildContext context, WidgetRef ref) async {
    if (_identifying) return;
    if (state.photos.isEmpty) {
      _snack(context, 'Hãy thêm ít nhất một ảnh để phân tích.');
      return;
    }
    if (state.missingRequired > 0) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Thiếu ảnh bắt buộc'),
          content: Text(
            'Còn thiếu ${state.missingRequired} ảnh bắt buộc (*). AI vẫn phân '
            'tích được nhưng độ tin cậy sẽ bị hạ thấp và có thể bỏ sót dấu hiệu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Chụp thêm'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Vẫn phân tích'),
            ),
          ],
        ),
      );
      if (go != true || !context.mounted) return;
    }
    if (!await ensureAiReady(context, ref) || !context.mounted) return;
    await _controller(ref).flushDraft();
    if (!context.mounted) return;
    final itemId = await context.push<String>(AppRoutes.run(checkId));
    if (!context.mounted) return;
    if (itemId != null) {
      // Kiểm tra lại: quay về màn Hồ sơ phía dưới (đã được làm mới), không chồng thêm màn.
      if (state.isRecheck && context.canPop()) {
        context.pop();
      } else {
        context.pushReplacement(AppRoutes.item(itemId));
      }
    } else {
      ref.invalidate(captureControllerProvider(checkId));
    }
  }

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref, {
    String? slotId,
    required PickSource source,
    String? replacePhotoId,
  }) async {
    final error = await _controller(
      ref,
    ).pickPhoto(slotId: slotId, source: source, replacePhotoId: replacePhotoId);
    if (error != null && context.mounted) _snack(context, error);
  }

  Future<void> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    String photoId,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá ảnh này?'),
        content: const Text('Ảnh sẽ bị xoá khỏi bản nháp.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final error = await _controller(ref).removePhoto(photoId);
    if (error != null && context.mounted) _snack(context, error);
  }

  Future<void> _addExtra(BuildContext context, WidgetRef ref) async {
    final source = await showModalBottomSheet<PickSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(ctx, PickSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Chọn từ thư viện'),
              onTap: () => Navigator.pop(ctx, PickSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;
    await _pick(context, ref, source: source);
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final itemId = state.item.id;
    final identify = state.identify;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            children: [
              if (identify != null)
                _IdentifySummary(identify: identify, reused: state.isRecheck),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  'Chụp các ô có dấu * để kết quả đáng tin hơn. '
                  'Ảnh được nén và lưu ngay trên máy bạn.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              for (final slot in state.category.slots)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PhotoSlotCard(
                    key: Key('slot_${slot.id}'),
                    itemId: itemId,
                    title: slot.title,
                    tip: slot.tip,
                    required: slot.required,
                    photo: state.photoForSlot(slot.id),
                    busy: state.busy.contains(slot.id),
                    onPick: (source) => _pick(
                      context,
                      ref,
                      slotId: slot.id,
                      source: source,
                      replacePhotoId: state.photoForSlot(slot.id)?.id,
                    ),
                    onRemove: () {
                      final photo = state.photoForSlot(slot.id);
                      if (photo != null) _confirmRemove(context, ref, photo.id);
                    },
                  ),
                ),
              for (final slot in state.suggestedSlots)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PhotoSlotCard(
                    key: Key('slot_${slot.id}'),
                    itemId: itemId,
                    title: '${slot.title} (AI gợi ý)',
                    tip: slot.tip,
                    required: false,
                    photo: state.photoForSlot(slot.id),
                    busy: state.busy.contains(slot.id),
                    onPick: (source) => _pick(
                      context,
                      ref,
                      slotId: slot.id,
                      source: source,
                      replacePhotoId: state.photoForSlot(slot.id)?.id,
                    ),
                    onRemove: () {
                      final photo = state.photoForSlot(slot.id);
                      if (photo != null) _confirmRemove(context, ref, photo.id);
                    },
                  ),
                ),
              for (final photo in state.extraPhotos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PhotoSlotCard(
                    key: Key('extra_${photo.id}'),
                    itemId: itemId,
                    title: 'Ảnh bổ sung',
                    tip: '',
                    required: false,
                    photo: photo,
                    busy: false,
                    onPick: (source) => _pick(
                      context,
                      ref,
                      source: source,
                      replacePhotoId: photo.id,
                    ),
                    onRemove: () => _confirmRemove(context, ref, photo.id),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: state.busy.contains(CaptureController.extraKey)
                      ? null
                      : () => _addExtra(context, ref),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Thêm ảnh khác'),
                ),
              ),
              const SizedBox(height: 12),
              QuestionsSection(
                questions: state.category.questions,
                answers: state.answers,
                onChanged: (id, value, {bool debounce = false}) =>
                    _controller(ref).setAnswer(id, value, debounce: debounce),
              ),
            ],
          ),
        ),
        _ActionBar(
          missingRequired: state.missingRequired,
          identifying: _identifying,
          reidentify: state.isRecheck && state.identify != null,
          onIdentify: () => _identify(context, ref),
          onAnalyze: () => _analyze(context, ref),
        ),
      ],
    );
  }
}

/// Tóm tắt kết quả nhận dạng + banner nguy hiểm (nếu có).
class _IdentifySummary extends StatelessWidget {
  const _IdentifySummary({required this.identify, this.reused = false});

  final IdentifyResult identify;

  /// Nhận dạng được dùng lại từ lần kiểm tra trước (bỏ qua bước 1).
  final bool reused;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final band = ConfidenceBand.of(identify.identifyConfidence).label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (identify.possiblyDangerous)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: SafetyBanner(
                title: 'Có thể nguy hiểm',
                message:
                    'AI nhận thấy đối tượng này có thể độc hoặc gây hại. '
                    'Tránh chạm, nhai hoặc ăn; giữ xa trẻ em và vật nuôi.',
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.search),
              title: Text(identify.name),
              subtitle: Text(
                'Độ chắc chắn nhận dạng: $band. '
                '${identify.suggestedShots.isEmpty ? '' : 'AI gợi ý chụp thêm ở các ô bên dưới.'}',
              ),
            ),
          ),
          if (reused)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Dùng lại nhận dạng của lần trước. Bấm "Nhận dạng lại" nếu đối tượng đã thay đổi.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (identify.isUncertain)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Nhận dạng chưa chắc chắn. Thử chụp thêm ảnh rõ hơn.',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.missingRequired,
    required this.identifying,
    required this.reidentify,
    required this.onIdentify,
    required this.onAnalyze,
  });

  final int missingRequired;
  final bool identifying;

  /// Kiểm tra lại đang dùng nhận dạng cũ: nút đổi thành "Nhận dạng lại".
  final bool reidentify;
  final VoidCallback onIdentify;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 3,
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (identifying) const LinearProgressIndicator(),
              if (missingRequired > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Còn thiếu $missingRequired ảnh bắt buộc (*)',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: onIdentify,
                      child: Text(
                        identifying
                            ? 'Huỷ nhận dạng'
                            : reidentify
                            ? 'Nhận dạng lại'
                            : 'Nhận dạng',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: identifying ? null : onAnalyze,
                      child: const Text('Phân tích'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
