import 'package:flutter/material.dart';

import '../../core/image/image_picker_service.dart';
import '../../models/check_photo.dart';
import '../shared/photo_image.dart';

/// Thẻ một ô ảnh: mẹo chụp, nút Chụp/Thư viện, ảnh xem trước và cảnh báo chất lượng.
class PhotoSlotCard extends StatelessWidget {
  const PhotoSlotCard({
    super.key,
    required this.itemId,
    required this.title,
    required this.tip,
    required this.required,
    required this.photo,
    required this.busy,
    required this.onPick,
    required this.onRemove,
  });

  final String itemId;
  final String title;
  final String tip;
  final bool required;
  final CheckPhoto? photo;
  final bool busy;
  final void Function(PickSource source) onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final photo = this.photo;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    required ? '$title *' : title,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (photo != null)
                  Icon(Icons.check_circle, color: scheme.primary, size: 20),
              ],
            ),
            if (tip.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                tip,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('Đang xử lý ảnh…'),
                  ],
                ),
              )
            else if (photo == null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => onPick(PickSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Chụp'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => onPick(PickSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Thư viện'),
                  ),
                ],
              )
            else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: PhotoImage(itemId: itemId, fileName: photo.fileName),
                ),
              ),
              if (photo.quality.hasIssues) ...[
                const SizedBox(height: 8),
                _QualityWarning(
                  issues: [for (final i in photo.quality.issues) i.label],
                ),
              ],
              Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => onPick(PickSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Chụp lại'),
                  ),
                  TextButton.icon(
                    onPressed: () => onPick(PickSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Thư viện'),
                  ),
                  TextButton.icon(
                    onPressed: onRemove,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Xoá'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QualityWarning extends StatelessWidget {
  const _QualityWarning({required this.issues});

  final List<String> issues;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 20,
            color: scheme.onTertiaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${issues.join(' · ')}. Bạn vẫn dùng được ảnh này, '
              'hoặc chụp lại cho rõ hơn.',
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
