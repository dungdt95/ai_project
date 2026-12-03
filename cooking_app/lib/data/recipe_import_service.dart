import 'dart:typed_data';

import '../core/ai/gemini_client.dart';
import '../core/services/web_page_fetcher.dart';
import '../core/utils/html_text.dart';
import '../core/utils/link_kind.dart';
import '../models/family_profile.dart';
import '../models/recipe.dart';
import 'recipe_ai_service.dart';

/// Import công thức từ ảnh / văn bản dán / link (PLAN_PHASE2 §5.1).
/// Kết quả luôn là bản nháp `draft-…` nguồn `user_custom`, chưa lưu DB.
class RecipeImportService {
  RecipeImportService({required this._ai, required this._fetcher});

  static const String unsupportedLinkMessage =
      'Chưa đọc được link này. Hãy dán phần mô tả công thức vào ô văn bản.';

  final RecipeAiService _ai;
  final WebPageFetcher _fetcher;

  Future<Recipe> fromText(String text, {required FamilyProfile profile}) async {
    final t = text.trim();
    if (t.isEmpty) {
      throw const AiException('Hãy dán nội dung công thức vào ô văn bản.');
    }
    if (t.length > maxImportChars) {
      throw const AiException(
        'Nội dung dài quá 20.000 ký tự. Hãy chỉ dán phần công thức.',
      );
    }
    return _ai.importRecipe(text: t, profile: profile);
  }

  Future<Recipe> fromImages(
    List<Uint8List> images, {
    required FamilyProfile profile,
  }) async {
    if (images.isEmpty) {
      throw const AiException('Hãy chọn ít nhất một ảnh công thức.');
    }
    return _ai.importRecipe(images: images, profile: profile);
  }

  Future<Recipe> fromLink(
    String input, {
    required FamilyProfile profile,
  }) async {
    final link = classifyLink(input);
    final url = link.url;
    switch (link.kind) {
      case LinkKind.invalid:
        throw const AiException(
          'Link chưa hợp lệ. Hãy dán đầy đủ địa chỉ bắt đầu bằng http hoặc https.',
        );
      case LinkKind.unsupported:
        throw const AiException(unsupportedLinkMessage);
      case LinkKind.youtube:
        return _ai.importRecipe(
          youtubeUrl: url,
          sourceUrl: url,
          profile: profile,
        );
      case LinkKind.article:
        final html = await _fetcher.fetchHtml(Uri.parse(url!));
        final content = buildArticleContent(html);
        if (content.isEmpty) {
          throw const AiException(
            'Trang này không có nội dung chữ đọc được. '
            'Hãy dán phần mô tả công thức vào ô văn bản.',
          );
        }
        return _ai.importRecipe(
          text: content,
          sourceUrl: url,
          profile: profile,
        );
    }
  }

  /// JSON-LD Recipe (nếu có, rất chính xác) đặt trước, rồi tới chữ của trang;
  /// tổng cộng ≤ [maxImportChars]. Trả rỗng nếu trang không có chữ nào.
  static String buildArticleContent(String html) {
    final jsonLd = extractRecipeJsonLd(html);
    final text = htmlToText(html);
    if (jsonLd == null) return text;
    final merged =
        'DỮ LIỆU CÔNG THỨC (JSON-LD):\n$jsonLd\n\nNỘI DUNG TRANG:\n$text';
    return merged.length <= maxImportChars
        ? merged
        : merged.substring(0, maxImportChars);
  }
}
