import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/time_record.dart';

class AppStorage {
  static const _recordsBoxName = 'records';
  static const _settingsBoxName = 'settings';
  static const _cacheBoxName = 'sb_cache';
  static const _pendingBoxName = 'sb_pending';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox<String>(_recordsBoxName);
    await Hive.openBox<String>(_settingsBoxName);
    await Hive.openBox<String>(_cacheBoxName);
    await Hive.openBox<String>(_pendingBoxName);
  }

  static Box<String> get _records => Hive.box<String>(_recordsBoxName);
  static Box<String> get _settings => Hive.box<String>(_settingsBoxName);
  static Box<String> get _cache => Hive.box<String>(_cacheBoxName);
  static Box<String> get _pending => Hive.box<String>(_pendingBoxName);

  static String get localUserId {
    var id = _settings.get('user_id');
    if (id == null) {
      id = DateTime.now().millisecondsSinceEpoch.toString();
      _settings.put('user_id', id);
    }
    return id;
  }

  static String get displayName => _settings.get('display_name') ?? '選手';

  static Future<void> setDisplayName(String name) =>
      _settings.put('display_name', name);

  static String? get mode => _settings.get('mode');
  static bool get isLocalMode => mode == 'local';
  static Future<void> setMode(String m) => _settings.put('mode', m);
  static Future<void> clearMode() => _settings.delete('mode');

  static List<TimeRecord> getRecords() {
    return _records.values
        .map((json) =>
            TimeRecord.fromJson(jsonDecode(json) as Map<String, dynamic>))
        .toList();
  }

  static TimeRecord? getRecord(String id) {
    final json = _records.get(id);
    if (json == null) return null;
    return TimeRecord.fromJson(jsonDecode(json) as Map<String, dynamic>);
  }

  static Future<void> saveRecord(TimeRecord r) async {
    await _records.put(r.id, jsonEncode(_toMap(r)));
  }

  static Future<void> deleteRecord(String id) async {
    await _records.delete(id);
  }

  // 種目別グラフ設定（期間・無風換算・除外ID）
  static Map<String, dynamic> getChartSettings(String event) {
    final json = _settings.get('chart_$event');
    if (json == null) return {};
    try { return jsonDecode(json) as Map<String, dynamic>; } catch (_) { return {}; }
  }

  static Future<void> patchChartSettings(String event, Map<String, dynamic> patch) async {
    final current = getChartSettings(event);
    current.addAll(patch);
    await _settings.put('chart_$event', jsonEncode(current));
  }

  // Supabase キャッシュ
  static List<TimeRecord> getCachedSupabaseRecords() {
    return _cache.values
        .map((json) => TimeRecord.fromJson(jsonDecode(json) as Map<String, dynamic>))
        .toList();
  }

  static Future<void> setCachedSupabaseRecords(List<TimeRecord> records) async {
    await _cache.clear();
    for (final r in records) {
      await _cache.put(r.id, jsonEncode(_toMap(r)));
    }
  }

  static Future<void> addCachedRecord(TimeRecord r) async {
    await _cache.put(r.id, jsonEncode(_toMap(r)));
  }

  static Future<void> removeCachedRecord(String id) async {
    await _cache.delete(id);
  }

  // オフライン pending キュー
  static List<TimeRecord> getPendingRecords() {
    return _pending.values
        .map((json) => TimeRecord.fromJson(jsonDecode(json) as Map<String, dynamic>))
        .toList();
  }

  static Future<void> addPendingRecord(TimeRecord r) async {
    await _pending.put(r.id, jsonEncode(_toMap(r)));
  }

  static Future<void> removePendingRecord(String id) async {
    await _pending.delete(id);
  }

  static bool get hasPendingRecords => _pending.isNotEmpty;

  static Map<String, dynamic> _toMap(TimeRecord r) => {
        'id': r.id,
        'user_id': r.userId,
        'event': r.event,
        'time_seconds': r.timeSeconds,
        'wind_speed': r.windSpeed,
        'lane': r.lane,
        'meet_name': r.meetName,
        'location': r.location,
        'notes': r.notes,
        'recorded_at': r.recordedAt.toIso8601String().substring(0, 10),
        'created_at': r.createdAt.toIso8601String(),
        'display_name': r.userDisplayName,
      };
}
