import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../config/constants.dart';
import '../utils/chart_calc.dart';
import '../utils/format_utils.dart';

const Color _kCollectedColor = AppColors.statusOccupied;
const Color _kExpenseColor = Colors.deepOrange;
const Color _kProfitColor = Colors.blue;

/// Biểu đồ cột Thu – Chi – Lợi nhuận theo tháng (mặc định 6 tháng).
/// Trên màn hình hẹp biểu đồ cuộn ngang thay vì bị bóp méo.
class MonthlyFinanceChart extends StatelessWidget {
  final List<MonthFinance> data;
  const MonthlyFinanceChart({super.key, required this.data});

  /// Bề rộng tối thiểu của mỗi nhóm cột (3 cột + khoảng cách).
  static const double _groupWidth = 76;
  static const double _axisWidth = 48;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();
    final values = [
      for (final d in data) ...[d.collected, d.expense, d.profit]
    ];
    final maxV = math.max(values.reduce(math.max), 1);
    final minV = math.min(values.reduce(math.min), 0);
    final maxY = maxV * 1.15;
    final minY = minV < 0 ? minV * 1.15 : 0.0;
    final interval = _niceInterval((maxY - minY) / 4);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _LegendDot(color: _kCollectedColor, label: 'Thực thu'),
            _LegendDot(color: _kExpenseColor, label: 'Chi'),
            _LegendDot(color: _kProfitColor, label: 'Lợi nhuận'),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final width =
              math.max(c.maxWidth, data.length * _groupWidth + _axisWidth);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true, // mở ra thấy tháng mới nhất trước
            child: SizedBox(
              width: width,
              height: 220,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, right: 8),
                child: BarChart(BarChartData(
                  minY: minY,
                  maxY: maxY,
                  alignment: BarChartAlignment.spaceAround,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: interval,
                    getDrawingHorizontalLine: (_) => FlLine(
                        color: Colors.grey.withValues(alpha: 0.25),
                        strokeWidth: 1),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: _axisWidth,
                        interval: interval,
                        getTitlesWidget: (v, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(formatCompactMoney(v),
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textSecondary)),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (v, meta) {
                          final i = v.toInt();
                          if (i < 0 || i >= data.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            child: Text('T${data[i].month}',
                                style: const TextStyle(fontSize: 11)),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, gi, rod, ri) {
                        const names = ['Thu', 'Chi', 'Lợi nhuận'];
                        final d = data[group.x];
                        return BarTooltipItem(
                          '${names[ri]} T${d.month}/${d.year}\n'
                          '${FormatUtils.money(rod.toY)}đ',
                          const TextStyle(color: Colors.white, fontSize: 11),
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < data.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 3,
                        barRods: [
                          _rod(data[i].collected, _kCollectedColor),
                          _rod(data[i].expense, _kExpenseColor),
                          _rod(data[i].profit, _kProfitColor),
                        ],
                      ),
                  ],
                )),
              ),
            ),
          );
        }),
      ],
    );
  }

  BarChartRodData _rod(int v, Color color) => BarChartRodData(
        toY: v.toDouble(),
        color: color,
        width: 14,
        borderRadius: BorderRadius.circular(2),
      );

  /// Làm tròn khoảng chia trục lên số "đẹp" (1, 2, 5 x 10^n).
  static double _niceInterval(double raw) {
    if (raw <= 0) return 1;
    final exp = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final f = raw / exp;
    final nice = f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10));
    return nice * exp;
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

/// Thanh % lấp đầy gọn: "Tên  8/10 phòng (80%)" + thanh tiến độ.
class OccupancyBar extends StatelessWidget {
  final String label;
  final Occupancy occupancy;
  final bool emphasized;
  const OccupancyBar({
    super.key,
    required this.label,
    required this.occupancy,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final pct = occupancy.percent;
    final weight = emphasized ? FontWeight.bold : FontWeight.w500;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: weight)),
              ),
              const SizedBox(width: 8),
              Text(
                  '${occupancy.occupied}/${occupancy.total} phòng '
                  '(${pct.toStringAsFixed(0)}%)',
                  style: TextStyle(fontSize: 12, fontWeight: weight)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (pct / 100).clamp(0.0, 1.0),
              minHeight: emphasized ? 10 : 8,
              backgroundColor: Colors.grey.shade200,
              color: pct >= 80
                  ? AppColors.statusOccupied
                  : (pct >= 50 ? Colors.orange : AppColors.statusVacant),
            ),
          ),
        ],
      ),
    );
  }
}
