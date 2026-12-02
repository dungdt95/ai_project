import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Khung hiển thị cho màn của bé: nội dung luôn nằm trọn trong khung, **không bao giờ phải cuộn**.
///
/// - Nội dung được dàn trang với bề ngang tối thiểu [designWidth] (chữ dài xuống dòng hợp lý,
///   hàng ngang không bị tràn), chiều cao tự nhiên.
/// - Nếu khung nhỏ hơn (điện thoại nhỏ để ngang), cả cụm được thu nhỏ đều cho vừa — nút bấm
///   luôn nhìn thấy và bấm được. Khung đủ lớn (máy tính bảng) thì giữ nguyên kích thước gốc.
///
/// Không dùng bên trong cho các widget cần chiều cao giới hạn (Expanded, ListView, PageView...).
class FitContent extends StatelessWidget {
  const FitContent({
    super.key,
    required this.child,
    this.designWidth = 640,
    this.padding = const EdgeInsets.all(8),
    this.alignment = Alignment.center,
  });

  final Widget child;

  /// Bề ngang dàn trang tối thiểu trước khi thu nhỏ.
  final double designWidth;
  final EdgeInsets padding;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final available = (c.maxWidth.isFinite ? c.maxWidth : designWidth) - padding.horizontal;
        final layoutWidth = math.max(available, designWidth - padding.horizontal);
        return Padding(
          padding: padding,
          child: Align(
            alignment: alignment,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: math.max(1, layoutWidth)),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
