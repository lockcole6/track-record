import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';
import '../../models/time_record.dart';
import '../../widgets/time_chart.dart';

class RecordListScreen extends StatefulWidget {
  const RecordListScreen({super.key});

  @override
  State<RecordListScreen> createState() => _RecordListScreenState();
}

class _RecordListScreenState extends State<RecordListScreen> {
  List<TimeRecord> _records = [];
  bool _isLoading = true;
  String _selectedEvent = '100m';

  final Set<String> _excludedIds = {};
  DateTimeRange? _dateRange;
  bool _useWindAdjusted = false;

  List<TimeRecord> get _chartRecords {
    var list = _records.where((r) => !_excludedIds.contains(r.id));
    if (_dateRange != null) {
      list = list.where((r) =>
          !r.recordedAt.isBefore(_dateRange!.start) &&
          !r.recordedAt.isAfter(_dateRange!.end));
    }
    return list.toList()..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
  }

  TimeRecord? get _bestRecord {
    final valid = _records.where((r) => r.windSpeed == null || r.windSpeed! <= 2.0).toList();
    if (valid.isEmpty) return null;
    return valid.reduce((a, b) => a.timeSeconds < b.timeSeconds ? a : b);
  }

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    if (AppStorage.isLocalMode) {
      final all = AppStorage.getRecords()
          .where((r) => r.event == _selectedEvent)
          .toList()
        ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
      setState(() {
        _records = all;
        _isLoading = false;
      });
      return;
    }
    try {
      final data = await supabase
          .from('time_records')
          .select()
          .eq('user_id', supabase.auth.currentUser!.id)
          .eq('event', _selectedEvent)
          .order('recorded_at', ascending: false);
      setState(() {
        _records = (data as List).map((e) => TimeRecord.fromJson(e)).toList();
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onEventChanged(String event) {
    setState(() {
      _selectedEvent = event;
      _excludedIds.clear();
      _dateRange = null;
    });
    _loadRecords();
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final first = _records.isEmpty ? now.subtract(const Duration(days: 365)) : _records.last.recordedAt;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: now,
      initialDateRange: _dateRange,
      builder: (ctx, child) => Theme(data: Theme.of(ctx), child: child!),
    );
    if (picked != null) setState(() => _dateRange = picked);
  }

  void _toggleExclude(String id) {
    setState(() {
      if (_excludedIds.contains(id)) {
        _excludedIds.remove(id);
      } else {
        _excludedIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final best = _bestRecord;

    return Scaffold(
      appBar: AppBar(
        title: const Text('記録一覧'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => context.push('/record/new').then((_) => _loadRecords()),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildEventTabs(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadRecords,
                    child: _records.isEmpty
                        ? const Center(
                            child: Text('この種目の記録はまだありません',
                                style: TextStyle(color: Color(0xFF8888AA))),
                          )
                        : CustomScrollView(
                            slivers: [
                              SliverToBoxAdapter(child: _buildChartSection()),
                              if (best != null)
                                SliverToBoxAdapter(child: _buildBestBanner(best)),
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                sliver: SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final r = _records[index];
                                      return _RecordRow(
                                        record: r,
                                        isBest: r.id == best?.id,
                                        isExcluded: _excludedIds.contains(r.id),
                                        onToggleExclude: () => _toggleExclude(r.id),
                                        onTap: () => context
                                            .push('/record/edit/${r.id}')
                                            .then((_) => _loadRecords()),
                                      );
                                    },
                                    childCount: _records.length,
                                  ),
                                ),
                              ),
                              const SliverToBoxAdapter(child: SizedBox(height: 80)),
                            ],
                          ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/record/new').then((_) => _loadRecords()),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.black,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildEventTabs() {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: ['100m', '200m', '400m'].map((event) {
          final selected = event == _selectedEvent;
          return Expanded(
            child: GestureDetector(
              onTap: () => _onEventChanged(event),
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    event,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.black : const Color(0xFF8888AA),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildChartSection() {
    final excluded = _excludedIds.length;
    final total = _records.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('タイム推移',
                  style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
              if (excluded > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF5A5A6E).withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('$excluded/$total 除外', style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
                ),
              ],
              const Spacer(),
              Row(
                children: [
                  Container(width: 16, height: 2, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 4),
                  const Text('実測', style: TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 16,
                    child: CustomPaint(
                      painter: _DashedLinePainter(color: Theme.of(context).colorScheme.secondary),
                      size: const Size(16, 2),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text('近似', style: TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _plotToggle(label: '実測', active: !_useWindAdjusted, onTap: () => setState(() => _useWindAdjusted = false)),
              const SizedBox(width: 6),
              _plotToggle(label: '無風換算', active: _useWindAdjusted, onTap: () => setState(() => _useWindAdjusted = true)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              GestureDetector(
                onTap: _pickDateRange,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _dateRange != null
                        ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)
                        : Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: _dateRange != null
                        ? Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4))
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.date_range,
                          size: 13,
                          color: _dateRange != null
                              ? Theme.of(context).colorScheme.primary
                              : const Color(0xFF8888AA)),
                      const SizedBox(width: 4),
                      Text(
                        _dateRange != null
                            ? '${DateFormat('M/d').format(_dateRange!.start)} ～ ${DateFormat('M/d').format(_dateRange!.end)}'
                            : '全期間',
                        style: TextStyle(
                          fontSize: 11,
                          color: _dateRange != null
                              ? Theme.of(context).colorScheme.primary
                              : const Color(0xFF8888AA),
                          fontWeight: _dateRange != null ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_dateRange != null) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => setState(() => _dateRange = null),
                  child: const Icon(Icons.close, size: 16, color: Color(0xFF8888AA)),
                ),
              ],
              const Spacer(),
              if (_excludedIds.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() => _excludedIds.clear()),
                  child: Text('除外をリセット',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TimeChart(records: _chartRecords, useWindAdjusted: _useWindAdjusted),
        ],
      ),
    );
  }

  Widget _buildBestBanner(TimeRecord best) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.emoji_events, size: 18, color: Theme.of(context).colorScheme.secondary),
          const SizedBox(width: 8),
          Text('自己ベスト',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary, fontWeight: FontWeight.w600)),
          const Spacer(),
          Text(best.formattedTime,
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.secondary,
                  fontFamily: 'monospace')),
        ],
      ),
    );
  }

  Widget _plotToggle({required String label, required bool active, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Theme.of(context).colorScheme.primary : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: active ? Colors.black : const Color(0xFF8888AA),
            )),
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  final TimeRecord record;
  final bool isBest;
  final bool isExcluded;
  final VoidCallback onToggleExclude;
  final VoidCallback onTap;

  const _RecordRow({
    required this.record,
    required this.isBest,
    required this.isExcluded,
    required this.onToggleExclude,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;

    return Opacity(
      opacity: isExcluded ? 0.45 : 1.0,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: isBest && !isExcluded
              ? secondary.withValues(alpha: 0.1)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
          border: isBest && !isExcluded
              ? Border.all(color: secondary.withValues(alpha: 0.4))
              : null,
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: onToggleExclude,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isExcluded ? Colors.transparent : accent,
                    border: Border.all(
                      color: isExcluded ? const Color(0xFF5A5A6E) : accent,
                      width: 2,
                    ),
                  ),
                  child: isExcluded ? null : const Icon(Icons.check, size: 12, color: Colors.black),
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: onTap,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (isBest && !isExcluded)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: Icon(Icons.star, size: 12, color: secondary),
                                  ),
                                Text(
                                  DateFormat('yyyy年M月d日').format(record.recordedAt),
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF8888AA)),
                                ),
                              ],
                            ),
                            if (record.meetName != null)
                              Text(record.meetName!, style: const TextStyle(fontSize: 11, color: Color(0xFF666680))),
                            if (record.location != null)
                              Text(record.location!, style: const TextStyle(fontSize: 11, color: Color(0xFF666680))),
                            if (record.windSpeed != null)
                              Row(
                                children: [
                                  const Text('無風換算: ', style: TextStyle(fontSize: 11, color: Color(0xFF8888AA))),
                                  Text(
                                    record.formattedWindAdjusted,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: record.windAdjustedSeconds != null ? accent : const Color(0xFF5A5A6E),
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(record.formattedTime,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                          if (record.windSpeed != null)
                            Text(record.windLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
                        ],
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, color: Color(0xFF5A5A6E), size: 16),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final Color color;
  const _DashedLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    const dashWidth = 4.0;
    const dashSpace = 3.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(x + dashWidth, size.height / 2), paint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(_DashedLinePainter oldDelegate) => oldDelegate.color != color;
}
