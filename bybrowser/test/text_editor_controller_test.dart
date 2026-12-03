import 'dart:convert';

import 'package:bybrowser/core/models/document_ref.dart';
import 'package:bybrowser/core/recent/recent_files.dart';
import 'package:bybrowser/features/text_editor/text_editor_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TextEditorController O(1) dirty check', () {
    test('di chuyển con trỏ và chọn vùng giữ nguyên CodeLines, isDirty=false và 0 notifications', () {
      final ctl = TextEditorController(_bytes('alpha\nbeta\ngamma'));
      addTearDown(ctl.dispose);

      final initialLines = ctl.code.codeLines;
      expect(ctl.isDirty, isFalse);

      var notifications = 0;
      ctl.addListener(() => notifications++);

      ctl.code.moveCursor(AxisDirection.right);
      expect(identical(ctl.code.codeLines, initialLines), isTrue);
      expect(ctl.isDirty, isFalse);
      expect(notifications, 0);

      ctl.code.selectAll();
      expect(identical(ctl.code.codeLines, initialLines), isTrue);
      expect(ctl.isDirty, isFalse);
      expect(notifications, 0);

      ctl.code.selection = const CodeLineSelection.collapsed(index: 1, offset: 2);
      expect(identical(ctl.code.codeLines, initialLines), isTrue);
      expect(ctl.isDirty, isFalse);
      expect(notifications, 0);
    });

    test('chỉnh sửa cập nhật isDirty=true, di chuyển con trỏ sau đó không phát thêm notification', () {
      final ctl = TextEditorController(_bytes('hello\nworld'));
      addTearDown(ctl.dispose);

      var notifications = 0;
      ctl.addListener(() => notifications++);

      ctl.code.replaceSelection('!');
      expect(ctl.isDirty, isTrue);
      expect(notifications, 1);

      final editedLines = ctl.code.codeLines;
      ctl.code.moveCursor(AxisDirection.right);
      ctl.code.selection = const CodeLineSelection.collapsed(index: 1, offset: 2);
      expect(identical(ctl.code.codeLines, editedLines), isTrue);
      expect(ctl.isDirty, isTrue);
      expect(notifications, 1);
    });

    test('undo về trạng thái ban đầu đưa isDirty=false theo identical(codeLines, _savedLines)', () {
      final ctl = TextEditorController(_bytes('abc\ndef'));
      addTearDown(ctl.dispose);

      final initialLines = ctl.code.codeLines;
      ctl.code.replaceSelection('X');
      expect(ctl.isDirty, isTrue);

      ctl.code.undo();
      expect(identical(ctl.code.codeLines, initialLines), isTrue);
      expect(ctl.isDirty, isFalse);

      ctl.code.redo();
      expect(ctl.isDirty, isTrue);
    });

    test('xóa thủ công về đúng văn bản gốc đưa isDirty=false dù CodeLines khác tham chiếu', () {
      final ctl = TextEditorController(_bytes('hello'));
      addTearDown(ctl.dispose);

      final initialLines = ctl.code.codeLines;
      ctl.code.selection = const CodeLineSelection.collapsed(index: 0, offset: 5);
      ctl.code.replaceSelection('!');
      expect(ctl.isDirty, isTrue);

      ctl.code.deleteBackward();
      expect(identical(ctl.code.codeLines, initialLines), isFalse);
      expect(ctl.code.text, 'hello');
      expect(ctl.isDirty, isFalse);
    });

    test('gấp/mở khối code (collapseChunk/expandChunk) đổi CodeLines nhưng vẫn sạch', () {
      final ctl = TextEditorController(_bytes('line0\nline1\nline2\nline3'));
      addTearDown(ctl.dispose);

      final initialLines = ctl.code.codeLines;
      ctl.code.collapseChunk(0, 2);
      expect(identical(ctl.code.codeLines, initialLines), isFalse);
      expect(ctl.isDirty, isFalse);

      ctl.code.expandChunk(0);
      expect(ctl.isDirty, isFalse);
    });

    test('markSaved giữa chừng cập nhật mốc lưu mới', () {
      final ctl = TextEditorController(_bytes('line1\nline2'));
      addTearDown(ctl.dispose);

      ctl.code.replaceSelection('A');
      expect(ctl.isDirty, isTrue);
      ctl.markSaved();
      expect(ctl.isDirty, isFalse);

      // Sửa trên dòng khác để re_editor tạo node undo mới sau mốc lưu.
      ctl.code.selection = const CodeLineSelection.collapsed(index: 1, offset: 0);
      ctl.code.applyNewLine();
      expect(ctl.isDirty, isTrue);

      ctl.code.undo();
      expect(ctl.isDirty, isFalse);
    });
  });

  group('TextEditorPage widget regression', () {
    const safChannel = MethodChannel('com.dtdung.bybrowser/saf');

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(safChannel, (call) async => null);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(safChannel, null);
    });

    testWidgets('mount TextEditorPage không lỗi build, StatusBar cập nhật theo con trỏ, gõ bật * và Lưu/markSaved tắt *', (tester) async {
      final recents = RecentFilesStore();
      await recents.load();

      final errors = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        errors.add(details);
        previousOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = previousOnError);

      await tester.pumpWidget(
        MaterialApp(
          home: TextEditorPage(
            document: const DocumentRef(
              uri: 'content://doc/a.txt',
              name: 'a.txt',
            ),
            bytes: _bytes('hello\nworld'),
            recents: recents,
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(errors, isEmpty);
      expect(tester.takeException(), isNull);
      expect(find.text('a.txt'), findsOneWidget);
      expect(find.textContaining('Dòng 1, Cột 1'), findsOneWidget);

      final editor = tester.widget<CodeEditor>(find.byType(CodeEditor));
      final code = editor.controller!;
      code.selection =
          const CodeLineSelection.collapsed(index: 1, offset: 3);
      await tester.pump();

      expect(errors, isEmpty);
      expect(find.textContaining('Dòng 2, Cột 4'), findsOneWidget);
      expect(find.text('a.txt'), findsOneWidget);

      code.replaceSelection('!');
      await tester.pump();

      expect(errors, isEmpty);
      expect(find.text('a.txt *'), findsOneWidget);

      // Nhấn Lưu (gọi encode + SafService.writeBytes + markSaved) -> xóa dấu *.
      await tester.tap(find.widgetWithIcon(IconButton, Icons.save_outlined));
      await tester.pumpAndSettle();

      expect(errors, isEmpty);
      expect(find.text('a.txt'), findsOneWidget);
    });
  });
}
