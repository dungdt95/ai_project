import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' hide Category;

import '../core/ai/ai_settings.dart';
import '../core/ai/gemini_client.dart';
import '../core/ai/prompts.dart';
import '../core/image/image_processor.dart';
import '../models/ai_validators.dart';
import '../models/analysis_result.dart';
import '../models/chat_message.dart';
import '../models/check.dart';
import '../models/check_photo.dart';
import '../models/identify_result.dart';
import '../models/item.dart';
import '../models/json_reader.dart';
import '../models/result_policy.dart';
import 'ai_access.dart';
import 'category_repository.dart';
import 'chat_repository.dart';
import 'item_repository.dart';
import 'photo_store.dart';

/// Hỏi đáp tiếp về một hồ sơ (PLAN §4.9). Tin người dùng được lưu TRƯỚC khi gọi AI nên
/// lỗi mạng không làm mất câu hỏi và ảnh; "Gửi lại" chỉ gọi lại [reply].
class ChatService {
  ChatService({
    required this.items,
    required this.chats,
    required this.photos,
    required this.categories,
    required this.client,
    required this.access,
    required this.processor,
    required this.settings,
  });

  /// Số tin gần nhất (tính cả câu hỏi mới) đưa vào ngữ cảnh.
  static const int historyLimit = 10;
  static const int maxPhotosPerMessage = 2;
  static const int maxTextLength = 2000;

  final ItemRepository items;
  final ChatRepository chats;
  final PhotoStore photos;
  final CategoryRepository categories;
  final GeminiClient client;
  final AiAccess access;
  final ImageProcessor processor;
  final AiSettings Function() settings;

  Future<List<ChatMessage>> messages(String itemId) => chats.messages(itemId);

  Future<void> clear(String itemId) => chats.clear(itemId);

  /// Lưu câu hỏi (và ≤ 2 ảnh vào hồ sơ như ảnh bổ sung của lượt kiểm tra mới nhất).
  Future<ChatMessage> addUserMessage(
    String itemId,
    String text, {
    List<Uint8List> rawPhotos = const [],
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) {
      throw const AiException('Hãy nhập câu hỏi trước khi gửi.');
    }
    if (clean.length > maxTextLength) {
      throw const AiException('Câu hỏi quá dài. Hãy rút gọn dưới 2000 ký tự.');
    }
    if (rawPhotos.length > maxPhotosPerMessage) {
      throw const AiException('Mỗi tin chỉ đính kèm tối đa 2 ảnh.');
    }
    try {
      final photoIds = <String>[];
      if (rawPhotos.isNotEmpty) {
        final item = await _requireItem(itemId);
        final checkId = item.latestCheckId;
        if (checkId == null) {
          throw const AiException('Hồ sơ chưa có lượt kiểm tra để lưu ảnh.');
        }
        // Xử lý HẾT ảnh trước; chỉ khi mọi ảnh ổn mới ghi file + DB (một transaction).
        final processed = [
          for (final raw in rawPhotos) await processor.processPickedPhoto(raw),
        ];
        final saved = await items.addPhotos(
          checkId: checkId,
          photos: [
            for (final p in processed)
              (
                bytes: p.bytes,
                width: p.width,
                height: p.height,
                quality: p.quality,
              ),
          ],
        );
        photoIds.addAll(saved.map((p) => p.id));
      }
      return await chats.add(
        itemId: itemId,
        role: ChatRole.user,
        text: clean,
        photoIds: photoIds,
      );
    } on ImageProcessingException catch (e) {
      throw AiException(e.message);
    } on AiException {
      rethrow;
    } on DataFormatException catch (e) {
      throw AiException(e.message);
    } on Object catch (e) {
      debugPrint('Lỗi lưu tin nhắn: ${e.runtimeType}');
      throw const AiException('Không lưu được tin nhắn. Hãy thử lại.');
    }
  }

  /// Gọi AI trả lời tin người dùng mới nhất và lưu câu trả lời (đã qua bộ lọc an toàn).
  Future<ChatMessage> reply(String itemId, {CancelToken? cancelToken}) async {
    final apiKey = await access.requireKey();
    try {
      final recent = await chats.recent(itemId, limit: historyLimit);
      if (recent.isEmpty || recent.last.role != ChatRole.user) {
        throw const AiException('Không có câu hỏi nào để trả lời.');
      }
      final question = recent.last;
      final history = recent.sublist(0, recent.length - 1);
      final item = await _requireItem(itemId);
      final catalog = await categories.load();
      final category = catalog.byId(item.categoryId);
      if (category == null) {
        throw AiException(
          'Danh mục "${item.categoryId}" không còn được hỗ trợ.',
        );
      }
      final images = await _attachedImages(item, question);
      final latest = await _latestDoneCheck(item);
      final prompt = Prompts.chatTurn(
        context: Prompts.chatContext(
          category: category,
          identify: _identify(latest, item),
          result: _result(latest),
          answers: latest?.contextAnswers ?? const {},
        ),
        history: history,
        question: question,
        attachedPhotos: images.length,
      );
      final answer = await client.generateText(
        apiKey: apiKey,
        model: settings().model,
        systemInstruction: Prompts.chatSystem,
        prompt: prompt,
        images: [for (final b in images) AiImage(b)],
        cancelToken: cancelToken,
      );
      final safe = containsBannedPhrase(answer, categoryId: item.categoryId)
          ? hiddenChatNotice
          : answer;
      return await chats.add(itemId: itemId, role: ChatRole.model, text: safe);
    } on AiException {
      rethrow;
    } on ImageProcessingException catch (e) {
      throw AiException(e.message);
    } on DataFormatException catch (e) {
      throw AiException(e.message);
    } on Object catch (e) {
      debugPrint('Lỗi hỏi đáp: ${e.runtimeType}');
      throw const AiException('Đã xảy ra lỗi khi hỏi đáp. Hãy thử lại.');
    }
  }

  // ---- nội bộ ----

  Future<Item> _requireItem(String itemId) async {
    final item = await items.getItem(itemId);
    if (item == null) {
      throw const AiException('Không tìm thấy hồ sơ. Có thể hồ sơ đã bị xoá.');
    }
    return item;
  }

  /// Lượt đã xong mới nhất: `latest_check_id`, nếu chưa xong thì lượt xong gần nhất.
  Future<Check?> _latestDoneCheck(Item item) async {
    final id = item.latestCheckId;
    if (id != null) {
      final c = await items.getCheck(id);
      if (c != null && c.state == CheckState.done) return c;
    }
    final all = await items.checksOfItem(item.id);
    return all.where((c) => c.state == CheckState.done).lastOrNull;
  }

  IdentifyResult? _identify(Check? check, Item item) {
    final json = check?.identifyJson;
    if (json == null) return null;
    try {
      return parseIdentify(json, fallbackCategoryId: item.categoryId);
    } on FormatException {
      return null;
    }
  }

  AnalysisResult? _result(Check? check) {
    final json = check?.resultJson;
    if (json == null) return null;
    try {
      return parseAnalysis(json);
    } on FormatException {
      return null;
    }
  }

  /// Ảnh đính kèm của câu hỏi, nén lại cho AI. File mất thì bỏ qua ảnh đó.
  Future<List<Uint8List>> _attachedImages(
    Item item,
    ChatMessage question,
  ) async {
    if (question.photoIds.isEmpty) return const [];
    final all = await items.photosOfItem(item.id);
    final out = <Uint8List>[];
    for (final id in question.photoIds) {
      final CheckPhoto? photo = all.where((p) => p.id == id).firstOrNull;
      if (photo == null) continue;
      try {
        final File file = await photos.fileFor(item.id, photo.fileName);
        out.add(await processor.prepareForAi(await file.readAsBytes()));
      } on FileSystemException {
        debugPrint('Bỏ qua ảnh đính kèm không đọc được.');
      }
    }
    return out;
  }
}
