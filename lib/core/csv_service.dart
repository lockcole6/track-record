import '../models/time_record.dart';

class CsvService {
  static const appExportColumns = [
    'event', 'time_seconds', 'recorded_at', 'wind_speed', 'lane',
    'meet_name', 'location', 'notes',
  ];

  static const fieldLabels = <String, String>{
    'event': '種目',
    'time_seconds': 'タイム（秒）',
    'recorded_at': '記録日',
    'wind_speed': '風速',
    'lane': 'レーン',
    'meet_name': '大会名',
    'location': '会場',
    'notes': 'メモ',
  };

  static const requiredFields = {'event', 'time_seconds', 'recorded_at'};

  static String exportToCsv(List<TimeRecord> records) {
    final rows = <List<String>>[appExportColumns];
    for (final r in records) {
      rows.add([
        r.event,
        r.timeSeconds.toStringAsFixed(2),
        r.recordedAt.toIso8601String().substring(0, 10),
        r.windSpeed?.toStringAsFixed(1) ?? '',
        r.lane?.toString() ?? '',
        r.meetName ?? '',
        r.location ?? '',
        r.notes ?? '',
      ]);
    }
    return rows.map((row) => row.map(_escape).join(',')).join('\n');
  }

  static String _escape(String s) {
    if (s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  static List<List<String>> parseCsvText(String text) {
    final cleaned = text.startsWith('﻿') ? text.substring(1) : text;
    final rows = <List<String>>[];
    final currentRow = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < cleaned.length; i++) {
      final c = cleaned[i];
      if (c == '"') {
        if (inQuotes && i + 1 < cleaned.length && cleaned[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (c == ',' && !inQuotes) {
        currentRow.add(buf.toString());
        buf.clear();
      } else if ((c == '\r' || c == '\n') && !inQuotes) {
        if (c == '\r' && i + 1 < cleaned.length && cleaned[i + 1] == '\n') i++;
        currentRow.add(buf.toString().trimRight());
        buf.clear();
        if (currentRow.any((s) => s.isNotEmpty)) rows.add(List<String>.from(currentRow));
        currentRow.clear();
      } else {
        buf.write(c);
      }
    }
    // 末尾の改行なし行
    if (buf.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(buf.toString().trimRight());
      if (currentRow.any((s) => s.isNotEmpty)) rows.add(List<String>.from(currentRow));
    }

    return rows;
  }

  // Auto-detect mapping from header row (matches appExportColumns)
  static Map<int, String> autoDetect(List<String> headers) {
    final map = <int, String>{};
    for (var i = 0; i < headers.length; i++) {
      final h = headers[i].trim().toLowerCase();
      if (fieldLabels.containsKey(h)) map[i] = h;
    }
    return map;
  }

  static TimeRecord? rowToRecord(
    List<String> row,
    Map<int, String> mapping,
    String userId,
    String displayName,
    int seed,
  ) {
    String? event, recordedAtStr, timeStr;
    double? windSpeed;
    int? lane;
    String? meetName, location, notes;

    for (final e in mapping.entries) {
      final idx = e.key;
      final field = e.value;
      if (idx >= row.length) continue;
      final val = row[idx].trim();
      if (val.isEmpty) continue;
      switch (field) {
        case 'event': event = val.toLowerCase();
        case 'time_seconds': timeStr = val;
        case 'recorded_at': recordedAtStr = val;
        case 'wind_speed': windSpeed = double.tryParse(val);
        case 'lane': lane = int.tryParse(val) ?? double.tryParse(val)?.toInt();
        case 'meet_name': meetName = val;
        case 'location': location = val;
        case 'notes': notes = val;
      }
    }

    if (event == null || timeStr == null || recordedAtStr == null) return null;
    if (!['100m', '200m', '400m'].contains(event)) return null;

    final timeSeconds = _parseTime(timeStr);
    if (timeSeconds == null) return null;

    final recordedAt = _parseDate(recordedAtStr);
    if (recordedAt == null) return null;


    final now = DateTime.now();
    return TimeRecord(
      id: '${now.millisecondsSinceEpoch}_$seed',
      userId: userId,
      event: event,
      timeSeconds: timeSeconds,
      windSpeed: windSpeed,
      lane: lane,
      meetName: (meetName != null && meetName.isNotEmpty) ? meetName : null,
      location: (location != null && location.isNotEmpty) ? location : null,
      notes: (notes != null && notes.isNotEmpty) ? notes : null,
      recordedAt: recordedAt,
      createdAt: now,
      userDisplayName: displayName,
    );
  }

  /// Returns a human-readable error string, or null if the row is valid.
  static String? rowError(List<String> row, Map<int, String> mapping) {
    String? event, timeStr, recordedAtStr;
    for (final e in mapping.entries) {
      final idx = e.key;
      if (idx >= row.length) continue;
      final val = row[idx].trim();
      if (val.isEmpty) continue;
      switch (e.value) {
        case 'event': event = val.toLowerCase();
        case 'time_seconds': timeStr = val;
        case 'recorded_at': recordedAtStr = val;
      }
    }

    if (event == null) return '種目(event)が見つかりません';
    if (timeStr == null) return 'タイム(time_seconds)が見つかりません';
    if (recordedAtStr == null) return '記録日(recorded_at)が見つかりません';
    if (!['100m', '200m', '400m'].contains(event)) {
      return '種目が無効: "$event" → 100m / 200m / 400m のみ対応';
    }
    if (_parseTime(timeStr) == null) {
      return 'タイム形式エラー: "$timeStr" → 例: 10.54 または 1:00.12';
    }
    if (_parseDate(recordedAtStr) == null) {
      return '日付形式エラー: "$recordedAtStr" → 例: 2024-06-07 または 2024/6/7';
    }
    return null;
  }

  // Handles ISO (2025-06-07), non-padded (2025/6/7), and datetime strings (2025-6-7 10:30:00)
  static DateTime? _parseDate(String s) {
    // Strip time component (everything from T or first space)
    final dateOnly = s.split(RegExp(r'[T ]')).first;
    final normalized = dateOnly.replaceAll('/', '-');
    final dt = DateTime.tryParse(normalized);
    if (dt != null) return dt;
    // Fallback: parse non-zero-padded y-m-d manually
    final parts = normalized.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0].trim());
    final m = int.tryParse(parts[1].trim());
    final d = int.tryParse(parts[2].trim());
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static double? _parseTime(String s) {
    if (s.contains(':')) {
      final parts = s.split(':');
      if (parts.length == 2) {
        final min = int.tryParse(parts[0].trim());
        final sec = double.tryParse(parts[1].trim());
        if (min != null && sec != null) return min * 60.0 + sec;
      }
      return null;
    }
    return double.tryParse(s);
  }
}
