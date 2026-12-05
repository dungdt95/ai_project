import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/data/ai_access.dart';
import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/price_service.dart';

import 'fakes.dart';
import 'widget_fakes.dart';

/// Phản hồi 200 có text + nguồn grounding.
FakeReply groundedReply(
  String text,
  List<(String uri, String title)> sources,
) => FakeReply(
  200,
  jsonEncode({
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': text},
          ],
        },
        'groundingMetadata': {
          'groundingChunks': [
            for (final s in sources)
              {
                'web': {'uri': s.$1, 'title': s.$2},
              },
          ],
        },
      },
    ],
  }),
);

String priceText({int low = 150000, int high = 250000}) => jsonEncode({
  'currency': 'VND',
  'low': low,
  'high': high,
  'basis': 'Áo tương tự bán 150-250k',
});

PriceService buildPriceService({
  required ItemRepository repo,
  required FakeAdapter adapter,
  String currency = 'VND',
  MemoryKeyStore? keys,
}) => PriceService(
  items: repo,
  categories: CategoryRepository(
    () => File('assets/categories/categories.json').readAsString(),
  ),
  client: fakeGeminiClient(adapter),
  access: AiAccess(
    keys: keys ?? MemoryKeyStore('KEY-SECRET'),
    onboarding: FakeOnboardingRepository(accepted: true),
  ),
  settings: () => const AiSettings(model: 'gemini-test'),
  currency: () => currency,
);

/// Tạo hồ sơ quần áo đã có kết quả (đã qua policy) và trả id lượt kiểm tra.
Future<String> seedDoneClothing(
  ItemRepository repo, {
  bool wantPrice = true,
  int identifyConfidence = 90,
  String verdict = 'likely_authentic',
  Map<String, Object?> extraAnswers = const {},
}) async {
  final draft = await repo.createDraft('clothing');
  final checkId = draft.check.id;
  await repo.updateContext(checkId, {
    'check_authenticity': true,
    'want_price': wantPrice,
    ...extraAnswers,
  });
  await repo.saveAnalysis(
    checkId: checkId,
    identifyJson: {
      'isAnalyzable': true,
      'categoryId': 'clothing',
      'name': 'Áo khoác bomber',
      'brand': 'Uniqlo',
      'identifyConfidence': identifyConfidence,
      'possiblyDangerous': false,
      'keyFeatures': <String>[],
    },
    resultJson: {
      'summary': 'Áo còn tốt',
      'confidence': 80,
      'condition': {'grade': 'B', 'description': 'Hơi sờn gấu', 'defects': []},
      'authenticity': {
        'verdict': verdict,
        'checkpoints': [
          {'name': 'Mác', 'observation': 'rõ', 'result': 'pass'},
        ],
        'redFlags': <String>[],
      },
      'photoIds': <String>[],
    },
    policyNotes: const [],
    model: 'm',
    promptVersion: 'v',
    identifiedName: 'Áo khoác bomber',
  );
  return checkId;
}
