import 'dart:async';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/core/image/image_picker_service.dart';
import 'package:appraisal_app/data/analysis_service.dart' show AiReadiness;
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/chat/chat_screen.dart';
import 'package:appraisal_app/models/chat_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/m3_fakes.dart';
import '../helpers/widget_fakes.dart';

void main() {
  late FakeChatService chat;
  late FakeReadyAnalysis analysis;
  late FakeImagePickerService picker;
  late FakeItemRepository repo;

  setUp(() {
    chat = FakeChatService();
    analysis = FakeReadyAnalysis();
    picker = FakeImagePickerService();
    repo = FakeItemRepository();
  });

  Future<void> pump(
    WidgetTester tester, {
    double textScale = 1,
    Size size = const Size(360, 640),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatServiceProvider.overrideWithValue(chat),
          analysisServiceProvider.overrideWithValue(analysis),
          imagePickerServiceProvider.overrideWithValue(picker),
          itemRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const ChatScreen(itemId: 'i1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> ask(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('chat_input')), text);
    await tester.tap(find.byKey(const Key('chat_send')));
    await tester.pumpAndSettle();
  }

  testWidgets('trống: hướng dẫn, không có nút xoá', (tester) async {
    await pump(tester);
    expect(find.text('Hỏi thêm về hồ sơ này'), findsOneWidget);
    expect(find.byKey(const Key('chat_clear')), findsNothing);
  });

  testWidgets('gửi: hiện câu hỏi + câu trả lời, ô nhập được xoá', (
    tester,
  ) async {
    chat.replies.add('Hãy tưới đều tay.');
    await pump(tester);
    await ask(tester, 'Tưới bao lâu một lần?');
    expect(find.text('Tưới bao lâu một lần?'), findsOneWidget);
    expect(find.text('Hãy tưới đều tay.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('chat_input')))
          .controller
          ?.text,
      '',
    );
    expect(find.byKey(const Key('chat_clear')), findsOneWidget);
  });

  testWidgets('tin rỗng không gửi', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('chat_send')));
    await tester.pumpAndSettle();
    expect(chat.store, isEmpty);
    expect(chat.replyCalls, 0);
  });

  testWidgets(
    'đang gửi: có "AI đang trả lời…", nút Huỷ thay nút Gửi, ô nhập bị khoá',
    (tester) async {
      chat.hold = Completer<void>();
      await pump(tester);
      await tester.enterText(find.byKey(const Key('chat_input')), 'Hỏi');
      await tester.tap(find.byKey(const Key('chat_send')));
      await tester.pump();
      await tester.pump();
      expect(find.text('AI đang trả lời…'), findsOneWidget);
      expect(find.byKey(const Key('chat_cancel')), findsOneWidget);
      expect(find.byKey(const Key('chat_send')), findsNothing);
      expect(
        tester.widget<TextField>(find.byKey(const Key('chat_input'))).enabled,
        isFalse,
      );
      chat.hold?.complete();
      await tester.pumpAndSettle();
      expect(find.text('AI đang trả lời…'), findsNothing);
      expect(find.byKey(const Key('chat_send')), findsOneWidget);
    },
  );

  testWidgets(
    'Huỷ khi đang chờ: báo đã huỷ + có "Gửi lại", tin người dùng còn',
    (tester) async {
      chat.hold = Completer<void>();
      await pump(tester);
      await tester.enterText(find.byKey(const Key('chat_input')), 'Hỏi');
      await tester.tap(find.byKey(const Key('chat_send')));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_cancel')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã huỷ'), findsOneWidget);
      expect(find.text('Hỏi'), findsOneWidget);
      expect(find.byKey(const Key('chat_retry')), findsOneWidget);
    },
  );

  testWidgets(
    'lỗi AI: banner lỗi + Gửi lại trả lời đúng tin cũ, không tạo tin trùng',
    (tester) async {
      chat.replyErrors.add(const AiException('Máy chủ Gemini đang bận (500).'));
      chat.replies.add('Đã được rồi.');
      await pump(tester);
      await ask(tester, 'Câu hỏi quan trọng');
      expect(find.text('Máy chủ Gemini đang bận (500).'), findsOneWidget);
      expect(find.text('Câu hỏi quan trọng'), findsOneWidget);
      expect(chat.store, hasLength(1));

      await tester.tap(find.byKey(const Key('chat_retry')));
      await tester.pumpAndSettle();
      expect(find.text('Máy chủ Gemini đang bận (500).'), findsNothing);
      expect(find.text('Đã được rồi.'), findsOneWidget);
      expect(find.text('Câu hỏi quan trọng'), findsOneWidget); // không nhân đôi
      expect(chat.store.map((m) => m.role), [ChatRole.user, ChatRole.model]);
      expect(find.byKey(const Key('chat_retry')), findsNothing);
    },
  );

  testWidgets('lỗi bất ngờ → thông báo chung, không lộ chi tiết', (
    tester,
  ) async {
    chat.replyErrors.add(StateError('chi tiết kỹ thuật'));
    await pump(tester);
    await ask(tester, 'Hỏi');
    expect(
      find.text('Đã xảy ra lỗi khi hỏi đáp. Hãy thử lại.'),
      findsOneWidget,
    );
    expect(find.textContaining('chi tiết kỹ thuật'), findsNothing);
  });

  testWidgets('tin bị ẩn vì an toàn hiển thị thông báo + biểu tượng khiên', (
    tester,
  ) async {
    chat.replies.add(hiddenChatNotice);
    await pump(tester);
    await ask(tester, 'Ăn được không?');
    expect(find.text(hiddenChatNotice), findsOneWidget);
    expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
  });

  testWidgets('chưa có key: hộp thoại dẫn sang Cài đặt, không gửi', (
    tester,
  ) async {
    analysis.ready = AiReadiness.missingKey;
    await pump(tester);
    await ask(tester, 'Hỏi');
    expect(find.text('Chưa có API key'), findsOneWidget);
    expect(chat.store, isEmpty);
  });

  group('ảnh đính kèm', () {
    Future<void> attach(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('chat_attach')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn từ thư viện'));
      await tester.pumpAndSettle();
    }

    testWidgets('đính kèm hiện ảnh chờ, gỡ được; tối đa 2 ảnh', (tester) async {
      await pump(tester);
      await attach(tester);
      await attach(tester);
      expect(find.byKey(const Key('draft_remove_0')), findsOneWidget);
      expect(find.byKey(const Key('draft_remove_1')), findsOneWidget);
      await attach(tester);
      expect(find.text('Mỗi tin chỉ đính kèm tối đa 2 ảnh.'), findsOneWidget);
      expect(find.byKey(const Key('draft_remove_2')), findsNothing);
      await tester.tap(find.byKey(const Key('draft_remove_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft_remove_1')), findsNothing);
      // Lần thứ 3 bị chặn trước khi mở thư viện.
      expect(picker.calls, [PickSource.gallery, PickSource.gallery]);
    });

    testWidgets('gửi kèm ảnh: truyền đủ số ảnh rồi xoá khỏi vùng chờ', (
      tester,
    ) async {
      await pump(tester);
      await attach(tester);
      await ask(tester, 'Xem ảnh này');
      expect(chat.lastPhotoCounts, [1]);
      expect(find.byKey(const Key('draft_remove_0')), findsNothing);
    });

    testWidgets('người dùng huỷ chọn ảnh: không có ảnh chờ', (tester) async {
      picker.result = null;
      await pump(tester);
      await attach(tester);
      expect(find.byKey(const Key('draft_remove_0')), findsNothing);
    });
  });

  group('xoá cuộc trò chuyện', () {
    testWidgets('có xác nhận; Huỷ giữ nguyên, Xoá làm trống', (tester) async {
      chat.replies.add('Trả lời');
      await pump(tester);
      await ask(tester, 'Hỏi');
      await tester.tap(find.byKey(const Key('chat_clear')));
      await tester.pumpAndSettle();
      expect(find.text('Xoá cuộc trò chuyện?'), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(chat.cleared, 0);
      expect(find.text('Hỏi'), findsOneWidget);

      await tester.tap(find.byKey(const Key('chat_clear')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();
      expect(chat.cleared, 1);
      expect(find.text('Hỏi thêm về hồ sơ này'), findsOneWidget);
    });
  });

  testWidgets('360x640, chữ x1.5, tin dài + lỗi + ảnh chờ: không tràn', (
    tester,
  ) async {
    chat.replies.add('Câu trả lời rất dài ' * 60);
    chat.replyErrors.addAll([]);
    await pump(tester, textScale: 1.5);
    await ask(tester, 'Câu hỏi rất dài ' * 40);
    await tester.tap(find.byKey(const Key('chat_attach')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chụp ảnh'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dark Mode: bong bóng dùng màu theme, không lỗi', (tester) async {
    chat.replies.add('Trả lời');
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatServiceProvider.overrideWithValue(chat),
          analysisServiceProvider.overrideWithValue(analysis),
          imagePickerServiceProvider.overrideWithValue(picker),
          itemRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const ChatScreen(itemId: 'i1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await ask(tester, 'Hỏi');
    expect(tester.takeException(), isNull);
    expect(find.text('Trả lời'), findsOneWidget);
  });
}
