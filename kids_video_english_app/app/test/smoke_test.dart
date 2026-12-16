import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/app/app.dart';
import 'package:kids_video_english/app/providers.dart';
import 'package:kids_video_english/data/topic_repository.dart';

void main() {
  testWidgets('App khởi động và hiện màn Home', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          topicsProvider.overrideWith(
            (ref) async => const TopicCatalog(topics: []),
          ),
          allProgressProvider.overrideWith((ref) async => {}),
        ],
        child: const KidsVideoEnglishApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bé Vui Tiếng Anh'), findsOneWidget);
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
  });
}
