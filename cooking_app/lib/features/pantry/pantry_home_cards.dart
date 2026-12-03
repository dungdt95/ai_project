import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/pantry_logic.dart';
import '../../data/pantry_providers.dart';
import '../../data/providers.dart';
import 'expiry_badge.dart';

/// Home: "Sắp hết hạn" và "Nấu được ngay từ tủ lạnh" (ẩn khi không có gì để hiện).
class PantryHomeCards extends ConsumerWidget {
  const PantryHomeCards({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).now();
    final pantry = ref.watch(pantryItemsProvider).value ?? const [];
    final suggestions = ref.watch(pantrySuggestionsProvider).value ?? const [];
    final expiring = [
      for (final i in pantry)
        if (expiryStatus(i.expiresAtMs, now) != ExpiryStatus.ok &&
            expiryStatus(i.expiresAtMs, now) != ExpiryStatus.unknown)
          i,
    ];
    if (expiring.isEmpty && suggestions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      children: [
        if (expiring.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      'Sắp hết hạn',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  for (final i in expiring.take(4))
                    ListTile(
                      dense: true,
                      title: Text(i.name),
                      subtitle: ExpiryBadge(
                        expiresAtMs: i.expiresAtMs,
                        now: now,
                      ),
                      onTap: () => context.go('/pantry'),
                    ),
                ],
              ),
            ),
          ),
        if (suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      'Nấu được ngay từ tủ lạnh',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  for (final s in suggestions.take(3))
                    ListTile(
                      title: Text(s.recipe.title),
                      subtitle: Text(s.summary),
                      onTap: () => context.push('/recipes/${s.recipe.id}'),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
