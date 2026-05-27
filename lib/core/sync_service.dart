import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'local_storage.dart';
import '../models/time_record.dart';

class SyncService {
  static SupabaseClient get _client => Supabase.instance.client;

  // 同期に成功した件数を返す。失敗した pending はキューに残ったまま
  static Future<int> syncPending(String userId) async {
    final pending = AppStorage.getPendingRecords();
    int synced = 0;
    for (final r in pending) {
      try {
        await _client.from('time_records').insert(toSupabaseMap(r, userId));
        await AppStorage.removePendingRecord(r.id);
        synced++;
      } catch (_) {
        break; // 最初のエラーで中断（圏外時の無駄な連続通信を防ぐ）
      }
    }
    return synced;
  }

  static Future<List<TimeRecord>> fetchAndCache(String userId, {String? event}) async {
    var query = _client.from('time_records').select().eq('user_id', userId);
    if (event != null) query = query.eq('event', event);
    final data = await query.order('recorded_at', ascending: false);
    final records = (data as List).map((e) => TimeRecord.fromJson(e)).toList();
    if (event == null) {
      await AppStorage.setCachedSupabaseRecords(records);
    } else {
      final cached = AppStorage.getCachedSupabaseRecords()
          .where((r) => r.event != event)
          .toList();
      await AppStorage.setCachedSupabaseRecords([...cached, ...records]);
    }
    return records;
  }

  static Map<String, dynamic> toSupabaseMap(TimeRecord r, String userId) => {
        'user_id': userId,
        'event': r.event,
        'time_seconds': r.timeSeconds,
        'wind_speed': r.windSpeed,
        'lane': r.lane,
        'meet_name': r.meetName,
        'location': r.location,
        'notes': r.notes,
        'recorded_at': DateFormat('yyyy-MM-dd').format(r.recordedAt),
      };
}
