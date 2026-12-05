import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/platform/link_opener.dart';
import 'package:appraisal_app/data/analysis_service.dart';
import 'package:appraisal_app/data/chat_service.dart';
import 'package:appraisal_app/data/price_service.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/chat_message.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';

/// Chỉ cần `readiness()` cho cổng `ensureAiReady`.
class FakeReadyAnalysis extends Fake implements AnalysisService {
  AiReadiness ready = AiReadiness.ready;
  Future<AnalysisOutcome> Function(
    String checkId,
    CancelToken? token,
    void Function(AnalysisStep)? onStep,
  )?
  onAnalyze;

  @override
  Future<AnalysisOutcome> analyze(
    String checkId, {
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
    bool reidentify = false,
  }) => onAnalyze!(checkId, cancelToken, onStep);

  @override
  Future<AiReadiness> readiness() async => ready;
}

class FakePriceService extends Fake implements PriceService {
  final List<String> calls = [];
  Object? error;
  Completer<void>? hold;
  PriceEstimate result = const PriceEstimate(
    currency: 'VND',
    low: 100000,
    high: 200000,
    basis: 'ước',
  );

  @override
  Future<PriceEstimate> estimate(
    String checkId, {
    CancelToken? cancelToken,
  }) async {
    calls.add(checkId);
    await hold?.future;
    final e = error;
    if (e != null) throw e;
    return result;
  }
}

class FakeLinkOpener implements LinkOpener {
  final List<String> opened = [];
  bool success = true;

  @override
  Future<bool> open(String url) async {
    opened.add(url);
    return success;
  }
}

/// Dịch vụ hỏi đáp trong bộ nhớ.
class FakeChatService extends Fake implements ChatService {
  final List<ChatMessage> store = [];
  final List<Object> replyErrors = [];
  final List<String> replies = [];
  Completer<void>? hold;
  int replyCalls = 0;
  int cleared = 0;
  List<int> lastPhotoCounts = [];
  var _n = 0;

  ChatMessage _add(
    String itemId,
    ChatRole role,
    String text,
    List<String> photos,
  ) {
    final m = ChatMessage(
      id: 'm${++_n}',
      itemId: itemId,
      role: role,
      text: text,
      photoIds: photos,
      createdAt: _n,
    );
    store.add(m);
    return m;
  }

  @override
  Future<List<ChatMessage>> messages(String itemId) async => List.of(store);

  @override
  Future<ChatMessage> addUserMessage(
    String itemId,
    String text, {
    List<dynamic> rawPhotos = const [],
  }) async {
    lastPhotoCounts.add(rawPhotos.length);
    return _add(itemId, ChatRole.user, text.trim(), [
      for (var i = 0; i < rawPhotos.length; i++) 'ph$i',
    ]);
  }

  @override
  Future<ChatMessage> reply(String itemId, {CancelToken? cancelToken}) async {
    replyCalls++;
    final gate = hold;
    if (gate != null) {
      await Future.any<Object?>([
        gate.future,
        if (cancelToken != null) cancelToken.whenCancel,
      ]);
      if (cancelToken?.isCancelled ?? false) throw const AiCancelledException();
    }
    if (replyErrors.isNotEmpty) throw replyErrors.removeAt(0);
    final text = replies.isNotEmpty ? replies.removeAt(0) : 'Trả lời mẫu';
    return _add(itemId, ChatRole.model, text, const []);
  }

  @override
  Future<void> clear(String itemId) async {
    cleared++;
    store.clear();
  }
}

/// Danh mục thật từ asset (đọc đồng bộ để dùng được trong testWidgets).
CategoryCatalog realCatalog() => CategoryCatalog.fromJson(
  jsonDecode(File('assets/categories/categories.json').readAsStringSync()),
);
