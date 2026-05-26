import '../core/wind_correction.dart';

class TimeRecord {
  final String id;
  final String userId;
  final String event;
  final double timeSeconds;
  final double? windSpeed;
  final int? lane;
  final String? meetName;
  final String? location;
  final String? notes;
  final DateTime recordedAt;
  final DateTime createdAt;
  String? userDisplayName;

  TimeRecord({
    required this.id,
    required this.userId,
    required this.event,
    required this.timeSeconds,
    this.windSpeed,
    this.lane,
    this.meetName,
    this.location,
    this.notes,
    required this.recordedAt,
    required this.createdAt,
    this.userDisplayName,
  });

  factory TimeRecord.fromJson(Map<String, dynamic> json) {
    return TimeRecord(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      event: json['event'] as String,
      timeSeconds: (json['time_seconds'] as num).toDouble(),
      windSpeed: json['wind_speed'] != null
          ? (json['wind_speed'] as num).toDouble()
          : null,
      lane: json['lane'] as int?,
      meetName: json['meet_name'] as String?,
      location: json['location'] as String?,
      notes: json['notes'] as String?,
      recordedAt: DateTime.parse(json['recorded_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      userDisplayName: json['profiles'] != null
          ? (json['profiles'] as Map<String, dynamic>)['display_name'] as String?
          : json['display_name'] as String?,
    );
  }

  String get formattedTime {
    final minutes = (timeSeconds / 60).floor();
    if (minutes > 0) {
      final remaining = timeSeconds - minutes * 60;
      return '$minutes:${remaining.toStringAsFixed(2).padLeft(5, '0')}';
    }
    return timeSeconds.toStringAsFixed(2);
  }

  String get windLabel {
    if (windSpeed == null) return '';
    final sign = windSpeed! >= 0 ? '+' : '';
    return '風 $sign${windSpeed!.toStringAsFixed(1)}m/s';
  }

  double? get windAdjustedSeconds => calcWindAdjustedTime(
        timeSeconds: timeSeconds,
        windSpeed: windSpeed,
        event: event,
        lane: lane ?? 4,
      );

  String get formattedWindAdjusted {
    if (windSpeed == null) return '--';
    final v = windAdjustedSeconds;
    if (v == null) return '--';
    final minutes = (v / 60).floor();
    if (minutes > 0) {
      final remaining = v - minutes * 60;
      return '$minutes:${remaining.toStringAsFixed(2).padLeft(5, '0')}';
    }
    return v.toStringAsFixed(2);
  }
}
