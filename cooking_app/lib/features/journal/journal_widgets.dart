import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/journal_providers.dart';

/// Hàng 1–5 sao. [onChanged] null = chỉ xem. Chạm lại đúng số sao đang chọn để bỏ chấm.
class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.value, this.onChanged, this.size});

  final int? value;
  final ValueChanged<int?>? onChanged;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final color = Colors.amber.shade700;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          if (onChanged == null)
            Icon(
              i <= (value ?? 0) ? Icons.star : Icons.star_border,
              color: color,
              size: size ?? 20,
            )
          else
            IconButton(
              tooltip: '$i sao',
              iconSize: size ?? 36,
              color: color,
              onPressed: () => onChanged!(value == i ? null : i),
              icon: Icon(i <= (value ?? 0) ? Icons.star : Icons.star_border),
            ),
      ],
    );
  }
}

/// Ảnh nhật ký: ưu tiên ảnh vừa chọn [memory], rồi file đã lưu theo [path].
class JournalPhoto extends ConsumerWidget {
  const JournalPhoto({
    super.key,
    this.path,
    this.memory,
    this.size,
    this.fit = BoxFit.cover,
  });

  final String? path;
  final Uint8List? memory;
  final double? size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placeholder = Container(
      width: size,
      height: size,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Icon(Icons.restaurant, size: 32),
    );
    if (memory != null) {
      return Image.memory(
        memory!,
        width: size,
        height: size,
        fit: fit,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    final file = ref.read(journalPhotoStoreProvider).resolve(path);
    if (file == null) return placeholder;
    return Image.file(
      file,
      width: size,
      height: size,
      fit: fit,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}
