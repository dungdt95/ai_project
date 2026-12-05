import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/image/image_picker_service.dart';
import '../shared/error_view.dart';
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

class _CaptureBody extends ConsumerWidget {
  const _CaptureBody({required this.checkId, required this.state});

  final String checkId;
  final CaptureState state;

  CaptureController _controller(WidgetRef ref) =>
      ref.read(captureControllerProvider(checkId).notifier);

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
  Widget build(BuildContext context, WidgetRef ref) {
    final itemId = state.item.id;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            children: [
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
        _ActionBar(missingRequired: state.missingRequired),
      ],
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.missingRequired});

  final int missingRequired;

  void _notYet(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Sẽ có ở bản sau')));
  }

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
                      onPressed: () => _notYet(context),
                      child: const Text('Nhận dạng'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _notYet(context),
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
