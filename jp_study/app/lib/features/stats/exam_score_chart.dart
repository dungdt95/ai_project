import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../data/stats/stats_calculator.dart';

/// Biểu đồ đường điểm thi theo thời gian (trục X = thứ tự các lần thi, tooltip hiện ngày + điểm).
class ExamScoreChart extends StatelessWidget {
  const ExamScoreChart({super.key, required this.points, this.maxScore = 180});

  final List<ExamScorePoint> points;
  final double maxScore;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spots = [for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].score.toDouble())];
    final top = points.fold<int>(0, (m, p) => p.score > m ? p.score : m);
    final maxY = top > maxScore ? top.toDouble() : maxScore;
    String dateOf(int i) {
      final d = points[i].takenAt;
      return '${d.day}/${d.month}';
    }

    return SizedBox(
      height: 220,
      child: LineChart(
        key: const ValueKey('exam_chart'),
        LineChartData(
          minY: 0,
          maxY: maxY,
          minX: 0,
          maxX: points.length <= 1 ? 1 : (points.length - 1).toDouble(),
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 36)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: points.length > 6 ? (points.length / 6).ceilToDouble() : 1,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (v != i.toDouble() || i < 0 || i >= points.length) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(dateOf(i), style: const TextStyle(fontSize: 10)),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${dateOf(s.x.toInt())}: ${points[s.x.toInt()].score} điểm'
                    '${points[s.x.toInt()].passed ? ' · Đỗ' : ' · Trượt'}',
                    TextStyle(color: scheme.onInverseSurface),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: false,
              color: scheme.primary,
              barWidth: 3,
              dotData: FlDotData(
                getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                  radius: 4,
                  color: points[spot.x.toInt()].passed ? scheme.primary : scheme.error,
                  strokeWidth: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
