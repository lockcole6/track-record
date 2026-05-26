import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';
import '../../models/time_record.dart';
import '../../widgets/time_chart.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<TimeRecord> _records = [];
  bool _isLoading = true;
  String _selectedEvent = '100m';

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    if (AppStorage.isLocalMode) {
      final all = AppStorage.getRecords()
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
          .order('recorded_at', ascending: false)
          .limit(50);
      setState(() {
        _records = (data as List).map((e) => TimeRecord.fromJson(e)).toList();
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Map<String, TimeRecord?> _bestTimes() {
    final events = ['100m', '200m', '400m'];
    return {
      for (final e in events)
        e: _records.where((r) => r.event == e && (r.windSpeed == null || r.windSpeed! <= 2.0)).isEmpty
            ? null
            : _records.where((r) => r.event == e && (r.windSpeed == null || r.windSpeed! <= 2.0)).reduce(
                (a, b) => a.timeSeconds < b.timeSeconds ? a : b,
              ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final bests = _bestTimes();
    final initial = AppStorage.isLocalMode
        ? AppStorage.displayName[0].toUpperCase()
        : (supabase.auth.currentUser?.email?[0].toUpperCase() ?? 'U');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('TRACK RECORD', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            Text(
              DateFormat('yyyy年M月d日').format(DateTime.now()),
              style: const TextStyle(fontSize: 11, color: Color(0xFF8888AA), fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
              child: Text(
                initial,
                style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadRecords,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBestTimesSection(bests),
                    const SizedBox(height: 24),
                    _buildChartSection(),
                    const SizedBox(height: 24),
                    _buildRecentRecords(),
                  ],
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/record/new').then((_) => _loadRecords()),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add),
        label: const Text('記録を追加', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildBestTimesSection(Map<String, TimeRecord?> bests) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('自己ベスト', style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
        const SizedBox(height: 12),
        Row(
          children: ['100m', '200m', '400m'].map((event) {
            final best = bests[event];
            return Expanded(
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(
                      best?.formattedTime ?? '--.--.--',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                    ),
                    if (best?.windSpeed != null)
                      Text(best!.windLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildChartSection() {
    final chartRecords = _records.where((r) => r.event == _selectedEvent).toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('タイム推移', style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
            const Spacer(),
            ...['100m', '200m', '400m'].map((e) => GestureDetector(
              onTap: () => setState(() => _selectedEvent = e),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                margin: const EdgeInsets.only(left: 6),
                decoration: BoxDecoration(
                  color: _selectedEvent == e
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  e,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _selectedEvent == e ? Colors.black : const Color(0xFF8888AA),
                  ),
                ),
              ),
            )),
          ],
        ),
        const SizedBox(height: 12),
        TimeChart(key: ValueKey(_selectedEvent), records: chartRecords),
      ],
    );
  }

  Widget _buildRecentRecords() {
    final recent = _records.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('最近の記録', style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
            const Spacer(),
            TextButton(
              onPressed: () => context.go('/records'),
              child: Text('すべて見る', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (recent.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('まだ記録がありません\n右下のボタンから追加してください', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF8888AA))),
            ),
          )
        else
          ...recent.map((r) => _RecordTile(record: r)),
      ],
    );
  }
}

class _RecordTile extends StatelessWidget {
  final TimeRecord record;
  const _RecordTile({required this.record});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              record.event,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(DateFormat('M/d').format(record.recordedAt), style: const TextStyle(color: Color(0xFF8888AA), fontSize: 12)),
          ),
          Text(record.formattedTime, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
          if (record.windSpeed != null) ...[
            const SizedBox(width: 8),
            Text(record.windLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
          ],
        ],
      ),
    );
  }
}
