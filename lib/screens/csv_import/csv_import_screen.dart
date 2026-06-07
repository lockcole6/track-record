import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../../core/csv_service.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';
import '../../models/time_record.dart';

class CsvImportScreen extends StatefulWidget {
  const CsvImportScreen({super.key});

  @override
  State<CsvImportScreen> createState() => _CsvImportScreenState();
}

class _CsvImportScreenState extends State<CsvImportScreen> {
  int _step = 0;
  final _pasteController = TextEditingController();
  String? _fileName;
  List<List<String>> _rows = [];
  bool _hasHeader = true;
  Map<int, String> _mapping = {};
  List<TimeRecord?> _previewRecords = [];
  List<String?> _previewErrors = [];
  List<bool> _selected = [];
  Set<int> _duplicateIndices = {};
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _pasteController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) return;
    final text = utf8.decode(file.bytes!, allowMalformed: true);
    _processCsvText(text, fileName: file.name);
  }

  void _processCsvText(String text, {String? fileName}) {
    final rows = CsvService.parseCsvText(text);
    if (rows.isEmpty) return;
    setState(() {
      _rows = rows;
      _fileName = fileName;
      _hasHeader = true;
      _mapping = CsvService.autoDetect(_rows[0]);
      _step = 1;
    });
  }

  List<String> get _headers {
    if (_rows.isEmpty) return [];
    if (_hasHeader) return _rows[0];
    return List.generate(_rows[0].length, (i) => '列 ${i + 1}');
  }

  List<List<String>> get _dataRows => _hasHeader ? _rows.skip(1).toList() : _rows;

  bool get _canProceed =>
      CsvService.requiredFields.every((f) => _mapping.values.contains(f));

  Future<void> _parseAndPreview() async {
    setState(() => _isLoading = true);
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

      final userId = AppStorage.isLocalMode
          ? AppStorage.localUserId
          : (supabase.auth.currentUser?.id ?? '');
      final parsed = <TimeRecord?>[];
      final errors = <String?>[];
      final dupes = <int>{};

      for (var i = 0; i < _dataRows.length; i++) {
        final record = CsvService.rowToRecord(
          _dataRows[i], _mapping, userId, AppStorage.displayName, i,
        );
        parsed.add(record);
        errors.add(record == null ? CsvService.rowError(_dataRows[i], _mapping) : null);
        if (record != null) {
          final key = '${record.event}|${DateFormat('yyyy-MM-dd').format(record.recordedAt)}|${record.timeSeconds.toStringAsFixed(2)}';
          if (existingKeys.contains(key)) dupes.add(i);
        }
      }

      if (mounted) {
        setState(() {
          _previewRecords = parsed;
          _previewErrors = errors;
          _duplicateIndices = dupes;
          _selected = List.generate(
            parsed.length,
            (i) => parsed[i] != null && !dupes.contains(i),
          );
          _step = 2;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('解析エラー: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _import() async {
    final toImport = [
      for (var i = 0; i < _previewRecords.length; i++)
        if (_selected[i] && _previewRecords[i] != null) _previewRecords[i]!,
    ];
    if (toImport.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      if (AppStorage.isLocalMode) {
        for (final r in toImport) { await AppStorage.saveRecord(r); }
      } else {
        final user = supabase.auth.currentUser;
        if (user == null) { if (mounted) context.go('/auth'); return; }
        await supabase.from('time_records').insert(toImport.map((r) => {
          'user_id': user.id,
          'event': r.event,
          'time_seconds': r.timeSeconds,
          'wind_speed': r.windSpeed,
          'lane': r.lane,
          'meet_name': r.meetName,
          'location': r.location,
          'notes': r.notes,
          'recorded_at': DateFormat('yyyy-MM-dd').format(r.recordedAt),
        }).toList());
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['CSVファイルを選択', 'カラム設定', 'プレビュー'];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_step]),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _step == 0
              ? () => Navigator.of(context).pop()
              : () => setState(() => _step--),
        ),
      ),
      body: [_buildStep0(), _buildStep1(), _buildStep2()][_step],
    );
  }

  // ─── Step 0: ファイル選択 / 貼り付け ─────────────────────────────────
  Widget _buildStep0() {
    final hasPaste = _pasteController.text.trim().isNotEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.folder_open_outlined),
              label: Text(_fileName ?? 'CSVファイルを選択'),
              onPressed: _pickFile,
            ),
          ),
          const SizedBox(height: 24),
          const Text('または貼り付け',
              style: TextStyle(fontSize: 12, color: Color(0xFF8888AA))),
          const SizedBox(height: 8),
          TextField(
            controller: _pasteController,
            maxLines: 8,
            decoration: InputDecoration(
              hintText: 'CSV内容をここに貼り付け...',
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
            child: ElevatedButton(
              onPressed: hasPaste ? () => _processCsvText(_pasteController.text) : null,
              child: const Text('次へ'),
            ),
          ),
          const SizedBox(height: 24),
          _buildFormatHint(),
        ],
      ),
    );
  }

  Widget _buildFormatHint() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CSVフォーマットについて',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          SizedBox(height: 6),
          Text(
            'アプリのエクスポートCSVはそのまま読み込めます。\n'
            '必須列: event（100m/200m/400m）・time_seconds（秒）・recorded_at（日付）\n'
            '次の画面で列の割り当てを確認・変更できます。',
            style: TextStyle(
                fontSize: 12, color: Color(0xFF8888AA), height: 1.6),
          ),
        ],
      ),
    );
  }

  // ─── Step 1: カラムマッピング ─────────────────────────────────────────
  Widget _buildStep1() {
    final headers = _headers;
    final sample1 = _dataRows.isNotEmpty ? _dataRows[0] : <String>[];
    final sample2 = _dataRows.length > 1 ? _dataRows[1] : <String>[];

    final missingRequired = CsvService.requiredFields
        .where((f) => !_mapping.values.contains(f))
        .map((f) => CsvService.fieldLabels[f]!)
        .toList();

    final fieldItems = [
      const DropdownMenuItem(
        value: '',
        child: Text('スキップ', style: TextStyle(color: Color(0xFF8888AA))),
      ),
      ...CsvService.fieldLabels.entries.map((e) => DropdownMenuItem(
            value: e.key,
            child: Row(children: [
              Text(e.value),
              if (CsvService.requiredFields.contains(e.key)) ...[
                const SizedBox(width: 4),
                const Text('*',
                    style: TextStyle(
                        color: Colors.redAccent, fontWeight: FontWeight.bold)),
              ],
            ]),
          )),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Switch(
                value: _hasHeader,
                onChanged: (v) => setState(() {
                  _hasHeader = v;
                  _mapping = CsvService.autoDetect(
                    v ? _rows[0] : List.generate(_rows[0].length, (i) => 'col$i'),
                  );
                }),
              ),
              const Text('先頭行をヘッダーとして使用',
                  style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        if (missingRequired.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_outlined,
                      color: Colors.redAccent, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '必須列を割り当ててください: ${missingRequired.join('・')}',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.redAccent),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: headers.length,
            itemBuilder: (context, i) {
              final s1 = i < sample1.length ? sample1[i] : '';
              final s2 = i < sample2.length ? sample2[i] : '';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(headers[i],
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                          if (s1.isNotEmpty)
                            Text(s1,
                                style: const TextStyle(
                                    fontSize: 11, color: Color(0xFF8888AA)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          if (s2.isNotEmpty)
                            Text(s2,
                                style: const TextStyle(
                                    fontSize: 11, color: Color(0xFF666680)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        initialValue: _mapping[i] ?? '',
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor:
                              Theme.of(context).scaffoldBackgroundColor,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: fieldItems,
                        onChanged: (val) => setState(() {
                          if (val == null || val.isEmpty) {
                            _mapping.remove(i);
                          } else {
                            _mapping.removeWhere((k, v) => v == val && k != i);
                            _mapping[i] = val;
                          }
                        }),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: (_canProceed && !_isLoading) ? _parseAndPreview : null,
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.black),
                      )
                    : const Text('解析する'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Step 2: プレビュー & インポート ───────────────────────────────────
  Widget _buildStep2() {
    final selectedCount = _selected.where((s) => s).length;
    final errorCount = _previewRecords.where((r) => r == null).length;
    final newCount = _previewRecords.length - errorCount - _duplicateIndices.length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              _chip('新規 $newCount件', Colors.green),
              if (_duplicateIndices.isNotEmpty) ...[
                const SizedBox(width: 6),
                _chip('重複 ${_duplicateIndices.length}件', Colors.orange),
              ],
              if (errorCount > 0) ...[
                const SizedBox(width: 6),
                _chip('エラー $errorCount件', Colors.redAccent),
              ],
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _selected = List.generate(
                  _previewRecords.length,
                  (i) => _previewRecords[i] != null && !_duplicateIndices.contains(i),
                )),
                child: const Text('リセット', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            itemCount: _previewRecords.length,
            itemBuilder: (context, i) => _buildPreviewRow(i),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: (selectedCount > 0 && !_isLoading) ? _import : null,
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.black),
                      )
                    : Text('$selectedCount件をインポート'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewRow(int i) {
    final record = _previewRecords[i];
    final isDup = _duplicateIndices.contains(i);
    final isError = record == null;

    return Opacity(
      opacity: isError ? 0.4 : 1.0,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Checkbox(
              value: !isError && _selected[i],
              onChanged: isError ? null : (v) => setState(() => _selected[i] = v!),
            ),
            if (!isError) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(record.event,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(DateFormat('yyyy/M/d').format(record.recordedAt),
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFF8888AA))),
                    if (record.meetName != null)
                      Text(record.meetName!,
                          style: const TextStyle(
                              fontSize: 11, color: Color(0xFF666680)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Text(record.formattedTime,
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace')),
              if (isDup) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text('重複',
                      style: TextStyle(
                          fontSize: 9,
                          color: Colors.orange,
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ] else ...[
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_previewErrors[i] != null)
                      Text(
                        _previewErrors[i]!,
                        style: const TextStyle(
                            fontSize: 11,
                            color: Colors.redAccent,
                            fontWeight: FontWeight.w600),
                      ),
                    Text(
                      _dataRows[i].take(5).join(' | '),
                      style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF8888AA),
                          fontFamily: 'monospace'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 12, color: color, fontWeight: FontWeight.w700)),
    );
  }
}
