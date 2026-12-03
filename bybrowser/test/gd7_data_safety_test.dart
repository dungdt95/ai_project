import 'dart:async';
import 'dart:convert';

import 'package:bybrowser/core/intent/open_intent.dart';
import 'package:bybrowser/core/models/document_ref.dart';
import 'package:bybrowser/core/recent/recent_files.dart';
import 'package:bybrowser/core/saf/saf_service.dart';
import 'package:bybrowser/core/settings/app_settings.dart';
import 'package:bybrowser/features/editor/document_editor.dart';
import 'package:bybrowser/features/editor/editor_shell.dart';
import 'package:bybrowser/features/excel_editor/csv/csv_controller.dart';
import 'package:bybrowser/features/excel_editor/csv/csv_document.dart';
import 'package:bybrowser/features/excel_editor/excel_controller.dart';
import 'package:bybrowser/features/excel_editor/excel_editor_page.dart';
import 'package:bybrowser/features/excel_editor/xlsx/xlsx_model.dart';
import 'package:bybrowser/features/excel_editor/xlsx/xlsx_reader.dart';
import 'package:bybrowser/features/home/home_page.dart';
import 'package:bybrowser/features/home/open_document.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeController extends DocumentEditorController {
  bool _dirty = false;
  bool _pending = false;
  String payload = 'hello';
  final List<String> calls = [];

  @override
  bool get isDirty => _dirty;

  @override
  bool get hasPendingChanges => _dirty || _pending;

  void setDirty(bool v) {
    _dirty = v;
    notifyListeners();
  }

  void setPending(bool v) {
    _pending = v;
    notifyListeners();
  }

  @override
  void commitPending() {
    calls.add('commitPending');
    if (_pending) {
      _pending = false;
      _dirty = true;
      notifyListeners();
    }
  }

  @override
  Future<Uint8List> encode() async {
    calls.add('encode');
    return Uint8List.fromList(utf8.encode(payload));
  }

  @override
  void markSaved() {
    calls.add('markSaved');
    _dirty = false;
    _pending = false;
    notifyListeners();
  }

  @override
  String get saveMime => 'text/plain';
}

Workbook _blankWorkbook({int sheets = 1}) => Workbook(
      sheets: [
        for (var i = 0; i < sheets; i++)
          Worksheet(
            name: 'Sheet${i + 1}',
            path: 'xl/worksheets/sheet${i + 1}.xml',
            originalXml: '<worksheet><sheetData/></worksheet>',
          ),
      ],
      sharedStrings: const [],
      styles: XlsxStyles(),
      parts: {
        'xl/workbook.xml': utf8.encode(
          '<workbook><sheets>'
          '${[for (var i = 0; i < sheets; i++) '<sheet name="Sheet${i + 1}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
          '</sheets></workbook>',
        ),
        'xl/_rels/workbook.xml.rels': utf8.encode(
          '<Relationships>'
          '${[for (var i = 0; i < sheets; i++) '<Relationship Id="rId${i + 1}" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
          '</Relationships>',
        ),
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const safChannel = MethodChannel('com.dtdung.bybrowser/saf');
  const intentChannel = MethodChannel('com.dtdung.bybrowser/intent');

  late Map<String, Uint8List> files;
  late List<String> safLog;
  late Future<Object?> Function(MethodCall call) safHandler;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    files = {};
    safLog = [];
    safHandler = (call) async {
      safLog.add(call.method);
      switch (call.method) {
        case 'getInfo':
          final uri = (call.arguments as Map)['uri'] as String;
          final name = Uri.decodeComponent(uri.split('/').last);
          return <String, Object?>{
            'uri': uri,
            'name': name,
            'size': files[uri]?.length ?? 0,
            'mime': 'text/plain',
          };
        case 'readBytes':
          final uri = (call.arguments as Map)['uri'] as String;
          return files[uri] ?? Uint8List(0);
        case 'writeBytes':
          final args = call.arguments as Map;
          files[args['uri'] as String] = args['bytes'] as Uint8List;
          return null;
        case 'createDocument':
          final name = (call.arguments as Map)['name'] as String;
          return <String, Object?>{
            'uri': 'content://saved/$name',
            'name': name,
            'size': 0,
            'mime': (call.arguments as Map)['mime'],
          };
        case 'releasePermission':
          return null;
      }
      return null;
    };

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(safChannel, (call) => safHandler(call));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(intentChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(safChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(intentChannel, null);
  });

  group('7.1 & 7.3 EditorShell commitPending & atomic _saveAs', () {
    testWidgets('hasPendingChanges bật nút Lưu + * và Save gọi commitPending trước encode', (tester) async {
      final ctl = _FakeController();
      final recents = RecentFilesStore();
      await recents.load();

      await tester.pumpWidget(MaterialApp(
        home: EditorShell(
          document: const DocumentRef(uri: 'content://doc/test.txt', name: 'test.txt'),
          controller: ctl,
          recents: recents,
          child: const SizedBox.shrink(),
        ),
      ));

      expect(find.text('test.txt'), findsOneWidget);
      var saveBtn = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.save_outlined));
      expect(saveBtn.onPressed, isNull);

      ctl.setPending(true);
      await tester.pump();

      expect(find.text('test.txt *'), findsOneWidget);
      saveBtn = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.save_outlined));
      expect(saveBtn.onPressed, isNotNull);

      await tester.tap(find.widgetWithIcon(IconButton, Icons.save_outlined));
      await tester.pumpAndSettle();

      expect(ctl.calls, ['commitPending', 'encode', 'markSaved']);
      expect(safLog, ['writeBytes']);
      expect(utf8.decode(files['content://doc/test.txt']!), 'hello');
      expect(find.text('test.txt'), findsOneWidget);
      expect(ctl.hasPendingChanges, isFalse);
    });

    testWidgets('Back với hasPendingChanges=true gọi commitPending và hiện hộp thoại Hủy/Không lưu/Lưu', (tester) async {
      for (final action in ['Hủy', 'Không lưu', 'Lưu']) {
        safLog.clear();
        files.clear();
        final ctl = _FakeController()..setPending(true);
        final recents = RecentFilesStore();
        await recents.load();

        await tester.pumpWidget(MaterialApp(
          key: ValueKey(action),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).push(MaterialPageRoute<void>(
                    builder: (_) => EditorShell(
                      document: const DocumentRef(uri: 'content://doc/a.txt', name: 'a.txt'),
                      controller: ctl,
                      recents: recents,
                      child: const SizedBox.shrink(),
                    ),
                  ));
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ));

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        expect(ctl.calls.first, 'commitPending');
        expect(find.text('Lưu thay đổi?'), findsOneWidget);

        await tester.tap(find.text(action));
        await tester.pumpAndSettle();

        if (action == 'Hủy') {
          expect(find.text('a.txt *'), findsOneWidget);
          expect(safLog, isEmpty);
        } else if (action == 'Không lưu') {
          expect(find.text('Open'), findsOneWidget);
          expect(safLog, isEmpty);
        } else {
          expect(find.text('Open'), findsOneWidget);
          expect(safLog, ['writeBytes']);
          expect(utf8.decode(files['content://doc/a.txt']!), 'hello');
        }
      }
    });

    testWidgets('_saveAs thất bại khi writeBytes giữ nguyên _doc, isDirty và recents', (tester) async {
      final ctl = _FakeController()..setDirty(true);
      final recents = RecentFilesStore();
      await recents.load();

      safHandler = (call) async {
        safLog.add(call.method);
        if (call.method == 'createDocument') {
          return <String, Object?>{
            'uri': 'content://new/new.txt',
            'name': 'new.txt',
            'size': 0,
            'mime': 'text/plain',
          };
        }
        if (call.method == 'writeBytes') {
          throw PlatformException(code: 'write_failed', message: 'disk full');
        }
        return null;
      };

      await tester.pumpWidget(MaterialApp(
        home: EditorShell(
          document: const DocumentRef(uri: 'content://old/old.txt', name: 'old.txt'),
          controller: ctl,
          recents: recents,
          child: const SizedBox.shrink(),
        ),
      ));

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu thành…'));
      await tester.pumpAndSettle();

      expect(find.text('Không lưu được'), findsOneWidget);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();

      expect(find.text('old.txt *'), findsOneWidget);
      expect(ctl.isDirty, isTrue);
      expect(recents.items, isEmpty);
    });

    testWidgets('_saveAs hủy và thành công cập nhật state đúng thứ tự', (tester) async {
      final ctl = _FakeController()..setDirty(true);
      final recents = RecentFilesStore();
      await recents.load();
      var returnNull = true;

      safHandler = (call) async {
        safLog.add(call.method);
        if (call.method == 'createDocument') {
          if (returnNull) return null;
          return <String, Object?>{
            'uri': 'content://new/new.txt',
            'name': 'new.txt',
            'size': 0,
            'mime': 'text/plain',
          };
        }
        if (call.method == 'writeBytes') {
          final args = call.arguments as Map;
          files[args['uri'] as String] = args['bytes'] as Uint8List;
          return null;
        }
        return null;
      };

      await tester.pumpWidget(MaterialApp(
        home: EditorShell(
          document: const DocumentRef(uri: 'content://old/old.txt', name: 'old.txt'),
          controller: ctl,
          recents: recents,
          child: const SizedBox.shrink(),
        ),
      ));

      // Hủy chọn đích lưu
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu thành…'));
      await tester.pumpAndSettle();
      expect(find.text('old.txt *'), findsOneWidget);
      expect(ctl.isDirty, isTrue);
      expect(safLog, ['createDocument']);

      // Lưu thành công
      returnNull = false;
      safLog.clear();
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu thành…'));
      await tester.pumpAndSettle();

      expect(safLog, ['createDocument', 'writeBytes']);
      expect(find.text('new.txt'), findsOneWidget);
      expect(ctl.isDirty, isFalse);
      expect(recents.items.map((e) => e.uri), ['content://new/new.txt']);
    });
  });

  group('7.1 Excel & CSV formula bar pending commit', () {
    test('ExcelController.setPendingInput & selectSheet gọi commitPending trước khi đổi sheet', () {
      final wb = _blankWorkbook(sheets: 2);
      final ctl = ExcelController(wb);
      var committed = 0;
      ctl.onCommitPending = () {
        committed++;
        ctl.setCellInput(ctl.selected.row, ctl.selected.col, 'from_bar');
      };

      expect(ctl.hasPendingChanges, isFalse);
      ctl.setPendingInput(true);
      expect(ctl.isDirty, isFalse);
      expect(ctl.hasPendingChanges, isTrue);

      ctl.selectSheet(1);
      expect(committed, 1);
      expect(ctl.sheetIndex, 1);
      expect(wb.sheets[0].cellAt(0, 0)?.raw, 'from_bar');
      expect(wb.sheets[1].cellAt(0, 0), isNull);
      expect(ctl.hasPendingChanges, isTrue); // isDirty = true
    });

    testWidgets('gõ trên thanh công thức Excel cập nhật * và lưu được không cần nhấn Check', (tester) async {
      final wb = _blankWorkbook(sheets: 2);
      final recents = RecentFilesStore();
      await recents.load();

      await tester.pumpWidget(MaterialApp(
        home: ExcelEditorPage(
          document: const DocumentRef(uri: 'content://doc/book.xlsx', name: 'book.xlsx'),
          controller: ExcelController(wb),
          recents: recents,
        ),
      ));
      await tester.pumpAndSettle();

      final formulaField = find.byType(TextField).first;
      await tester.enterText(formulaField, '999');
      await tester.pump();

      expect(find.text('book.xlsx *'), findsOneWidget);
      var saveBtn = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.save_outlined));
      expect(saveBtn.onPressed, isNotNull);

      // Xóa về rỗng -> hết pending
      await tester.enterText(formulaField, '');
      await tester.pump();
      expect(find.text('book.xlsx'), findsOneWidget);
      saveBtn = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.save_outlined));
      expect(saveBtn.onPressed, isNull);

      // Gõ lại 999 rồi bấm Lưu luôn
      await tester.enterText(formulaField, '999');
      await tester.pump();
      await tester.tap(find.widgetWithIcon(IconButton, Icons.save_outlined));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      final savedBytes = files['content://doc/book.xlsx']!;
      final decoded = XlsxReader.read(savedBytes);
      expect(decoded.sheets.first.cellAt(0, 0)?.raw, '999');
      expect(find.text('book.xlsx'), findsOneWidget);
    });

    testWidgets('chuyển sheet khi đang gõ dở ở ô (2, 1) không ghi đè sang Sheet 2', (tester) async {
      final wb = _blankWorkbook(sheets: 2);
      final ctl = ExcelController(wb);
      final recents = RecentFilesStore();
      await recents.load();

      await tester.pumpWidget(MaterialApp(
        home: ExcelEditorPage(
          document: const DocumentRef(uri: 'content://doc/book.xlsx', name: 'book.xlsx'),
          controller: ctl,
          recents: recents,
        ),
      ));
      await tester.pumpAndSettle();

      ctl.select(2, 1);
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'sheet1_b3');
      await tester.pump();

      ScaffoldMessenger.of(tester.element(find.byType(ExcelEditorPage))).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sheet2'));
      await tester.pumpAndSettle();

      expect(wb.sheets[0].cellAt(2, 1)?.raw, 'sheet1_b3');
      expect(wb.sheets[1].cellAt(2, 1), isNull);
    });

    testWidgets('CSV chặn đổi dấu phân cách khi có text gõ dở trên thanh công thức', (tester) async {
      final bytes = Uint8List.fromList(utf8.encode('a,b\n1,2\n'));
      final csv = CsvDocument.read(bytes, sheetName: 'data');
      final ctl = CsvController(csv, bytes: bytes, sheetName: 'data');
      final recents = RecentFilesStore();
      await recents.load();

      await tester.pumpWidget(MaterialApp(
        home: ExcelEditorPage(
          document: const DocumentRef(uri: 'content://doc/data.csv', name: 'data.csv'),
          controller: ctl,
          recents: recents,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'pending');
      await tester.pump();
      expect(ctl.hasPendingChanges, isTrue);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      // Menu ⋮ dài hơn màn hình test 800×600 sau GĐ11 → cuộn tới mục cần bấm.
      await tester.ensureVisible(find.text('Đổi dấu phân cách…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đổi dấu phân cách…'));
      await tester.pumpAndSettle();

      expect(find.text('Dấu phân cách'), findsNothing);
      expect(
        find.text('Hãy lưu hoặc hoàn tác các thay đổi trước khi đổi dấu phân cách.'),
        findsOneWidget,
      );
    });
  });

  group('7.2 Intent "Mở bằng…" unsaved guard & loading PopScope', () {
    Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        if (finder.evaluate().isNotEmpty) return;
      }
    }

    testWidgets('Intent mới khi editor đang sửa: Hủy giữ nguyên, Lưu lỗi giữ nguyên, Không lưu mở file mới', (tester) async {
      files['content://doc/first.csv'] = Uint8List.fromList(utf8.encode('a,b\n1,2\n'));
      files['content://doc/second.csv'] = Uint8List.fromList(utf8.encode('x,y\n9,8\n'));
      files['content://doc/third.csv'] = Uint8List.fromList(utf8.encode('p,q\n3,4\n'));

      final recents = RecentFilesStore();
      final settings = AppSettings();
      await recents.load();
      await settings.load();
      await recents.touch(const DocumentRef(uri: 'content://doc/first.csv', name: 'first.csv'));

      await tester.pumpWidget(MaterialApp(
        home: HomePage(recents: recents, settings: settings),
      ));
      await tester.pumpAndSettle();

      // Mở first.csv (compute() chạy trong OS isolate nên cần runAsync).
      await tester.tap(find.text('first.csv'));
      await pumpUntilFound(tester, find.text('first.csv'));
      await tester.pumpAndSettle();
      expect(find.text('first.csv'), findsOneWidget);

      // Gõ dở trên thanh công thức để thành pending/dirty
      await tester.enterText(find.byType(TextField).first, 'edited');
      await tester.pump();
      expect(find.text('first.csv *'), findsOneWidget);

      // 1. Intent second.csv → người dùng chọn Hủy
      safLog.clear();
      OpenIntent.onOpen?.call('content://doc/second.csv');
      await tester.pumpAndSettle();
      expect(find.text('Lưu thay đổi?'), findsOneWidget);

      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('first.csv *'), findsOneWidget);
      expect(safLog, isEmpty);

      // 2. Intent second.csv → người dùng chọn Lưu nhưng writeBytes thất bại
      final normalHandler = safHandler;
      safHandler = (call) async {
        safLog.add(call.method);
        if (call.method == 'writeBytes') {
          throw PlatformException(code: 'write_failed', message: 'cannot write');
        }
        return normalHandler(call);
      };
      OpenIntent.onOpen?.call('content://doc/second.csv');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(find.text('Không lưu được'), findsOneWidget);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('first.csv *'), findsOneWidget);
      expect(safLog, ['writeBytes']);

      // 3. Intent second.csv → người dùng chọn Không lưu → mở second.csv
      safHandler = normalHandler;
      safLog.clear();
      OpenIntent.onOpen?.call('content://doc/second.csv');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Không lưu'));
      await pumpUntilFound(tester, find.text('second.csv'));
      await tester.pumpAndSettle();

      expect(find.text('second.csv'), findsOneWidget);
      expect(safLog, ['getInfo', 'readBytes']);
    });

    testWidgets('openDocument loading dialog chặn maybePop trong lúc đang tải', (tester) async {
      final readCompleter = Completer<Uint8List>();
      safHandler = (call) async {
        if (call.method == 'getInfo') {
          return <String, Object?>{
            'uri': 'content://doc/slow.csv',
            'name': 'slow.csv',
            'size': 10,
            'mime': 'text/csv',
          };
        }
        if (call.method == 'readBytes') {
          return readCompleter.future;
        }
        return null;
      };

      final recents = RecentFilesStore();
      await recents.load();

      late BuildContext homeCtx;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) {
            homeCtx = ctx;
            return const Scaffold(body: Text('Home'));
          },
        ),
      ));

      final openFuture = openDocument(
        homeCtx,
        const DocumentRef(uri: 'content://doc/slow.csv', name: 'slow.csv'),
        recents,
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Thử maybePop trong lúc loading → dialog vẫn còn, không pop nhầm Home.
      await Navigator.of(homeCtx).maybePop();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);

      readCompleter.complete(Uint8List.fromList(utf8.encode('a,b\n1,2\n')));
      await pumpUntilFound(tester, find.text('slow.csv'));
      await tester.pumpAndSettle();
      expect(find.text('slow.csv'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await openFuture;
    });

    testWidgets('EditorShell.closeActiveEditors đóng nested routes và không crash khi có deactivated shell', (tester) async {
      final recents = RecentFilesStore();
      await recents.load();

      // 1. Tạo tình huống một EditorShell có child lỗi build khiến
      //    Element chưa hoàn tất mount trước khi sang cây widget mới.
      await tester.pumpWidget(MaterialApp(
        home: Stack(
          children: [
            EditorShell(
              document: const DocumentRef(uri: 'content://doc/stale.txt', name: 'stale.txt'),
              controller: _FakeController(),
              recents: recents,
              child: const SizedBox.shrink(),
            ),
            Builder(builder: (_) => throw StateError('boom')),
          ],
        ),
      ));
      expect(tester.takeException(), isA<StateError>());

      // 2. Dựng app mới với Home -> EditorShell (dirty) -> Nested Page -> AlertDialog.
      final ctl = _FakeController()..setDirty(true);
      late NavigatorState nav;
      late Route<dynamic> rootRoute;

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                nav = Navigator.of(ctx);
                rootRoute = ModalRoute.of(ctx)!;
                nav.push(MaterialPageRoute<void>(
                  builder: (_) => EditorShell(
                    document: const DocumentRef(uri: 'content://doc/active.txt', name: 'active.txt'),
                    controller: ctl,
                    recents: recents,
                    child: Builder(
                      builder: (editorCtx) => ElevatedButton(
                        onPressed: () {
                          Navigator.of(editorCtx).push(MaterialPageRoute<void>(
                            builder: (nestedCtx) => Scaffold(
                              body: ElevatedButton(
                                onPressed: () {
                                  showDialog<void>(
                                    context: nestedCtx,
                                    builder: (_) => const AlertDialog(title: Text('NestedDialog')),
                                  );
                                },
                                child: const Text('OpenDialog'),
                              ),
                            ),
                          ));
                        },
                        child: const Text('OpenNested'),
                      ),
                    ),
                  ),
                ));
              },
              child: const Text('OpenEditor'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('OpenEditor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OpenNested'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OpenDialog'));
      await tester.pumpAndSettle();
      expect(find.text('NestedDialog'), findsOneWidget);

      final closeFuture = EditorShell.closeActiveEditors(nav, rootRoute: rootRoute);
      await tester.pumpAndSettle();
      expect(find.text('Lưu thay đổi?'), findsOneWidget);

      await tester.tap(find.text('Không lưu'));
      await tester.pumpAndSettle();
      expect(await closeFuture, isTrue);
      expect(find.text('OpenEditor'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('openDocument vẫn đóng loadingRoute khi context nguồn bị unmount trước lúc SafException', (tester) async {
      final readCompleter = Completer<Uint8List>();
      safHandler = (call) async {
        if (call.method == 'getInfo') {
          return <String, Object?>{
            'uri': 'content://doc/err.xlsx',
            'name': 'err.xlsx',
            'size': 10,
            'mime': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          };
        }
        if (call.method == 'readBytes') {
          return readCompleter.future;
        }
        return null;
      };

      final recents = RecentFilesStore();
      await recents.load();
      var showChild = true;
      late void Function(VoidCallback) setHostState;
      late BuildContext childCtx;

      await tester.pumpWidget(MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Scaffold(
              body: showChild
                  ? Builder(
                      builder: (ctx) {
                        childCtx = ctx;
                        return const Text('Child');
                      },
                    )
                  : const Text('Replaced'),
            );
          },
        ),
      ));

      final openFuture = openDocument(
        childCtx,
        const DocumentRef(uri: 'content://doc/err.xlsx', name: 'err.xlsx'),
        recents,
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Unmount childCtx trong lúc đang đọc file.
      setHostState(() => showChild = false);
      await tester.pump();
      expect(childCtx.mounted, isFalse);

      readCompleter.completeError(const SafException('io_error', 'read failed'));
      await openFuture;
      await tester.pumpAndSettle();

      // loadingRoute đã được gỡ khỏi root navigator dù childCtx không còn mounted.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Replaced'), findsOneWidget);
    });
  });
}
