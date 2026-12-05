import 'package:flutter/material.dart';

/// Màn thông báo thân thiện có Momo (trống / lỗi / chưa làm xong).
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.title,
    this.message,
    this.momoAsset = 'assets/images/common/momo_idle.png',
    this.actions = const [],
  });

  final String title;
  final String? message;
  final String momoAsset;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 48),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  momoAsset,
                  height: 120,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.pets, size: 96, color: Colors.orange),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ],
                for (final a in actions) ...[const SizedBox(height: 16), a],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
