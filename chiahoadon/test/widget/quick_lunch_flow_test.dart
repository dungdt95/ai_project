import 'package:chiahoadon/core/utils/vn_text.dart';
import 'package:chiahoadon/data/dao/bill_dao.dart';
import 'package:chiahoadon/data/dao/group_dao.dart';
import 'package:chiahoadon/data/dao/item_preset_dao.dart';
import 'package:chiahoadon/data/dao/member_dao.dart';
import 'package:chiahoadon/data/dao/settings_dao.dart';
import 'package:chiahoadon/data/database/app_database.dart';
import 'package:chiahoadon/domain/models/bill_filter.dart';
import 'package:chiahoadon/domain/models/enums.dart';
import 'package:chiahoadon/domain/models/item_preset.dart';
import 'package:chiahoadon/domain/models/member.dart';
import 'package:chiahoadon/domain/models/member_group.dart';
import 'package:chiahoadon/features/bills/form/bill_form_screen.dart';
import 'package:chiahoadon/features/bills/form/person_item_assigner.dart';
import 'package:chiahoadon/features/home/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/db_test_helper.dart';
import 'widget_test_helper.dart';

/// Kiểm thử luồng tối ưu tạo hóa đơn ăn trưa: lối tắt từ Trang chủ, chọn món
/// theo từng người không bật bàn phím, đổi người trả ngay ở bước 3, và áp dụng
/// cách làm tròn mặc định từ Cài đặt.
void main() {
  setUpAll(WidgetTestHelper.initFfi);

  late AppDatabase database;
  late Member an;
  late Member binh;
  late Member chi;

  setUp(() async {
    database = await WidgetTestHelper.openDb();

    an = DbTestHelper.member('An');
    binh = DbTestHelper.member('Bình');
    chi = DbTestHelper.member('Chi');
    for (final member in [an, binh, chi]) {
      await MemberDao(database).insert(member);
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    await GroupDao(database).save(
      MemberGroup(
        id: DbTestHelper.uuid.v4(),
        name: 'Team ăn trưa',
        color: 0xFF0D9488,
        createdAt: now,
        updatedAt: now,
        memberIds: [an.id, binh.id, chi.id],
      ),
    );

    for (final (name, price) in [
      ('Cơm sườn', 45000),
      ('Bún bò', 50000),
      ('Trà đá', 5000),
    ]) {
      await ItemPresetDao(database).save(
        ItemPreset(
          id: DbTestHelper.uuid.v4(),
          name: name,
          nameNorm: VnText.normalize(name),
          unitPrice: price,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await WidgetTestHelper.settle(tester);
    await tester.tap(finder);
    await WidgetTestHelper.settle(tester);
  }

  testWidgets(
    'Ăn trưa nhanh từ Trang chủ: nhảy thẳng chọn món theo người, đổi người trả, lưu khớp tổng',
    (tester) async {
      await WidgetTestHelper.pump(
        tester,
        database: database,
        child: const HomeScreen(),
      );

      expect(find.text('Ăn trưa nhanh'), findsOneWidget);
      await tester.tap(find.text('Ăn trưa nhanh'));
      await WidgetTestHelper.settle(tester);

      // Mở thẳng ở bước 3 với chế độ Chọn theo người và nhóm Team ăn trưa.
      expect(find.text('Ăn trưa nhanh'), findsOneWidget);
      expect(find.textContaining('Chưa có món:'), findsOneWidget);

      // Đổi người trả trước ngay tại bước 3 sang Bình.
      await tester.tap(find.text('Đổi'));
      await WidgetTestHelper.settle(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Bình'));
      await WidgetTestHelper.settle(tester);

      // An đang được mở sẵn -> chạm Cơm sườn -> tự động mở sang Bình.
      await tapVisible(
        tester,
        find.widgetWithText(ActionChip, 'Cơm sườn · 45 ng').first,
      );

      // Bình đã tự mở sẵn -> chạm Bún bò -> tự động mở sang Chi.
      await tapVisible(
        tester,
        find.widgetWithText(ActionChip, 'Bún bò · 50 ng').first,
      );

      // Chi đã tự mở sẵn -> chạm Cơm sườn (tự gộp vào cùng món Cơm sườn).
      await tapVisible(
        tester,
        find.widgetWithText(ActionChip, 'Cơm sườn · 45 ng').first,
      );

      // Thanh tiến độ báo đã đủ món cho cả 3 người.
      await tester.ensureVisible(find.text('Đủ món cho cả 3 người'));
      expect(find.text('Đủ món cho cả 3 người'), findsOneWidget);
      // 2 món đã gộp: Cơm sườn (An, Chi) + Bún bò (Bình) = 140.000 đ.
      expect(find.text('Các món (2)'), findsOneWidget);

      await WidgetTestHelper.tapButton(tester, 'Tạo hóa đơn');

      final bills = await BillDao(database).getPage(const BillFilter());
      expect(bills, hasLength(1));
      final saved = (await BillDao(database).getById(bills.first.id))!;
      expect(saved.title, startsWith('Ăn trưa '));
      expect(saved.totalAmount, 140000);
      expect(saved.payers.first.memberId, binh.id);
      expect(saved.items, hasLength(2));
    },
  );

  testWidgets(
    'tắt "Tự chuyển người" thì chọn nhiều món liên tiếp cho 1 người',
    (tester) async {
      await WidgetTestHelper.pump(
        tester,
        database: database,
        child: BillFormScreen(
          quickLunch: true,
          initialParticipantIds: [an.id, binh.id],
          initialPayerId: an.id,
        ),
      );

      // Tắt chip "Tự chuyển người".
      await tapVisible(
        tester,
        find.widgetWithText(FilterChip, 'Tự chuyển người'),
      );

      // An đang mở sẵn -> chọn 2 món liên tiếp mà không nhảy sang Bình.
      await tapVisible(
        tester,
        find.widgetWithText(ActionChip, 'Cơm sườn · 45 ng').first,
      );
      await tapVisible(
        tester,
        find.widgetWithText(ActionChip, 'Trà đá · 5 ng').first,
      );

      // Bình vẫn chưa có món, An có cả 2 món (50.000 đ).
      expect(find.text('50.000 đ'), findsWidgets);
      expect(find.textContaining('Đã chọn món: 1/2 người'), findsOneWidget);
    },
  );

  testWidgets('nhấn giữ chip món nhanh để ghim sao lên đầu danh sách', (
    tester,
  ) async {
    await WidgetTestHelper.pump(
      tester,
      database: database,
      child: BillFormScreen(
        quickLunch: true,
        initialParticipantIds: [an.id, binh.id],
        initialPayerId: an.id,
      ),
    );

    final traDaChip = find.widgetWithText(ActionChip, 'Trà đá · 5 ng').first;
    await tester.ensureVisible(traDaChip);
    await WidgetTestHelper.settle(tester);
    await tester.longPress(traDaChip);
    await WidgetTestHelper.settle(tester);

    expect(find.text('Đã đưa "Trà đá" lên đầu danh sách'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsWidgets);

    final presets = await ItemPresetDao(database).getAll();
    expect(presets.first.name, 'Trà đá');
    expect(presets.first.isPinned, isTrue);
  });

  testWidgets('hóa đơn mới áp dụng cả cách làm tròn mặc định từ Cài đặt', (
    tester,
  ) async {
    await SettingsDao(database).setRoundingUnit(1000);
    await SettingsDao(database).setRoundingMode(RoundingMode.nearest);

    await WidgetTestHelper.pump(
      tester,
      database: database,
      child: BillFormScreen(
        quickLunch: true,
        initialParticipantIds: [an.id, binh.id],
        initialPayerId: an.id,
      ),
    );

    // Chọn 1 món để lưu được.
    await tapVisible(
      tester,
      find.widgetWithText(ActionChip, 'Cơm sườn · 45 ng').first,
    );
    await WidgetTestHelper.tapButton(tester, 'Tạo hóa đơn');

    final bills = await BillDao(database).getPage(const BillFilter());
    expect(bills, hasLength(1));
    expect(bills.first.roundingMode, RoundingMode.nearest);
  });

  testWidgets(
    'quay lại mở người đã có món rồi thêm món thứ 2 không nhảy sang người khác dù "Tự chuyển người" đang bật',
    (tester) async {
      await WidgetTestHelper.pump(
        tester,
        database: database,
        child: BillFormScreen(
          quickLunch: true,
          initialParticipantIds: [an.id, binh.id, chi.id],
          initialPayerId: an.id,
        ),
      );

      Finder cardFor(String name) => find.descendant(
        of: find.byType(PersonItemAssigner),
        matching: find.ancestor(
          of: find.text(name),
          matching: find.byType(Card),
        ),
      );

      // Chip "Tự chuyển người" đang bật.
      final autoChip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Tự chuyển người'),
      );
      expect(autoChip.selected, isTrue);

      // 1. An chưa có món -> chọn Cơm sườn -> tự chuyển sang Bình.
      await WidgetTestHelper.tapVisible(
        tester,
        find.descendant(
          of: cardFor('An'),
          matching: find.widgetWithText(ActionChip, 'Cơm sườn · 45 ng'),
        ),
      );
      expect(
        find.descendant(
          of: cardFor('Bình'),
          matching: find.byIcon(Icons.expand_less),
        ),
        findsOneWidget,
      );

      // 2. Quay lại mở thẻ An (đã có món Cơm sườn).
      await WidgetTestHelper.tapVisible(
        tester,
        find.descendant(of: cardFor('An'), matching: find.text('An')),
      );
      expect(
        find.descendant(
          of: cardFor('An'),
          matching: find.byIcon(Icons.expand_less),
        ),
        findsOneWidget,
      );

      // 3. Thêm món thứ 2 (Trà đá) cho An -> giữ nguyên ở An, không nhảy đi.
      await WidgetTestHelper.tapVisible(
        tester,
        find.descendant(
          of: cardFor('An'),
          matching: find.widgetWithText(ActionChip, 'Trà đá · 5 ng'),
        ),
      );

      expect(
        find.descendant(
          of: cardFor('An'),
          matching: find.byIcon(Icons.expand_less),
        ),
        findsOneWidget,
        reason: 'Người đã có món khi thêm món phụ không được tự nhảy sang người khác',
      );
      expect(
        find.descendant(
          of: cardFor('Bình'),
          matching: find.byIcon(Icons.expand_more),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cardFor('An'), matching: find.text('50.000 đ')),
        findsOneWidget,
      );

      // Nút "Tiếp: Bình" vẫn cho phép chuyển thủ công khi muốn.
      await WidgetTestHelper.tapVisible(
        tester,
        find.descendant(
          of: cardFor('An'),
          matching: find.widgetWithText(FilledButton, 'Tiếp: Bình'),
        ),
      );
      expect(
        find.descendant(
          of: cardFor('Bình'),
          matching: find.byIcon(Icons.expand_less),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'PersonItemAssigner không bị overflow trên màn hình nhỏ 360×640 dp',
    (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await ItemPresetDao(database).save(
        ItemPreset(
          id: DbTestHelper.uuid.v4(),
          name: 'Cơm tấm sườn bì chả trứng ốp la',
          nameNorm: VnText.normalize('Cơm tấm sườn bì chả trứng ốp la'),
          unitPrice: 65000,
          isPinned: true,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Ghim thêm Trà đá để có nhiều chip có icon sao.
      final traDa = (await ItemPresetDao(
        database,
      ).getAll()).firstWhere((e) => e.name == 'Trà đá');
      await ItemPresetDao(database).setPinned(traDa.id, true, now + 1);

      await WidgetTestHelper.pump(
        tester,
        database: database,
        size: const Size(360, 640),
        child: BillFormScreen(
          quickLunch: true,
          initialParticipantIds: [an.id, binh.id, chi.id],
          initialPayerId: an.id,
        ),
      );
      expect(tester.takeException(), isNull);

      // Chọn Trà đá cho An rồi mở lại An để hiện cả chip "Tự chuyển người",
      // InputChip món đã chọn, chip sao, nút "Món khác" và nút "Tiếp: Bình".
      await tapVisible(
        tester,
        find.widgetWithText(ActionChip, 'Trà đá · 5 ng').first,
      );
      await tapVisible(tester, find.text('An'));

      expect(
        find.widgetWithText(FilterChip, 'Tự chuyển người'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.star), findsWidgets);
      await WidgetTestHelper.scrollTo(tester, find.text('Món khác'));
      expect(find.widgetWithText(OutlinedButton, 'Món khác'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Tiếp: Bình'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
