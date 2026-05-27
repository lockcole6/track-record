import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';
import '../../core/sync_service.dart';
import '../../models/time_record.dart';

class RecordFormScreen extends StatefulWidget {
  final String? recordId;
  const RecordFormScreen({super.key, this.recordId});

  @override
  State<RecordFormScreen> createState() => _RecordFormScreenState();
}

class _RecordFormScreenState extends State<RecordFormScreen> {
  final _formKey = GlobalKey<FormState>();
  String _selectedEvent = '100m';
  DateTime _selectedDate = DateTime.now();
  final _timeController = TextEditingController();
  final _windController = TextEditingController();
  final _meetNameController = TextEditingController();
  final _locationController = TextEditingController();
  final _notesController = TextEditingController();
  bool _isLoading = false;
  bool _isEditing = false;
  DateTime? _createdAt;

  final _events = ['100m', '200m', '400m'];
  int _lane = 4;

  @override
  void initState() {
    super.initState();
    if (widget.recordId != null) {
      _isEditing = true;
      _loadRecord();
    }
  }

  @override
  void dispose() {
    _timeController.dispose();
    _windController.dispose();
    _meetNameController.dispose();
    _locationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadRecord() async {
    setState(() => _isLoading = true);
    if (AppStorage.isLocalMode) {
      final record = AppStorage.getRecord(widget.recordId!);
      if (record != null) {
        setState(() {
          _selectedEvent = record.event;
          _selectedDate = record.recordedAt;
          _timeController.text = _secondsToInput(record.timeSeconds);
          if (record.windSpeed != null) _windController.text = record.windSpeed.toString();
          if (record.lane != null) _lane = record.lane!;
          if (record.meetName != null) _meetNameController.text = record.meetName!;
          if (record.location != null) _locationController.text = record.location!;
          if (record.notes != null) _notesController.text = record.notes!;
          _createdAt = record.createdAt;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
      return;
    }
    try {
      final data = await supabase
          .from('time_records')
          .select()
          .eq('id', widget.recordId!)
          .single();
      setState(() {
        _selectedEvent = data['event'] as String;
        _selectedDate = DateTime.parse(data['recorded_at'] as String);
        _timeController.text = _secondsToInput(data['time_seconds'] as double);
        if (data['wind_speed'] != null) {
          _windController.text = (data['wind_speed'] as double).toString();
        }
        if (data['lane'] != null) _lane = data['lane'] as int;
        if (data['meet_name'] != null) _meetNameController.text = data['meet_name'] as String;
        _locationController.text = data['location'] as String? ?? '';
        _notesController.text = data['notes'] as String? ?? '';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _secondsToInput(double seconds) {
    final mins = (seconds / 60).floor();
    if (mins > 0) {
      final rem = seconds - mins * 60;
      return '$mins:${rem.toStringAsFixed(2).padLeft(5, '0')}';
    }
    return seconds.toStringAsFixed(2);
  }

  double? _parseTime(String input) {
    final trimmed = input.trim();
    if (trimmed.contains(':')) {
      final parts = trimmed.split(':');
      if (parts.length != 2) return null;
      final mins = double.tryParse(parts[0]);
      final secs = double.tryParse(parts[1]);
      if (mins == null || secs == null) return null;
      return mins * 60 + secs;
    }
    return double.tryParse(trimmed);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(colorScheme: Theme.of(context).colorScheme),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final timeSeconds = _parseTime(_timeController.text);
    if (timeSeconds == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('タイムの形式が正しくありません（例: 10.85 または 1:05.23）')),
      );
      return;
    }

    if (AppStorage.isLocalMode) {
      final now = DateTime.now();
      final record = TimeRecord(
        id: _isEditing ? widget.recordId! : now.millisecondsSinceEpoch.toString(),
        userId: AppStorage.localUserId,
        event: _selectedEvent,
        timeSeconds: timeSeconds,
        windSpeed: _windController.text.isNotEmpty ? double.tryParse(_windController.text) : null,
        lane: _selectedEvent == '200m' ? _lane : null,
        meetName: _meetNameController.text.isNotEmpty ? _meetNameController.text.trim() : null,
        location: _locationController.text.isNotEmpty ? _locationController.text.trim() : null,
        notes: _notesController.text.isNotEmpty ? _notesController.text.trim() : null,
        recordedAt: _selectedDate,
        createdAt: _createdAt ?? now,
        userDisplayName: AppStorage.displayName,
      );
      await AppStorage.saveRecord(record);
      if (mounted) Navigator.of(context).pop(true);
      return;
    }

    final user = supabase.auth.currentUser;
    if (user == null) { if (mounted) context.go('/auth'); return; }

    final now = DateTime.now();
    final record = TimeRecord(
      id: _isEditing ? widget.recordId! : now.millisecondsSinceEpoch.toString(),
      userId: user.id,
      event: _selectedEvent,
      timeSeconds: timeSeconds,
      windSpeed: _windController.text.isNotEmpty ? double.tryParse(_windController.text) : null,
      lane: _selectedEvent == '200m' ? _lane : null,
      meetName: _meetNameController.text.isNotEmpty ? _meetNameController.text.trim() : null,
      location: _locationController.text.isNotEmpty ? _locationController.text.trim() : null,
      notes: _notesController.text.isNotEmpty ? _notesController.text.trim() : null,
      recordedAt: _selectedDate,
      createdAt: _createdAt ?? now,
      userDisplayName: AppStorage.displayName,
    );

    setState(() => _isLoading = true);
    try {
      if (_isEditing) {
        await supabase.from('time_records').update(SyncService.toSupabaseMap(record, user.id))
            .eq('id', record.id)
            .eq('user_id', user.id);
        await AppStorage.addCachedRecord(record);
      } else {
        // まずキャッシュと pending に保存（オフラインでも即反映）
        await AppStorage.addCachedRecord(record);
        await AppStorage.addPendingRecord(record);
        // オンラインなら即 sync
        try {
          await SyncService.syncPending(user.id);
        } catch (_) {}
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存に失敗しました: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '記録を編集' : '記録を追加'),
        actions: [
          if (_isEditing)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              onPressed: _confirmDelete,
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionLabel('種目'),
                    const SizedBox(height: 10),
                    Row(
                      children: _events.map((event) {
                        final selected = event == _selectedEvent;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedEvent = event),
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).cardColor,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  event,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: selected ? Colors.black : Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                    _sectionLabel('タイム'),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _timeController,
                      decoration: InputDecoration(
                        labelText: _selectedEvent == '400m' ? '例: 52.35 または 1:05.23' : '例: 10.85',
                        suffixText: '秒',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: GoogleFonts.robotoMono(fontSize: 24, fontWeight: FontWeight.w800),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'タイムを入力してください';
                        if (_parseTime(v) == null) return '形式が正しくありません';
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    _sectionLabel('日付'),
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: _pickDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today, size: 18, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 12),
                            Text(
                              DateFormat('yyyy年M月d日').format(_selectedDate),
                              style: const TextStyle(fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _sectionLabel('風速（任意）'),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _windController,
                      decoration: const InputDecoration(
                        labelText: '例: +1.5 または -0.8',
                        suffixText: 'm/s',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    ),
                    if (_selectedEvent == '200m') ...[
                      const SizedBox(height: 20),
                      _sectionLabel('レーン（空欄時は4レーン）'),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 44,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: 8,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (ctx, i) {
                            final n = i + 1;
                            final selected = _lane == n;
                            return GestureDetector(
                              onTap: () => setState(() => _lane = n),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                width: 44,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).cardColor,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: Text(
                                    '$n',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                      color: selected ? Colors.black : const Color(0xFF8888AA),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    _sectionLabel('大会名（任意）'),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _meetNameController,
                      decoration: const InputDecoration(labelText: '例: 第31回相模原ナイタースプリント記録会'),
                    ),
                    const SizedBox(height: 20),
                    _sectionLabel('場所（任意）'),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _locationController,
                      decoration: const InputDecoration(labelText: '例: 国立競技場'),
                    ),
                    const SizedBox(height: 20),
                    _sectionLabel('メモ（任意）'),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _notesController,
                      decoration: const InputDecoration(labelText: 'その日の状況など'),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 32),
                    ElevatedButton(
                      onPressed: _isLoading ? null : _save,
                      child: Text(_isEditing ? '更新する' : '記録する'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 12, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1),
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C28),
        title: const Text('記録を削除'),
        content: const Text('この記録を削除しますか？この操作は取り消せません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('削除', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      if (AppStorage.isLocalMode) {
        await AppStorage.deleteRecord(widget.recordId!);
      } else {
        final deleteUser = supabase.auth.currentUser;
        if (deleteUser == null) { if (mounted) context.go('/auth'); return; }
        await supabase.from('time_records').delete()
            .eq('id', widget.recordId!)
            .eq('user_id', deleteUser.id);
        await AppStorage.removeCachedRecord(widget.recordId!);
        await AppStorage.removePendingRecord(widget.recordId!);
      }
      if (mounted) Navigator.of(context).pop(true);
    }
  }
}
