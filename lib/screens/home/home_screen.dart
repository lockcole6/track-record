import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';
import '../../core/sync_service.dart';
import '../../models/time_record.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<TimeRecord> _records = [];
  bool _isLoading = true;
  bool _hasError = false;
  bool _isSyncing = false;
  int _pendingCount = 0;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() { _hasError = false; });
    if (AppStorage.isLocalMode) {
      final all = AppStorage.getRecords()
        ..sort((a, b) {
        final d = b.recordedAt.compareTo(a.recordedAt);
        return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
      });
      setState(() { _records = all; _isLoading = false; });
      return;
    }
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) context.go('/auth');
      return;
    }

    // キャッシュを即表示（初回のみスピナー）
    final cached = AppStorage.getCachedSupabaseRecords()
      ..sort((a, b) {
        final d = b.recordedAt.compareTo(a.recordedAt);
        return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
      });
    if (mounted) setState(() { _records = cached; _isLoading = cached.isEmpty; _isSyncing = true; });

    // バックグラウンドで同期
    try {
      await SyncService.syncPending(user.id);
      final remaining = AppStorage.getPendingRecords().length;
      if (mounted) setState(() => _pendingCount = remaining);

      final fresh = await SyncService.fetchAndCache(user.id);
      fresh.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
      if (mounted) setState(() => _records = fresh);
    } catch (_) {
      final remaining = AppStorage.getPendingRecords().length;
      if (mounted) {
        setState(() => _pendingCount = remaining);
        if (cached.isEmpty) setState(() => _hasError = true);
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  // 風速2.0超は除外して全体自己ベストを取得
  Map<String, TimeRecord?> _bestTimes() {
    const events = ['100m', '200m', '400m'];
    return {
      for (final e in events)
        e: _records.where((r) => r.event == e && (r.windSpeed == null || r.windSpeed! <= 2.0)).isEmpty
            ? null
            : _records.where((r) => r.event == e && (r.windSpeed == null || r.windSpeed! <= 2.0))
                .reduce((a, b) => a.timeSeconds < b.timeSeconds ? a : b),
    };
  }

  // 年毎の自己ベスト（風速2.0超を除外）
  List<MapEntry<int, Map<String, TimeRecord?>>> _yearlyBests() {
    final map = <int, Map<String, TimeRecord?>>{};
    for (final r in _records) {
      if (r.windSpeed != null && r.windSpeed! > 2.0) continue;
      final year = r.recordedAt.year;
      map.putIfAbsent(year, () => {'100m': null, '200m': null, '400m': null});
      final current = map[year]![r.event];
      if (current == null || r.timeSeconds < current.timeSeconds) {
        map[year]![r.event] = r;
      }
    }
    final sorted = map.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    return sorted;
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
          if (_isSyncing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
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
                    if (_pendingCount > 0) _buildPendingBanner(),
                    _buildBestTimesSection(bests),
                    const SizedBox(height: 24),
                    _buildYearlyBests(),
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

  Widget _buildPendingBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_upload_outlined, size: 16, color: Colors.orange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '同期待ち: $_pendingCount件。電波の良い場所で自動的に送信されます。',
              style: const TextStyle(fontSize: 12, color: Colors.orange),
            ),
          ),
        ],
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
                      best?.formattedTime ?? '--:--.--',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      best?.windSpeed != null ? best!.windLabel : '-',
                      style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      best != null ? DateFormat('yyyy/M/d').format(best.recordedAt) : '-',
                      style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA)),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildYearlyBests() {
    final yearly = _yearlyBests();
    if (yearly.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('年別自己ベスト', style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              // ヘッダー
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const SizedBox(width: 44),
                    ...['100m', '200m', '400m'].map((e) => Expanded(
                      child: Text(e, textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
                    )),
                  ],
                ),
              ),
              const Divider(height: 1),
              ...yearly.asMap().entries.map((entry) {
                final year = entry.value.key;
                final bests = entry.value.value;
                final isLast = entry.key == yearly.length - 1;
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 44,
                            child: Text('$year', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                          ...['100m', '200m', '400m'].map((e) {
                            final r = bests[e];
                            final wind = (e != '400m' && r?.windSpeed != null)
                                ? '(${r!.windSpeed! >= 0 ? '+' : ''}${r.windSpeed!.toStringAsFixed(1)})'
                                : null;
                            return Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    r?.formattedTime ?? '-',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                                  ),
                                  if (wind != null)
                                    Text(wind, textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    if (!isLast) const Divider(height: 1, indent: 16),
                  ],
                );
              }),
            ],
          ),
        ),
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
              child: Text('まだ記録がありません\n右下のボタンから追加してください',
                  textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF8888AA))),
            ),
          )
        else if (_hasError && _records.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('データの取得に失敗しました\n下に引いて再読み込み',
                  textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF8888AA))),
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
            child: Text(DateFormat('M/d').format(record.recordedAt),
                style: const TextStyle(color: Color(0xFF8888AA), fontSize: 12)),
          ),
          Text(record.formattedTime,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
          if (record.windSpeed != null) ...[
            const SizedBox(width: 8),
            Text(record.windLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
          ],
        ],
      ),
    );
  }
}
