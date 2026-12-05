import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

/// Hiển thị ảnh đã lưu của hồ sơ; file thiếu/hỏng → biểu tượng ảnh hỏng.
class PhotoImage extends ConsumerWidget {
  const PhotoImage({
    super.key,
    required this.itemId,
    required this.fileName,
    this.fit = BoxFit.cover,
    this.cacheWidth = 600,
  });

  final String itemId;
  final String fileName;
  final BoxFit fit;
  final int cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    Widget placeholder(IconData icon) => ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(child: Icon(icon, color: scheme.onSurfaceVariant)),
    );
    return ref
        .watch(photoFileProvider((itemId, fileName)))
        .when(
          data: (file) => Image.file(
            file,
            fit: fit,
            cacheWidth: cacheWidth,
            errorBuilder: (_, _, _) => placeholder(Icons.broken_image_outlined),
          ),
          loading: () => placeholder(Icons.image_outlined),
          error: (_, _) => placeholder(Icons.broken_image_outlined),
        );
  }
}
