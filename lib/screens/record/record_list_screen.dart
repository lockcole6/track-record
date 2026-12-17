import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/csv_service.dart';
import '../../core/file_export.dart';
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

  Set<String> _excludedIds = {};
  bool _useWindAdjusted = false;
  bool _showTrend = true;
  bool _sortNewest = true;

  List<TimeRecord> get _chartRecords {
    return _records
        .where((r) => !_excludedIds.contains(r.id))
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
  }

  void _loadChartSettings() {
    final s = AppStorage.getChartSettings(_selectedEvent);
    setState(() {
      _useWindAdjusted = s['wind'] == true;
      _showTrend = s['trend'] != false;
      _excludedIds = Set<String>.from((s['excluded'] as List? ?? []));
    });
  }

  Future<void> _saveChartSettings() async {
    await AppStorage.patchChartSettings(_selectedEvent, {
      'wind': _useWindAdjusted,
      'trend': _showTrend,
      'excluded': _excludedIds.toList(),
    });
  }

  TimeRecord? get _bestRecord {
    return TimeRecord.bestOf(_records);
  }

  Future<void> _exportCsv({required bool eventOnly}) async {
    try {
      List<TimeRecord> records;
      if (AppStorage.isLocalMode) {
        records = AppStorage.getRecords();
        if (eventOnly) records = records.where((r) => r.event == _selectedEvent).toList();
      } else {
        final user = supabase.auth.currentUser;
        if (user == null) { if (mounted) context.go('/auth'); return; }
        var query = supabase.from('time_records').select().eq('user_id', user.id);
        if (eventOnly) query = query.eq('event', _selectedEvent);
        final data = await query.order('recorded_at', ascending: false);
        records = (data as List).map((e) => TimeRecord.fromJson(e)).toList();
      }
      if (records.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('エクスポートする記録がありません')),
          );
        }
        return;
      }
      final date = DateFormat('yyyyMMdd').format(DateTime.now());
      final suffix = eventOnly ? '_$_selectedEvent' : '';
      final filename = 'track_record${suffix}_$date.csv';
      if (kIsWeb && mounted) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('CSVをダウンロード'),
            content: Text('${records.length}件の記録を\n$filename としてダウンロードします。'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ダウンロード')),
            ],
          ),
        );
        if (confirmed != true) return;
      }
      final csv = CsvService.exportToCsv(records);
      await saveCsvFile(csv, filename);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('エクスポートに失敗しました: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _loadChartSettings();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    if (AppStorage.isLocalMode) {
      final all = AppStorage.getRecords()
          .where((r) => r.event == _selectedEvent)
          .toList()
        ..sort((a, b) => _sortNewest
            ? b.recordedAt.compareTo(a.recordedAt)
            : a.recordedAt.compareTo(b.recordedAt));
      setState(() {
        _records = all;
        _isLoading = false;
      });
      return;
    }
    final user = supabase.auth.currentUser;
    if (user == null) { if (mounted) context.go('/auth'); return; }
    try {
      final data = await supabase
          .from('time_records')
          .select()
          .eq('user_id', user.id)
          .eq('event', _selectedEvent)
          .order('recorded_at', ascending: !_sortNewest);
      if (mounted) setState(() {
        _records = (data as List).map((e) => TimeRecord.fromJson(e)).toList();
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('データの取得に失敗しました。電波の良いところで再度お試しください。'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onEventChanged(String event) {
    setState(() {
      _selectedEvent = event;
      if (event == '400m') _useWindAdjusted = false;
    });
    _loadChartSettings();
    _loadRecords();
  }

  void _toggleExclude(String id) {
    setState(() {
      if (_excludedIds.contains(id)) {
        _excludedIds.remove(id);
      } else {
        _excludedIds.add(id);
      }
    });
    _saveChartSettings();
  }

  @override
  Widget build(BuildContext context) {
    final best = _bestRecord;

    return Scaffold(
      appBar: AppBar(
        title: const Text('記録一覧'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (val) {
              if (val == 'export_current') _exportCsv(eventOnly: true);
              if (val == 'export_all') _exportCsv(eventOnly: false);
              if (val == 'import') context.push('/csv-import').then((_) => _loadRecords());
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'export_current',
                child: Row(children: [
                  const Icon(Icons.download_outlined, size: 18),
                  const SizedBox(width: 10),
                  Text('$_selectedEvent をCSVエクスポート'),
                ]),
              ),
              const PopupMenuItem(
                value: 'export_all',
                child: Row(children: [
                  Icon(Icons.download_outlined, size: 18),
                  SizedBox(width: 10),
                  Text('CSVをエクスポート'),
                ]),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'import',
                child: Row(children: [
                  Icon(Icons.upload_file_outlined, size: 18),
                  SizedBox(width: 10),
                  Text('CSVをインポート'),
                ]),
              ),
            ],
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
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                                  child: Row(
                                    children: [
                                      const Text('記録一覧', style: TextStyle(fontSize: 12, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
                                      const Spacer(),
                                      GestureDetector(
                                        onTap: () {
                                          setState(() => _sortNewest = !_sortNewest);
                                          _loadRecords();
                                        },
                                        child: Row(
                                          children: [
                                            Icon(
                                              _sortNewest ? Icons.arrow_downward : Icons.arrow_upward,
                                              size: 13,
                                              color: Theme.of(context).colorScheme.primary,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              _sortNewest ? '新しい順' : '古い順',
                                              style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('タイム推移',
                  style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
              const Spacer(),
              Row(
                children: [
                  Container(width: 16, height: 2, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 4),
                  const Text('実測', style: TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
                  if (_showTrend) ...[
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
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _plotToggle(label: '実測', active: !_useWindAdjusted, onTap: () {
                setState(() => _useWindAdjusted = false);
                _saveChartSettings();
              }),
              if (_selectedEvent != '400m') ...[
                const SizedBox(width: 6),
                _plotToggle(label: '無風換算', active: _useWindAdjusted, onTap: () {
                  setState(() => _useWindAdjusted = true);
                  _saveChartSettings();
                }),
              ],
              const SizedBox(width: 6),
              _trendToggle(),
              const Spacer(),
              if (_excludedIds.isNotEmpty)
                GestureDetector(
                  onTap: () { setState(() => _excludedIds.clear()); _saveChartSettings(); },
                  child: Text('除外をリセット',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TimeChart(
            key: ValueKey(_selectedEvent),
            records: _chartRecords,
            useWindAdjusted: _useWindAdjusted,
            showTrend: _showTrend,
            eventKey: _selectedEvent,
          ),
        ],
      ),
    );
  }

  Widget _buildBestBanner(TimeRecord best) {
    const bestColor = Color(0xFFFFD700);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: bestColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: bestColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.emoji_events, size: 18, color: bestColor),
          const SizedBox(width: 8),
          const Text('自己ベスト',
              style: TextStyle(fontSize: 12, color: bestColor, fontWeight: FontWeight.w600)),
          const Spacer(),
          Text(best.formattedTime,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: bestColor,
                  fontFamily: 'monospace')),
        ],
      ),
    );
  }

  Widget _trendToggle() {
    final secondary = Theme.of(context).colorScheme.secondary;
    return GestureDetector(
      onTap: () {
        setState(() => _showTrend = !_showTrend);
        _saveChartSettings();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _showTrend ? secondary.withValues(alpha: 0.7) : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _showTrend ? Icons.check_box : Icons.check_box_outline_blank,
              size: 13,
              color: _showTrend ? secondary : const Color(0xFF8888AA),
            ),
            const SizedBox(width: 4),
            Text('近似線',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _showTrend ? secondary : const Color(0xFF8888AA),
                )),
          ],
        ),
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
    const bestColor = Color(0xFFFFD700);

    return Opacity(
      opacity: isExcluded ? 0.45 : 1.0,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: isBest && !isExcluded
              ? bestColor.withValues(alpha: 0.08)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
          border: isBest && !isExcluded
              ? Border.all(color: bestColor.withValues(alpha: 0.35))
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
                                  const Padding(
                                    padding: EdgeInsets.only(right: 4),
                                    child: Icon(Icons.star, size: 12, color: bestColor),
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
