import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';
import '../../models/time_record.dart';

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _controller = TextEditingController();
  List<TimeRecord>? _parsed;
  Set<int> _selected = {};
  bool _isImporting = false;
  bool _isParsing = false;
  int _skippedCount = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _parse() async {
    FocusScope.of(context).unfocus();
    setState(() { _isParsing = true; _parsed = null; _selected = {}; _skippedCount = 0; });
    try {
      Set<String> existingKeys = {};
      if (AppStorage.isLocalMode) {
        existingKeys = AppStorage.getRecords().map((r) =>
          '${r.event}|${DateFormat('yyyy-MM-dd').format(r.recordedAt)}|${r.timeSeconds.toStringAsFixed(2)}'
        ).toSet();
      } else {
        final user = supabase.auth.currentUser;
        if (user == null) { if (mounted) context.go('/auth'); return; }
        final data = await supabase
            .from('time_records')
            .select('event, recorded_at, time_seconds')
            .eq('user_id', user.id);
        existingKeys = (data as List).map((r) =>
          '${r['event']}|${r['recorded_at']}|${(r['time_seconds'] as num).toDouble().toStringAsFixed(2)}'
        ).toSet();
      }

      final allParsed = _parseJaaf(_controller.text);
      final newRecords = allParsed.where((r) {
        final key = '${r.event}|${DateFormat('yyyy-MM-dd').format(r.recordedAt)}|${r.timeSeconds.toStringAsFixed(2)}';
        return !existingKeys.contains(key);
      }).toList();

      if (mounted) {
        setState(() {
          _parsed = newRecords;
          _selected = Set.from(Iterable.generate(newRecords.length));
          _skippedCount = allParsed.length - newRecords.length;
        });
      }
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  Future<void> _import() async {
    if (_parsed == null || _selected.isEmpty) return;
    setState(() => _isImporting = true);

    final toImport = [
      for (var i = 0; i < _parsed!.length; i++)
        if (_selected.contains(i)) _parsed![i],
    ];

    try {
      if (AppStorage.isLocalMode) {
        for (final r in toImport) {
          await AppStorage.saveRecord(r);
        }
      } else {
        final user = supabase.auth.currentUser;
        if (user == null) { if (mounted) context.go('/auth'); return; }
        final data = toImport.map((r) => {
          'user_id': user.id,
          'event': r.event,
          'time_seconds': r.timeSeconds,
          'wind_speed': r.windSpeed,
          'lane': r.lane,
          'meet_name': r.meetName,
          'location': r.location,
          'recorded_at': DateFormat('yyyy-MM-dd').format(r.recordedAt),
        }).toList();
        await supabase.from('time_records').insert(data);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${toImport.length}件の記録を取り込みました')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('取り込みに失敗しました: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _parsed != null && _selected.length == _parsed!.length;

    return Scaffold(
      appBar: AppBar(title: const Text('JAAFデータをインポート')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('取り込み方法', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  SizedBox(height: 6),
                  Text(
                    '1. JAAFマイページの選手記録を開く\n'
                    '2. 100m（200m・400m）の記録を全選択してコピー\n'
                    '　　※ 各記録表の左上にある「100m」などの\n'
                    '　　　 種目名も含めてコピーしてください\n'
                    '3. 下のテキストエリアに貼り付け\n'
                    '4.「解析」→「取り込む」',
                    style: TextStyle(fontSize: 12, color: Color(0xFF8888AA), height: 1.6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _controller,
              maxLines: 10,
              decoration: InputDecoration(
                hintText: 'ここに貼り付け...',
                hintStyle: const TextStyle(color: Color(0xFF5A5A6E)),
                filled: true,
                fillColor: Theme.of(context).cardColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _isParsing ? null : _parse,
                child: _isParsing
                    ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('解析する'),
              ),
            ),
            if (_parsed != null) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          '${_parsed!.length}件の新規記録が見つかりました',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        if (_skippedCount > 0)
                          Text(
                            '（$_skippedCount件は重複のためスキップ）',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF8888AA)),
                          ),
                      ],
                    ),
                  ),
                  if (_parsed!.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          if (allSelected) {
                            _selected = {};
                          } else {
                            _selected = Set.from(Iterable.generate(_parsed!.length));
                          }
                        });
                      },
                      child: Text(
                        allSelected ? '全解除' : '全選択',
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary),
                      ),
                    ),
                ],
              ),
              if (_parsed!.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _skippedCount > 0
                        ? 'すべて既存データと重複しています。'
                        : '有効な記録が見つかりませんでした。\n欠場・記録なしの行は除外されます。',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF8888AA)),
                  ),
                )
              else ...[
                const SizedBox(height: 8),
                ...List.generate(_parsed!.length, (i) {
                  return _SelectablePreviewRow(
                    record: _parsed![i],
                    selected: _selected.contains(i),
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selected.add(i);
                        } else {
                          _selected.remove(i);
                        }
                      });
                    },
                  );
                }),
                const SizedBox(height: 16),
                SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: (_isImporting || _selected.isEmpty) ? null : _import,
                      child: _isImporting
                          ? const SizedBox(
                              height: 20, width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                            )
                          : Text('${_selected.length}件を取り込む'),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SelectablePreviewRow extends StatelessWidget {
  final TimeRecord record;
  final bool selected;
  final ValueChanged<bool?> onChanged;
  const _SelectablePreviewRow({required this.record, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!selected),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Checkbox(
              value: selected,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(record.event,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(DateFormat('yyyy/M/d').format(record.recordedAt),
                      style: const TextStyle(fontSize: 11, color: Color(0xFF8888AA))),
                  if (record.meetName != null)
                    Text(record.meetName!, style: const TextStyle(fontSize: 11, color: Color(0xFF666680)),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            Text(record.formattedTime,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
            if (record.windSpeed != null) ...[
              const SizedBox(width: 6),
              Text(record.windLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
            ],
          ],
        ),
      ),
    );
  }
}

List<TimeRecord> _parseJaaf(String text) {
  final lines = text.split('\n');
  final records = <TimeRecord>[];
  final seen = <String>{};
  String? currentEvent;

  for (final rawLine in lines) {
    final line = rawLine.trimRight();
    if (line.trim().isEmpty) continue;

    final t = line.trim();
    if (t == '100m' || t == '200m' || t == '400m') {
      currentEvent = t;
      continue;
    }

    if (t.startsWith('年度') || t.startsWith('試技順')) continue;

    if (currentEvent == null) continue;

    final cols = line.split('\t');
    if (cols.length < 10) continue;

    final timeStr = cols[9].trim();
    if (timeStr.isEmpty) continue;
    final timeSeconds = double.tryParse(timeStr);
    if (timeSeconds == null) continue;

    if (cols.length > 12 && cols[12].trim() == '欠場') continue;

    final dateStr = cols[3].trim();
    final dateParts = dateStr.split('/');
    if (dateParts.length != 3) continue;
    DateTime date;
    try {
      date = DateTime(int.parse(dateParts[0]), int.parse(dateParts[1]), int.parse(dateParts[2]));
    } catch (_) {
      continue;
    }

    double? wind;
    if (cols.length > 10) {
      final windStr = cols[10].trim();
      if (windStr.isNotEmpty) {
        wind = windStr.startsWith('+')
            ? double.tryParse(windStr.substring(1))
            : double.tryParse(windStr);
      }
    }

    int? lane;
    if (currentEvent == '200m' && cols.length > 7) {
      lane = int.tryParse(cols[7].trim());
    }

    final meetName = cols.length > 4 ? cols[4].trim() : null;

    final key = '$currentEvent|$dateStr|$timeStr';
    if (seen.contains(key)) continue;
    seen.add(key);

    final now = DateTime.now();
    records.add(TimeRecord(
      id: '${now.millisecondsSinceEpoch}_${records.length}',
      userId: AppStorage.localUserId,
      event: currentEvent,
      timeSeconds: timeSeconds,
      windSpeed: wind,
      lane: lane,
      meetName: (meetName != null && meetName.isNotEmpty) ? meetName : null,
      recordedAt: date,
      createdAt: now,
      userDisplayName: AppStorage.displayName,
    ));
  }

  return records;
}
