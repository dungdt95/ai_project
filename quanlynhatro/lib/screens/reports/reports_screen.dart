import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/constants.dart';
import '../../models/expense.dart';
import '../../models/invoice.dart';
import '../../models/payment.dart';
import '../../models/room.dart';
import '../../providers/app_state.dart';
import '../../services/excel_export_service.dart';
import '../../services/report_data_loader.dart';
import '../../utils/chart_calc.dart';
import '../../utils/finance_calc.dart';
import '../../utils/format_utils.dart';
import '../../utils/report_calc.dart';
import '../../widgets/location_selector.dart';
import '../../widgets/report_charts.dart';
import '../expenses/expenses_screen.dart';
import '../locations/location_form_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late int _month;
  late int _year;

  // Tab tổng hợp
  List<Invoice> _allInvoices = [];
  // Tab theo địa điểm
  List<Invoice> _locationInvoices = [];
  // Các lần thu có paid_at trong tháng đang xem (tab tổng hợp / theo địa điểm)
  List<Payment> _allPayments = [];
  List<Payment> _locationPayments = [];
  // Chi phí của tháng đang xem (mọi địa điểm / địa điểm hiện tại)
  List<Expense> _allExpenses = [];
  List<Expense> _locationExpenses = [];
  // Toàn bộ phòng của mọi địa điểm (để tra tên phòng ở tab Tổng hợp)
  List<Room> _allRooms = [];
  // Biểu đồ Thu/Chi/Lợi nhuận 6 tháng và tỷ lệ lấp đầy
  List<MonthFinance> _financeAll = [];
  List<MonthFinance> _financeLoc = [];
  Occupancy _occupancyAll = const Occupancy(occupied: 0, total: 0);
  Map<int, Occupancy> _occupancyByLoc = {};
  bool _exporting = false;
  String? _loadedKey;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final now = DateTime.now();
    _month = now.month;
    _year = now.year;
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _keyOf(AppState app) => '${app.currentLocationId}_${app.dataVersion}';

  Future<void> _load() async {
    final app = context.read<AppState>();
    _loadedKey = _keyOf(app);
    final all = await app.invoicesOfMonthAll(_month, _year);
    final loc = await app.invoicesOfMonth(_month, _year);
    final rooms = await app.roomRepo.getAll();
    final allPay = await app.paymentRepo.listPaidInMonth(_month, _year);
    final locPay = await app.paymentRepo.listPaidInMonth(_month, _year,
        roomIds: app.rooms.map((r) => r.id!).toList());
    final allExp = await app.expenseRepo.listByMonth(_month, _year);
    final locExp = app.currentLocationId == -1
        ? <Expense>[]
        : await app.expenseRepo
            .listByLocationMonth(app.currentLocationId, _month, _year);
    final finAll = await ReportDataLoader.loadMonthlyFinance(app,
        month: _month, year: _year);
    final finLoc = app.currentLocationId == -1
        ? <MonthFinance>[]
        : await ReportDataLoader.loadMonthlyFinance(app,
            month: _month, year: _year, locationId: app.currentLocationId);
    final occ = await ReportDataLoader.loadOccupancy(app);
    if (mounted) {
      setState(() {
        _financeAll = finAll;
        _financeLoc = finLoc;
        _occupancyAll = occ.overall;
        _occupancyByLoc = occ.byLocation;
        _allExpenses = allExp;
        _locationExpenses = locExp;
        _allInvoices = all;
        _locationInvoices = loc;
        _allRooms = rooms;
        _allPayments = allPay;
        _locationPayments = locPay;
      });
    }
  }

  Future<void> _changeMonth() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _MonthYearDialog(initial: DateTime(_year, _month)),
    );
    if (picked != null) {
      setState(() {
        _month = picked.month;
        _year = picked.year;
      });
      await _load();
    }
  }

  Future<void> _openExpenses() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            ExpensesScreen(initialMonth: _month, initialYear: _year)));
    if (mounted) await _load();
  }

  /// Chọn phạm vi (tháng đang xem / cả năm) rồi xuất file .xlsx và chia sẻ.
  Future<void> _exportExcel() async {
    if (_exporting) return;
    final scope = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Xuất báo cáo Excel',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Gồm 3 sheet: Tổng hợp, Theo địa điểm, Chi phí'),
            ),
            ListTile(
              leading: const Icon(Icons.calendar_view_month),
              title: Text(
                  'Tháng đang xem (${FormatUtils.monthYear(_month, _year)})'),
              onTap: () => Navigator.pop(ctx, 'month'),
            ),
            ListTile(
              leading: const Icon(Icons.calendar_today),
              title: Text('Cả năm $_year'),
              onTap: () => Navigator.pop(ctx, 'year'),
            ),
          ],
        ),
      ),
    );
    if (scope == null || !mounted) return;
    final app = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final month = scope == 'month' ? _month : null;
      final data = await ReportDataLoader.loadExportData(app,
          year: _year, month: month);
      final bytes = buildReportExcel(data);
      final dir = await getTemporaryDirectory();
      final name = month != null
          ? 'baocao_$_year${month.toString().padLeft(2, '0')}.xlsx'
          : 'baocao_$_year.xlsx';
      final file = File(p.join(dir.path, name));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await Share.shareXFiles(
        [
          XFile(file.path,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
        ],
        text: 'Báo cáo ${data.periodLabel}',
      );
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Không xuất được file Excel. Hãy thử lại.')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (_loadedKey != _keyOf(app)) {
      // Gán key trước khi tải để không lặp vô hạn; tải sau frame hiện tại.
      _loadedKey = _keyOf(app);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: _changeMonth,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Báo cáo ${FormatUtils.monthYear(_month, _year)}'),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Xuất Excel',
            icon: _exporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.file_download_outlined),
            onPressed: _exporting ? null : _exportExcel,
          ),
          IconButton(
            tooltip: 'Chi phí',
            icon: const Icon(Icons.receipt_long),
            onPressed: _openExpenses,
          ),
          LocationSelector(
            locations: app.locations,
            currentLocationId: app.currentLocationId,
            onChanged: (id) async {
              await context.read<AppState>().switchLocation(id);
              await _load();
            },
            onAddNew: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const LocationFormScreen(),
            )),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Tổng hợp'),
            Tab(text: 'Theo địa điểm'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildAllTab(app),
          _buildLocationTab(app),
        ],
      ),
    );
  }

  // ── Tab tổng hợp tất cả địa điểm ──────────────────────────────────────────

  Widget _buildAllTab(AppState app) {
    final invoices = _allInvoices;
    final roomMap = {for (final r in _allRooms) r.id!: r};
    final locationNames = {
      for (final l in app.locations) l.id!: l.name,
    };

    final summary = calcMonthReport(
        month: _month, year: _year, invoices: invoices, payments: _allPayments);

    int prevM = _month - 1, prevY = _year;
    if (prevM == 0) {
      prevM = 12;
      prevY--;
    }

    return _ReportContent(
      month: _month,
      year: _year,
      invoices: invoices,
      expenses: _allExpenses,
      onOpenExpenses: _openExpenses,
      roomMap: roomMap,
      locationNames: locationNames,
      summary: summary,
      finance: _financeAll,
      occupancyRows: [
        ('Toàn hệ thống', _occupancyAll, true),
        for (final l in app.locations)
          if (_occupancyByLoc[l.id] != null)
            (l.name, _occupancyByLoc[l.id]!, false),
      ],
      subtitle: 'Tất cả địa điểm',
      onRefresh: _load,
      prevMonthLoader: () => app.invoicesOfMonthAll(prevM, prevY),
    );
  }

  // ── Tab theo địa điểm hiện tại ────────────────────────────────────────────

  Widget _buildLocationTab(AppState app) {
    final invoices = _locationInvoices;
    final roomMap = {for (final r in app.rooms) r.id!: r};

    final summary = calcMonthReport(
        month: _month,
        year: _year,
        invoices: invoices,
        payments: _locationPayments);

    int prevM = _month - 1, prevY = _year;
    if (prevM == 0) {
      prevM = 12;
      prevY--;
    }

    return _ReportContent(
      month: _month,
      year: _year,
      invoices: invoices,
      expenses: _locationExpenses,
      onOpenExpenses: _openExpenses,
      roomMap: roomMap,
      summary: summary,
      finance: _financeLoc,
      occupancyRows: [
        if (_occupancyByLoc[app.currentLocationId] != null)
          (
            app.currentLocation?.name ?? '—',
            _occupancyByLoc[app.currentLocationId]!,
            true
          ),
      ],
      subtitle: app.currentLocation?.name ?? '—',
      onRefresh: _load,
      prevMonthLoader: () => app.invoicesOfMonth(prevM, prevY),
    );
  }
}

// ── Shared report content widget ──────────────────────────────────────────────

class _ReportContent extends StatefulWidget {
  final int month;
  final int year;
  final List<Invoice> invoices;
  final List<Expense> expenses;
  final VoidCallback onOpenExpenses;
  final Map<int, Room> roomMap;
  final Map<int, String> locationNames; // rỗng = không hiển thị địa điểm
  final MonthReportSummary summary;
  final List<MonthFinance> finance;
  final List<(String, Occupancy, bool)> occupancyRows;
  final String subtitle;
  final Future<void> Function() onRefresh;
  final Future<List<Invoice>> Function() prevMonthLoader;

  const _ReportContent({
    required this.month,
    required this.year,
    required this.invoices,
    required this.expenses,
    required this.onOpenExpenses,
    required this.roomMap,
    this.locationNames = const {},
    required this.summary,
    this.finance = const [],
    this.occupancyRows = const [],
    required this.subtitle,
    required this.onRefresh,
    required this.prevMonthLoader,
  });

  @override
  State<_ReportContent> createState() => _ReportContentState();
}

class _ReportContentState extends State<_ReportContent> {
  int _prevTotal = 0;

  @override
  void initState() {
    super.initState();
    _loadPrev();
  }

  @override
  void didUpdateWidget(_ReportContent old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month || old.year != widget.year ||
        old.subtitle != widget.subtitle) {
      _loadPrev();
    }
  }

  Future<void> _loadPrev() async {
    final prev = await widget.prevMonthLoader();
    if (mounted) {
      setState(() => _prevTotal = prev.fold<int>(0, (s, i) => s + i.total));
    }
  }

  @override
  Widget build(BuildContext context) {
    final diff = widget.summary.revenue - _prevTotal;
    final pct = _prevTotal == 0 ? 0.0 : (diff / _prevTotal) * 100;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _summaryCard(widget.summary, diff, pct),
          const SizedBox(height: 16),
          _profitCard(),
          const SizedBox(height: 16),
          _chartCard(),
          const SizedBox(height: 16),
          _occupancyCard(),
          ..._reconcileCards(),
          const SizedBox(height: 16),
          _breakdownCard(),
          const SizedBox(height: 16),
          _detailTable(),
        ],
      ),
    );
  }

  Widget _summaryCard(MonthReportSummary s, int diff, double pct) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.subtitle,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
            const Text('Doanh thu tháng',
                style: TextStyle(color: AppColors.textSecondary)),
            Text('${FormatUtils.money(s.revenue)}đ',
                style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary)),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(diff >= 0 ? Icons.trending_up : Icons.trending_down,
                    size: 16,
                    color: diff >= 0
                        ? AppColors.statusOccupied
                        : AppColors.statusVacant),
                const SizedBox(width: 4),
                Text(
                    '${diff >= 0 ? '+' : ''}${FormatUtils.money(diff)}đ (${pct.toStringAsFixed(1)}%) so với tháng trước',
                    style: const TextStyle(fontSize: 12)),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                    child: _miniStat(
                        'Thực thu (trong tháng)',
                        '${FormatUtils.money(s.collected)}đ',
                        AppColors.statusOccupied)),
                Expanded(
                    child: _miniStat('Còn nợ',
                        '${FormatUtils.money(s.outstanding)}đ', Colors.orange)),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
                'Doanh thu = tổng hóa đơn tháng (không gồm nợ cũ). '
                'Thực thu = tiền đã thu trong tháng này. '
                'Còn nợ = còn thiếu, đã gồm nợ cũ, không tính hóa đơn đã kết chuyển.',
                style: TextStyle(
                    fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _profitCard() {
    final spent = totalExpense(widget.expenses);
    final profit =
        netProfit(collected: widget.summary.collected, totalExpense: spent);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Thu – Chi',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
                TextButton.icon(
                  onPressed: widget.onOpenExpenses,
                  icon: const Icon(Icons.receipt_long, size: 18),
                  label: const Text('Chi phí'),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                    child: _miniStat(
                        'Thực thu',
                        '${FormatUtils.money(widget.summary.collected)}đ',
                        AppColors.statusOccupied)),
                Expanded(
                    child: _miniStat('Tổng chi',
                        '${FormatUtils.money(spent)}đ', Colors.deepOrange)),
              ],
            ),
            const Divider(height: 24),
            const Text('Lợi nhuận ròng',
                style: TextStyle(color: AppColors.textSecondary)),
            Text('${FormatUtils.money(profit)}đ',
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: profit >= 0
                        ? AppColors.statusOccupied
                        : AppColors.statusVacant)),
            const SizedBox(height: 4),
            const Text(
                'Lợi nhuận ròng = Thực thu − Tổng chi. Thực thu gồm cả phần '
                'trừ vào tiền cọc khi quyết toán trả phòng.',
                style:
                    TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _chartCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Thu – Chi – Lợi nhuận 6 tháng',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 4),
            Text(widget.subtitle,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            if (widget.finance.isEmpty)
              const Text('Chưa có dữ liệu.',
                  style: TextStyle(color: AppColors.textSecondary))
            else
              MonthlyFinanceChart(data: widget.finance),
            const SizedBox(height: 4),
            const Text('Vuốt ngang để xem hết; chạm vào cột để xem số tiền.',
                style:
                    TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _occupancyCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tỷ lệ lấp đầy',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 4),
            if (widget.occupancyRows.isEmpty)
              const Text('Chưa có phòng nào.',
                  style: TextStyle(color: AppColors.textSecondary))
            else
              for (final r in widget.occupancyRows)
                OccupancyBar(label: r.$1, occupancy: r.$2, emphasized: r.$3),
            const SizedBox(height: 4),
            const Text('Lấp đầy = số phòng đang có khách / tổng số phòng.',
                style:
                    TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  /// Thẻ đối chiếu điện/nước; chỉ hiện khi có chi phí ghi số kWh / m³.
  List<Widget> _reconcileCards() {
    final elec = reconcileElectric(widget.invoices, widget.expenses);
    final water = reconcileWater(widget.invoices, widget.expenses);
    if (elec == null && water == null) return const [];
    return [
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Đối chiếu điện/nước',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (elec != null) _reconcileRow('Điện', 'kWh', elec),
              if (water != null) _reconcileRow('Nước', 'm³', water),
              const SizedBox(height: 4),
              const Text(
                  'Chênh lệch = số trên hóa đơn nhà nước − tổng số các phòng '
                  'đã dùng. Cảnh báo khi hao hụt trên 10%.',
                  style:
                      TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _reconcileRow(String name, String unit, MeterReconcile r) {
    final color = r.isWarning ? Colors.orange.shade800 : AppColors.textPrimary;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: r.isWarning ? Colors.orange.withValues(alpha: 0.12) : null,
        borderRadius: BorderRadius.circular(8),
        border:
            Border.all(color: r.isWarning ? Colors.orange : Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Hóa đơn nhà nước: ${FormatUtils.money(r.billUsed)} $unit'),
          Text('Tổng các phòng: ${FormatUtils.money(r.roomsUsed)} $unit'),
          Text(
              'Chênh lệch: ${r.diff >= 0 ? '' : '−'}${FormatUtils.money(r.diff.abs())} $unit '
              '(${r.lossPercent.toStringAsFixed(1)}%)',
              style: TextStyle(fontWeight: FontWeight.bold, color: color)),
          if (r.isWarning)
            Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    size: 16, color: Colors.orange.shade800),
                const SizedBox(width: 4),
                Expanded(
                    child: Text('Hao hụt cao, nên kiểm tra công tơ/rò rỉ.',
                        style: TextStyle(
                            fontSize: 12, color: Colors.orange.shade800))),
              ],
            ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 12, color: AppColors.textSecondary)),
        Text(value,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }

  Widget _breakdownCard() {
    final invoices = widget.invoices;
    final items = [
      ('Tiền phòng', invoices.fold<int>(0, (s, i) => s + i.rentFee),
          Colors.blue),
      ('Mạng internet',
          invoices.fold<int>(0, (s, i) => s + i.internetFee), Colors.purple),
      ('Thang máy, VS',
          invoices.fold<int>(0, (s, i) => s + i.elevatorFee), Colors.teal),
      ('Máy giặt',
          invoices.fold<int>(0, (s, i) => s + i.washingFee), Colors.indigo),
      ('Tiền điện', invoices.fold<int>(0, (s, i) => s + i.elecFee),
          Colors.orange),
      ('Tiền nước', invoices.fold<int>(0, (s, i) => s + i.waterFee),
          Colors.cyan),
      if (invoices.any((i) => i.extraFee != 0))
        ('Phụ phí/Giảm trừ', invoices.fold<int>(0, (s, i) => s + i.extraFee),
            Colors.deepOrange),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Cơ cấu doanh thu',
                style:
                    TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration:
                          BoxDecoration(color: item.$3, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(item.$1)),
                    Text('${FormatUtils.money(item.$2)}đ'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _roomLabel(int roomId) {
    final room = widget.roomMap[roomId];
    if (room == null) return '?';
    final loc = widget.locationNames[room.locationId];
    return loc == null ? room.roomNumber : '${room.roomNumber} ($loc)';
  }

  Widget _detailTable() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text('Chi tiết theo phòng',
                  style:
                      TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 18,
                headingRowColor:
                    MaterialStateProperty.all(Colors.grey.shade100),
                columns: const [
                  DataColumn(label: Text('STT')),
                  DataColumn(label: Text('Phòng')),
                  DataColumn(label: Text('Tiền phòng'), numeric: true),
                  DataColumn(label: Text('Điện'), numeric: true),
                  DataColumn(label: Text('Nước'), numeric: true),
                  DataColumn(label: Text('Khác'), numeric: true),
                  DataColumn(label: Text('Tổng'), numeric: true),
                ],
                rows: [
                  for (int i = 0; i < widget.invoices.length; i++)
                    DataRow(cells: [
                      DataCell(Text('${i + 1}')),
                      DataCell(Text(_roomLabel(widget.invoices[i].roomId))),
                      DataCell(Text(
                          FormatUtils.money(widget.invoices[i].rentFee))),
                      DataCell(
                          Text(FormatUtils.money(widget.invoices[i].elecFee))),
                      DataCell(Text(
                          FormatUtils.money(widget.invoices[i].waterFee))),
                      DataCell(Text(FormatUtils.money(
                          widget.invoices[i].internetFee +
                              widget.invoices[i].elevatorFee +
                              widget.invoices[i].washingFee +
                              widget.invoices[i].extraFee))),
                      DataCell(Text(
                          FormatUtils.money(widget.invoices[i].total),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold))),
                    ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Month/Year picker dialog (reused from invoices screen) ────────────────────

class _MonthYearDialog extends StatefulWidget {
  final DateTime initial;
  const _MonthYearDialog({required this.initial});
  @override
  State<_MonthYearDialog> createState() => _MonthYearDialogState();
}

class _MonthYearDialogState extends State<_MonthYearDialog> {
  late int _month;
  late int _year;

  @override
  void initState() {
    super.initState();
    _month = widget.initial.month;
    _year = widget.initial.year;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Chọn tháng'),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                    onPressed: () => setState(() => _year--),
                    icon: const Icon(Icons.chevron_left)),
                Text('Năm $_year',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                    onPressed: () => setState(() => _year++),
                    icon: const Icon(Icons.chevron_right)),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(
                  12,
                  (i) => ChoiceChip(
                        label: Text('Th ${i + 1}'),
                        selected: _month == i + 1,
                        onSelected: (_) => setState(() => _month = i + 1),
                      )),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, DateTime(_year, _month)),
          child: const Text('Chọn'),
        ),
      ],
    );
  }
}
