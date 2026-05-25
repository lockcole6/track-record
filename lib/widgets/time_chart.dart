import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/time_record.dart';

class TimeChart extends StatelessWidget {
  final List<TimeRecord> records;
  final bool useWindAdjusted;

  const TimeChart({
    super.key,
    required this.records,
    this.useWindAdjusted = false,
  });

  double _yValue(TimeRecord r) {
    if (useWindAdjusted) {
      return r.windAdjustedSeconds ?? r.timeSeconds;
    }
    return r.timeSeconds;
  }

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Center(
          child: Text('記録がありません', style: TextStyle(color: Color(0xFF8888AA))),
        ),
      );
    }

    final yValues = records.map(_yValue).toList();
    final minTime = yValues.reduce((a, b) => a < b ? a : b);
    final maxTime = yValues.reduce((a, b) => a > b ? a : b);
    final padding = (maxTime - minTime) < 0.5 ? 0.5 : (maxTime - minTime) * 0.2;
    final yMin = minTime - padding;
    final yMax = maxTime + padding;

    final spots = records.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), _yValue(e.value));
    }).toList();

    final trendSpots = _calcTrendLine(spots, yMin, yMax);
    final color = Theme.of(context).colorScheme.primary;
    final trendColor = Theme.of(context).colorScheme.secondary;

    return Container(
      height: 200,
      padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: LineChart(
        LineChartData(
          minY: yMin,
          maxY: yMax,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: Colors.white.withValues(alpha: 0.05),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 48,
                getTitlesWidget: (value, meta) => Text(
                  _formatTime(value),
                  style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA)),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: records.length > 6 ? (records.length / 4).ceilToDouble() : 1,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= records.length) return const SizedBox.shrink();
                  return Text(
                    DateFormat('M/d').format(records[idx].recordedAt),
                    style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA)),
                  );
                },
              ),
            ),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          lineBarsData: [
            // データライン
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.3,
              color: color,
              barWidth: 2.5,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, p, barData, i) => FlDotCirclePainter(
                  radius: 4,
                  color: color,
                  strokeWidth: 2,
                  strokeColor: const Color(0xFF1C1C28),
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [color.withValues(alpha: 0.15), color.withValues(alpha: 0)],
                ),
              ),
            ),
            // 近似曲線（線形回帰）
            if (trendSpots.length >= 2)
              LineChartBarData(
                spots: trendSpots,
                isCurved: false,
                color: trendColor.withValues(alpha: 0.7),
                barWidth: 1.5,
                dashArray: [6, 4],
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: false),
              ),
          ],
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => const Color(0xFF2A2A3A),
              getTooltipItems: (touchedSpots) => touchedSpots.map((s) {
                // 近似曲線のツールチップは非表示
                if (s.barIndex == 1) return null;
                return LineTooltipItem(
                  _formatTime(s.y),
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  // 線形回帰で近似曲線の端点2つを返す
  List<FlSpot> _calcTrendLine(List<FlSpot> spots, double yMin, double yMax) {
    if (spots.length < 2) return [];
    final n = spots.length.toDouble();
    final sumX = spots.fold(0.0, (s, p) => s + p.x);
    final sumY = spots.fold(0.0, (s, p) => s + p.y);
    final sumXY = spots.fold(0.0, (s, p) => s + p.x * p.y);
    final sumX2 = spots.fold(0.0, (s, p) => s + p.x * p.x);
    final denom = n * sumX2 - sumX * sumX;
    if (denom == 0) return [];
    final m = (n * sumXY - sumX * sumY) / denom;
    final b = (sumY - m * sumX) / n;
    final x0 = spots.first.x;
    final x1 = spots.last.x;
    // Y値がグラフ範囲を大きく外れないようにクランプ
    double clamp(double y) => y.clamp(yMin - 0.5, yMax + 0.5);
    return [FlSpot(x0, clamp(m * x0 + b)), FlSpot(x1, clamp(m * x1 + b))];
  }

  String _formatTime(double seconds) {
    final mins = (seconds / 60).floor();
    if (mins > 0) {
      final rem = seconds - mins * 60;
      return '$mins:${rem.toStringAsFixed(2).padLeft(5, '0')}';
    }
    return seconds.toStringAsFixed(2);
  }
}
