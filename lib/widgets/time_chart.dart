import 'dart:math';
import 'dart:ui' as ui;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/local_storage.dart';
import '../models/time_record.dart';

class TimeChart extends StatefulWidget {
  final List<TimeRecord> records;
  final bool useWindAdjusted;
  final bool showTrend;
  final String? eventKey;

  const TimeChart({
    super.key,
    required this.records,
    this.useWindAdjusted = false,
    this.showTrend = true,
    this.eventKey,
  });

  @override
  State<TimeChart> createState() => _TimeChartState();
}

class _TimeChartState extends State<TimeChart> {
  DateTime? _startDate;
  DateTime? _endDate;
  // 縦軸の手動範囲（null = 自動）
  double? _yMinManual;
  double? _yMaxManual;

  @override
  void initState() {
    super.initState();
    _loadYRange();
    _initDates();
  }

  void _loadYRange() {
    if (widget.eventKey == null) return;
    final saved = AppStorage.getChartSettings(widget.eventKey!);
    final lo = (saved['yMin'] as num?)?.toDouble();
    final hi = (saved['yMax'] as num?)?.toDouble();
    if (lo != null && hi != null && lo < hi) {
      _yMinManual = lo;
      _yMaxManual = hi;
    }
  }

  void _saveYRange() {
    if (widget.eventKey == null) return;
    AppStorage.patchChartSettings(widget.eventKey!, {
      'yMin': _yMinManual,
      'yMax': _yMaxManual,
    });
  }

  bool get _isManualY => _yMinManual != null && _yMaxManual != null;

  void _initDates() {
    if (widget.records.isEmpty) return;
    // 保存済み設定を復元
    if (widget.eventKey != null) {
      final saved = AppStorage.getChartSettings(widget.eventKey!);
      final start = saved['startDate'] as String?;
      final end = saved['endDate'] as String?;
      if (start != null && end != null) {
        _startDate = DateTime.parse(start);
        _endDate = DateTime.parse(end);
        return;
      }
    }
    final sorted = [...widget.records]..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    _startDate = sorted.first.recordedAt;
    _endDate = sorted.last.recordedAt;
  }

  @override
  void didUpdateWidget(TimeChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.records.isEmpty || _startDate == null || _endDate == null) return;
    // 新規に追加されたレコードのみを対象にする（除外操作では日付範囲を変えない）
    final oldIds = oldWidget.records.map((r) => r.id).toSet();
    final added = widget.records.where((r) => !oldIds.contains(r.id)).toList();
    if (added.isEmpty) return;
    var changed = false;
    for (final r in added) {
      if (r.recordedAt.isBefore(_startDate!)) { _startDate = r.recordedAt; changed = true; }
      if (r.recordedAt.isAfter(_endDate!)) { _endDate = r.recordedAt; changed = true; }
    }
    if (changed) { setState(() {}); _saveDates(); }
  }

  void _saveDates() {
    if (widget.eventKey == null) return;
    AppStorage.patchChartSettings(widget.eventKey!, {
      'startDate': _startDate!.toIso8601String().substring(0, 10),
      'endDate': _endDate!.toIso8601String().substring(0, 10),
    });
  }

  double _yValue(TimeRecord r) =>
      widget.useWindAdjusted ? (r.windAdjustedSeconds ?? r.timeSeconds) : r.timeSeconds;

  @override
  Widget build(BuildContext context) {
    if (widget.records.isEmpty) {
      return Container(
        height: 200,
        decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12)),
        child: const Center(child: Text('記録がありません', style: TextStyle(color: Color(0xFF8888AA)))),
      );
    }

    _startDate ??= widget.records.first.recordedAt;
    _endDate ??= widget.records.last.recordedAt;

    final filtered = widget.records
        .where((r) => !r.recordedAt.isBefore(_startDate!) && !r.recordedAt.isAfter(_endDate!))
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

    final baseDate = _startDate!;
    final totalDays = max(1.0, _endDate!.difference(baseDate).inDays.toDouble());

    final spots = filtered.map((r) {
      final x = r.recordedAt.difference(baseDate).inDays.toDouble();
      return FlSpot(x, _yValue(r));
    }).toList();

    final dateRangeRow = _buildDateRangeRow(context);

    if (spots.isEmpty) {
      return Column(
        children: [
          dateRangeRow,
          const SizedBox(height: 8),
          Container(
            height: 200,
            decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Text('この期間に記録がありません', style: TextStyle(color: Color(0xFF8888AA)))),
          ),
        ],
      );
    }

    // 近似曲線を先に計算してy範囲に含める
    final trendSpots = widget.showTrend ? _calcTrendLine(spots, totalDays) : <FlSpot>[];

    final allYValues = [
      ...spots.map((s) => s.y),
      ...trendSpots.map((s) => s.y),
    ];
    final minTime = allYValues.reduce(min);
    final maxTime = allYValues.reduce(max);
    final padding = (maxTime - minTime) < 0.5 ? 0.5 : (maxTime - minTime) * 0.2;
    final yMin = _isManualY ? _yMinManual! : minTime - padding;
    final yMax = _isManualY ? _yMaxManual! : maxTime + padding;
    final color = Theme.of(context).colorScheme.primary;
    final trendColor = Theme.of(context).colorScheme.secondary;
    const bestColor = Color(0xFFFFD700);
    final validForBest = widget.useWindAdjusted
        ? <TimeRecord>[]
        : filtered.where((r) => r.windSpeed == null || r.windSpeed! <= 2.0).toList();
    final bestY = validForBest.isEmpty ? double.infinity : validForBest.map(_yValue).reduce(min);
    final interval = max(1.0, (totalDays / 4).ceilToDouble());
    final yInterval = _calcYInterval(yMax - yMin);
    final gridColor = Colors.white.withValues(alpha: 0.08);

    return Column(
      children: [
        dateRangeRow,
        const SizedBox(height: 8),
        Container(
          height: 200,
          padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
          decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12)),
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: totalDays,
              minY: yMin,
              maxY: yMax,
              // 手動範囲の外にはみ出た線・点は描画しない
              clipData: _isManualY ? const FlClipData.all() : const FlClipData.none(),
              gridData: FlGridData(
                show: true,
                horizontalInterval: yInterval,
                verticalInterval: interval,
                getDrawingHorizontalLine: (_) => FlLine(color: gridColor, strokeWidth: 1),
                getDrawingVerticalLine: (_) => FlLine(color: gridColor, strokeWidth: 1, dashArray: [3, 4]),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 48,
                    interval: yInterval,
                    getTitlesWidget: (value, meta) {
                      if (!_isManualY && (value == meta.min || value == meta.max)) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        _formatTime(value),
                        style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA)),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    interval: interval,
                    getTitlesWidget: (value, meta) {
                      final date = baseDate.add(Duration(days: value.round()));
                      return SideTitleWidget(
                        meta: meta,
                        fitInside: SideTitleFitInsideData.fromTitleMeta(
                          meta,
                          distanceFromEdge: 4,
                        ),
                        child: Text(
                          DateFormat('M/d').format(date),
                          style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA)),
                        ),
                      );
                    },
                  ),
                ),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  curveSmoothness: 0.3,
                  color: color,
                  barWidth: 2.5,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, p, barData, i) {
                      final isBest = spot.y == bestY;
                      return FlDotCirclePainter(
                        radius: isBest ? 5 : 4,
                        color: isBest ? bestColor : color,
                        strokeWidth: 2,
                        strokeColor: const Color(0xFF1C1C28),
                      );
                    },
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
                if (trendSpots.length >= 2)
                  LineChartBarData(
                    spots: trendSpots,
                    isCurved: false,
                    color: trendColor.withValues(alpha: 0.7),
                    barWidth: 1.5,
                    dashArray: [6, 4],
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        if (index == trendSpots.length - 1) {
                          return _TrendEndLabelPainter(
                            label: _formatTime(spot.y),
                            color: trendColor,
                          );
                        }
                        return FlDotCirclePainter(radius: 0, color: Colors.transparent, strokeWidth: 0, strokeColor: Colors.transparent);
                      },
                    ),
                    belowBarData: BarAreaData(show: false),
                  ),
              ],
              lineTouchData: LineTouchData(
                getTouchedSpotIndicator: (barData, spotIndexes) {
                  return spotIndexes.map((_) {
                    if (barData.dashArray != null) {
                      // 近似線のタッチインジケーターを非表示
                      return TouchedSpotIndicatorData(
                        const FlLine(color: Colors.transparent),
                        FlDotData(show: false),
                      );
                    }
                    return TouchedSpotIndicatorData(
                      FlLine(color: color.withValues(alpha: 0.3), strokeWidth: 1),
                      FlDotData(
                        show: true,
                        getDotPainter: (spot, __, ___, ____) => FlDotCirclePainter(
                          radius: 5,
                          color: spot.y == bestY ? bestColor : color,
                          strokeWidth: 2,
                          strokeColor: const Color(0xFF1C1C28),
                        ),
                      ),
                    );
                  }).toList();
                },
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => const Color(0xFF2A2A3A),
                  getTooltipItems: (touchedSpots) => touchedSpots.map((s) {
                    if (s.barIndex == 1) {
                      // 近似線は終点のみツールチップ表示
                      if (s.spotIndex == trendSpots.length - 1) {
                        final date = baseDate.add(Duration(days: s.x.round()));
                        return LineTooltipItem(
                          '予測 ${DateFormat('M/d').format(date)}\n${_formatTime(s.y)}',
                          TextStyle(color: trendColor, fontWeight: FontWeight.w700, fontSize: 13),
                        );
                      }
                      return null;
                    }
                    final date = baseDate.add(Duration(days: s.x.round()));
                    final record = widget.useWindAdjusted ? null : filtered.where((r) =>
                      r.recordedAt.difference(baseDate).inDays.toDouble() == s.x &&
                      _yValue(r) == s.y,
                    ).firstOrNull;
                    final windStr = record?.windSpeed != null
                      ? ' (${record!.windSpeed! >= 0 ? '+' : ''}${record.windSpeed!.toStringAsFixed(1)})'
                      : '';
                    final isBest = s.y == bestY;
                    return LineTooltipItem(
                      '${DateFormat('M/d').format(date)}\n${_formatTime(s.y)}$windStr',
                      TextStyle(
                        color: isBest ? bestColor : Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateRangeRow(BuildContext context) {
    return Row(
      children: [
        _DateChip(
          label: DateFormat('yyyy/M/d').format(_startDate!),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _startDate!,
              firstDate: DateTime(2020),
              lastDate: _endDate!,
            );
            if (picked != null) { setState(() => _startDate = picked); _saveDates(); }
          },
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text('〜', style: TextStyle(color: Color(0xFF8888AA), fontSize: 12)),
        ),
        _DateChip(
          label: DateFormat('yyyy/M/d').format(_endDate!),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _endDate!,
              firstDate: _startDate!,
              lastDate: DateTime(2030),
            );
            if (picked != null) { setState(() => _endDate = picked); _saveDates(); }
          },
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _DateChip(
                icon: Icons.height,
                label: _isManualY
                    ? '${_formatTime(_yMinManual!)}〜${_formatTime(_yMaxManual!)}'
                    : '縦軸 自動',
                onTap: _showYRangeDialog,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// "11.25" や "1:02.50" を秒に変換
  double? _parseTime(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    if (t.contains(':')) {
      final parts = t.split(':');
      if (parts.length != 2) return null;
      final m = int.tryParse(parts[0]);
      final sec = double.tryParse(parts[1]);
      if (m == null || sec == null) return null;
      return m * 60 + sec;
    }
    return double.tryParse(t);
  }

  Future<void> _showYRangeDialog() async {
    final minCtrl = TextEditingController(text: _isManualY ? _formatTime(_yMinManual!) : '');
    final maxCtrl = TextEditingController(text: _isManualY ? _formatTime(_yMaxManual!) : '');
    String? error;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('縦軸の範囲', style: TextStyle(fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: maxCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '上限（遅い側）', hintText: '例: 12.00 / 1:05.00'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: minCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '下限（速い側）', hintText: '例: 11.00 / 0:58.00'),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'auto'), child: const Text('自動に戻す')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('キャンセル')),
            TextButton(
              onPressed: () {
                final lo = _parseTime(minCtrl.text);
                final hi = _parseTime(maxCtrl.text);
                if (lo == null || hi == null) {
                  setDialogState(() => error = '上限・下限の両方を入力してください');
                  return;
                }
                if (lo >= hi) {
                  setDialogState(() => error = '下限は上限より小さくしてください');
                  return;
                }
                Navigator.pop(ctx, 'ok');
              },
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (result == 'auto') {
      setState(() { _yMinManual = null; _yMaxManual = null; });
      _saveYRange();
    } else if (result == 'ok') {
      setState(() {
        _yMinManual = _parseTime(minCtrl.text);
        _yMaxManual = _parseTime(maxCtrl.text);
      });
      _saveYRange();
    }
  }

  List<FlSpot> _calcTrendLine(List<FlSpot> spots, double maxX) {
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
    return [FlSpot(x0, m * x0 + b), FlSpot(maxX, m * maxX + b)];
  }

  double _calcYInterval(double range) {
    if (range <= 0.4) return 0.1;
    if (range <= 1.0) return 0.2;
    if (range <= 2.0) return 0.5;
    if (range <= 5.0) return 1.0;
    if (range <= 10.0) return 2.0;
    return 5.0;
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

class _TrendEndLabelPainter extends FlDotPainter {
  final String label;
  final Color color;
  _TrendEndLabelPainter({required this.label, required this.color});

  @override
  void draw(Canvas canvas, FlSpot spot, Offset center) {
    canvas.drawCircle(center, 4, Paint()..color = color..style = PaintingStyle.fill);

    final paragraphBuilder = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: TextAlign.center))
      ..pushStyle(ui.TextStyle(color: color, fontSize: 11, fontWeight: ui.FontWeight.w700))
      ..addText(label);
    final paragraph = paragraphBuilder.build()..layout(const ui.ParagraphConstraints(width: 60));
    canvas.drawParagraph(paragraph, center.translate(-30, -paragraph.height - 6));
  }

  @override
  Size getSize(FlSpot spot) => const Size(60, 24);

  @override
  Color get mainColor => color;

  @override
  FlDotPainter lerp(FlDotPainter a, FlDotPainter b, double t) => b;

  @override
  List<Object?> get props => [label, color];
}

class _DateChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final IconData icon;
  const _DateChip({required this.label, required this.onTap, this.icon = Icons.calendar_today_outlined});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF8888AA))),
          ],
        ),
      ),
    );
  }
}
