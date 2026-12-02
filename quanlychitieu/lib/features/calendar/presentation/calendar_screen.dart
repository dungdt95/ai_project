import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../data/models/bank_deposit.dart';
import '../../../data/models/calendar_note.dart';
import '../../../data/models/loan.dart';
import '../../../data/models/transaction.dart';
import '../../../data/models/transaction_filter.dart';
import '../../../data/repositories/calendar_note_repository.dart';
import '../../../data/repositories/deposit_repository.dart';
import '../../../data/repositories/loan_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../transactions/presentation/add_transaction_screen.dart';
import '../../transactions/presentation/linked_tx_info.dart';
import 'note_editor.dart';
import 'notes_list_screen.dart';

final _noteRepo = CalendarNoteRepository();
final _txRepo = TransactionRepository();
final _depositRepo = DepositRepository();
final _loanRepo = LoanRepository();

/// Dữ liệu của một tháng trên lịch: ghi chú, thu/chi theo ngày, giao dịch, sổ đáo hạn,
/// khoản vay đến hạn.
class CalendarMonthData {
  final List<CalendarNote> notes;
  final Map<String, DailyTotal> totals;
  final Map<String, List<Transaction>> transactionsByDate;
  final Map<String, List<BankDeposit>> depositsByDate;
  final Map<String, List<Loan>> loansByDate;

  const CalendarMonthData({
    required this.notes,
    required this.totals,
    required this.transactionsByDate,
    required this.depositsByDate,
    required this.loansByDate,
  });

  bool hasDue(String date) =>
      depositsByDate.containsKey(date) || loansByDate.containsKey(date);
}

/// Key là (năm, tháng).
final calendarMonthProvider =
    FutureProvider.family<CalendarMonthData, (int, int)>((ref, ym) async {
  ref.watch(dataVersionProvider);
  final (year, month) = ym;
  final notes = await _noteRepo.getByMonth(year, month);
  final totals = await _txRepo.getDailyTotals(year, month);
  final txs = await _txRepo.getAll(TransactionFilter(
    startDate: toIso(DateTime(year, month, 1)),
    endDate: toIso(DateTime(year, month + 1, 0)),
  ));
  final deposits = await _depositRepo.getDueInMonth(year, month);
  final loans = await _loanRepo.getDueInMonth(year, month);

  final txByDate = <String, List<Transaction>>{};
  for (final t in txs) {
    txByDate.putIfAbsent(t.date, () => []).add(t);
  }
  final depositsByDate = <String, List<BankDeposit>>{};
  for (final d in deposits) {
    depositsByDate.putIfAbsent(d.dueDate, () => []).add(d);
  }
  final loansByDate = <String, List<Loan>>{};
  for (final l in loans) {
    loansByDate.putIfAbsent(l.expectedReturnDate, () => []).add(l);
  }
  return CalendarMonthData(
    notes: notes,
    totals: totals,
    transactionsByDate: txByDate,
    depositsByDate: depositsByDate,
    loansByDate: loansByDate,
  );
});

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  CalendarFormat _format = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final asyncMonth = ref.watch(calendarMonthProvider((_focusedDay.year, _focusedDay.month)));
    final selectedLunar = solarToLunar(_selectedDay);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch'),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            tooltip: 'Chọn tháng/năm',
            onPressed: _pickMonthYear,
          ),
          IconButton(
            icon: const Icon(Icons.today),
            tooltip: 'Hôm nay',
            onPressed: () => setState(() {
              _focusedDay = DateTime.now();
              _selectedDay = DateTime.now();
            }),
          ),
          IconButton(
            icon: const Icon(Icons.list_alt),
            tooltip: 'Tất cả ghi chú',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotesListScreen()),
            ),
          ),
        ],
      ),
      body: asyncMonth.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải lịch lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được dữ liệu lịch'));
        },
        data: (month) {
          // Group notes by date string (YYYY-MM-DD)
          final notesByDate = <String, List<CalendarNote>>{};
          for (final n in month.notes) {
            notesByDate.putIfAbsent(n.date, () => []).add(n);
          }

          final selectedKey = toIso(_selectedDay);
          final selectedNotes = notesByDate[selectedKey] ?? const <CalendarNote>[];
          final selectedTx = month.transactionsByDate[selectedKey] ?? const <Transaction>[];
          final selectedDeposits = month.depositsByDate[selectedKey] ?? const <BankDeposit>[];
          final selectedLoans = month.loansByDate[selectedKey] ?? const <Loan>[];
          final hasDue = selectedDeposits.isNotEmpty || selectedLoans.isNotEmpty;

          // Cả trang cuộn được: lịch + 3 nhóm không vừa màn hình 640dp.
          return ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              Card(
                margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: TableCalendar(
                  firstDay: DateTime(1950, 1, 1),
                  lastDay: DateTime(DateTime.now().year + 20, 12, 31),
                  focusedDay: _focusedDay,
                  selectedDayPredicate: (d) => isSameDay(d, _selectedDay),
                  calendarFormat: _format,
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  rowHeight: 64,
                  onDaySelected: (selected, focused) {
                    setState(() {
                      _selectedDay = selected;
                      _focusedDay = focused;
                    });
                  },
                  onPageChanged: (focused) {
                    setState(() => _focusedDay = focused);
                  },
                  onHeaderTapped: (_) => _pickMonthYear(),
                  onFormatChanged: (f) => setState(() => _format = f),
                  availableCalendarFormats: const {
                    CalendarFormat.month: 'Tháng',
                    CalendarFormat.twoWeeks: '2 tuần',
                    CalendarFormat.week: 'Tuần',
                  },
                  headerStyle: const HeaderStyle(
                    formatButtonShowsNext: false,
                    titleCentered: true,
                  ),
                  calendarBuilders: CalendarBuilders(
                    defaultBuilder: (context, day, focusedDay) =>
                        _buildDayCell(day, month, notesByDate, isSelected: false, isToday: false),
                    todayBuilder: (context, day, focusedDay) =>
                        _buildDayCell(day, month, notesByDate, isSelected: false, isToday: true),
                    selectedBuilder: (context, day, focusedDay) =>
                        _buildDayCell(day, month, notesByDate, isSelected: true, isToday: false),
                    outsideBuilder: (context, day, focusedDay) => Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('${day.day}',
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 13)),
                          Text(solarToLunar(day).short,
                              style: const TextStyle(
                                  fontSize: 9, color: Colors.grey)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Selected day info
              Container(
                margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formatDate(_selectedDay),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                          Text('Âm lịch: ${selectedLunar.formatted}/${selectedLunar.year}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _addNote(_selectedDay),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Thêm ghi chú'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                      ),
                    ),
                  ],
                ),
              ),
              if (selectedTx.isEmpty && !hasDue && selectedNotes.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text('Chưa có gì cho ngày này',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ),
                ),
              if (selectedTx.isNotEmpty) ...[
                const _GroupTitle('Giao dịch'),
                for (final t in selectedTx) _TxTile(t),
              ],
              if (hasDue) ...[
                const _GroupTitle('Đáo hạn / Hẹn trả'),
                for (final d in selectedDeposits) _DepositTile(d),
                for (final l in selectedLoans) _LoanTile(l),
              ],
              if (selectedNotes.isNotEmpty) ...[
                const _GroupTitle('Ghi chú'),
                for (final note in selectedNotes)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: AppColors.primary,
                        child: Icon(Icons.event_note, color: Colors.white, size: 20),
                      ),
                      title: Text(note.title,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: note.content != null
                          ? Text(note.content!, maxLines: 2, overflow: TextOverflow.ellipsis)
                          : null,
                      onTap: () => _editNote(note),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                        onPressed: () => _deleteNote(note),
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Ô ngày: số ngày, âm lịch, rồi thu (xanh) / chi (đỏ) dạng rút gọn. Mỗi nhãn nằm trong
  /// FittedBox nên số lớn (≥ 1 tỷ) co lại thay vì tràn ở ô ~46dp của màn 360dp.
  Widget _buildDayCell(DateTime day, CalendarMonthData month,
      Map<String, List<CalendarNote>> notesByDate,
      {required bool isSelected, required bool isToday}) {
    final lunar = solarToLunar(day);
    final isMot = lunar.day == 1; // mùng 1
    final key = toIso(day);
    final total = month.totals[key];
    final hasNote = notesByDate.containsKey(key);
    final hasDue = month.hasDue(key);

    Widget label(String text, Color color) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, style: TextStyle(fontSize: 9, height: 1.1, color: color)),
        );

    return Container(
      margin: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.primary
            : isToday
                ? AppColors.primary.withValues(alpha: 0.25)
                : null,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected || isToday ? FontWeight.bold : FontWeight.normal,
                    color: isSelected
                        ? Colors.white
                        : day.weekday == DateTime.sunday
                            ? Colors.red
                            : null,
                  ),
                ),
                Text(
                  isMot ? '${lunar.day}/${lunar.month}' : '${lunar.day}',
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.1,
                    color: isSelected
                        ? Colors.white70
                        : isMot
                            ? AppColors.expense
                            : Colors.grey[600],
                    fontWeight: isMot ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                if (total != null && total.income > 0)
                  label(formatCompact(total.income),
                      isSelected ? Colors.lightGreenAccent : AppColors.income),
                if (total != null && total.expense > 0)
                  label(formatCompact(total.expense),
                      isSelected ? Colors.red.shade100 : AppColors.expense),
              ],
            ),
          ),
          if (hasNote)
            Positioned(
              top: 3,
              left: 4,
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          if (hasDue)
            Positioned(
              top: 2,
              right: 3,
              child: Icon(Icons.notifications_active,
                  size: 10, color: isSelected ? Colors.white : AppColors.loan),
            ),
        ],
      ),
    );
  }

  Future<void> _pickMonthYear() async {
    final picked = await showMonthYearPicker(context, _focusedDay);
    if (picked != null && mounted) {
      setState(() {
        // Giữ nguyên ngày nếu có thể, nếu không lấy ngày 1
        final day = _focusedDay.day.clamp(1, DateTime(picked.year, picked.month + 1, 0).day);
        _focusedDay = DateTime(picked.year, picked.month, day);
      });
    }
  }

  Future<void> _addNote(DateTime date) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NoteEditor(date: date),
    );
    if (saved == true && mounted) bumpDataVersion(ref);
  }

  Future<void> _editNote(CalendarNote note) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NoteEditor(date: DateTime.parse(note.date), existing: note),
    );
    if (saved == true && mounted) bumpDataVersion(ref);
  }

  Future<void> _deleteNote(CalendarNote note) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa ghi chú'),
        content: Text('Xóa "${note.title}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (ok == true) {
      await _noteRepo.delete(note.id!);
      if (mounted) bumpDataVersion(ref);
    }
  }
}

class _GroupTitle extends StatelessWidget {
  final String text;
  const _GroupTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
        child: Text(text,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

class _TxTile extends StatelessWidget {
  final Transaction tx;
  const _TxTile(this.tx);

  @override
  Widget build(BuildContext context) {
    final cat = tx.category;
    final isExpense = tx.type == 'expense';
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: ListTile(
        dense: true,
        leading: CircleAvatar(
          radius: 16,
          backgroundColor: colorFromHex(cat?.color).withValues(alpha: 0.15),
          child: Icon(tx.isTransfer ? Icons.swap_horiz : iconFromString(cat?.icon),
              size: 18, color: colorFromHex(cat?.color)),
        ),
        title: Text(
          tx.isTransfer
              ? tx.transferLabel
              : (cat?.name ?? 'Danh mục'),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: tx.note != null
            ? Text(tx.note!, maxLines: 1, overflow: TextOverflow.ellipsis)
            : null,
        trailing: Text(
          tx.isTransfer
              ? formatCurrency(tx.amount)
              : '${isExpense ? '-' : '+'}${formatCurrency(tx.amount)}',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: tx.isTransfer ? muted : (isExpense ? AppColors.expense : AppColors.income),
          ),
        ),
        onTap: () => tx.isLinked
            ? showLinkedTxInfo(context, tx)
            : Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AddTransactionScreen(transaction: tx)),
              ),
      ),
    );
  }
}

class _DepositTile extends StatelessWidget {
  final BankDeposit deposit;
  const _DepositTile(this.deposit);

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.account_balance, color: AppColors.deposit),
          title: Text('Sổ tiết kiệm ${deposit.bank?.name ?? ''} đáo hạn',
              overflow: TextOverflow.ellipsis),
          trailing: Text(formatCurrency(deposit.amount),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      );
}

class _LoanTile extends StatelessWidget {
  final Loan loan;
  const _LoanTile(this.loan);

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.handshake_outlined, color: AppColors.loan),
          title: Text('${loan.borrower?.name ?? 'Người vay'} hẹn trả',
              overflow: TextOverflow.ellipsis),
          trailing: Text(formatCurrency(loan.remaining > 0 ? loan.remaining : 0),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      );
}
