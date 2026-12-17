import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_log.dart';

/// A daily or weekday-specific time window where notifications are muted.
/// Times are local wall-clock. A window like 23:00 -> 07:00 crosses midnight.
class QuietWindow {
  final String id;
  final String name;

  /// Minutes from midnight (0..1439).
  final int startMinute;
  final int endMinute;

  /// Weekdays as DateTime.weekday (1 = Monday .. 7 = Sunday).
  /// Empty means every day.
  final List<int> weekdays;
  final bool enabled;

  const QuietWindow({
    required this.id,
    required this.name,
    required this.startMinute,
    required this.endMinute,
    this.weekdays = const [],
    this.enabled = true,
  });

  int get startHour => startMinute ~/ 60;
  int get startMin => startMinute % 60;
  int get endHour => endMinute ~/ 60;
  int get endMin => endMinute % 60;

  bool _dayMatches(int weekday) =>
      weekdays.isEmpty || weekdays.contains(weekday);

  /// True when [dt] falls inside this window.
  bool covers(DateTime dt) {
    if (!enabled) return false;
    final minute = dt.hour * 60 + dt.minute;
    if (startMinute == endMinute) return false;
    if (startMinute < endMinute) {
      return minute >= startMinute &&
          minute < endMinute &&
          _dayMatches(dt.weekday);
    }
    // Crosses midnight: the evening part belongs to today's weekday, and the
    // morning part belongs to the weekday that started the window.
    if (minute >= startMinute) return _dayMatches(dt.weekday);
    if (minute < endMinute) {
      final prevWeekday = dt.weekday == 1 ? 7 : dt.weekday - 1;
      return _dayMatches(prevWeekday);
    }
    return false;
  }

  /// True when a notification at [weekday] and [hour]:00 must be skipped.
  bool blocksSlot(int weekday, int hour) {
    if (!enabled || startMinute == endMinute) return false;
    final minute = hour * 60;
    if (startMinute < endMinute) {
      return minute >= startMinute &&
          minute < endMinute &&
          _dayMatches(weekday);
    }
    if (minute >= startMinute) return _dayMatches(weekday);
    if (minute < endMinute) {
      final prev = weekday == 1 ? 7 : weekday - 1;
      return _dayMatches(prev);
    }
    return false;
  }

  QuietWindow copyWith({
    String? name,
    int? startMinute,
    int? endMinute,
    List<int>? weekdays,
    bool? enabled,
  }) =>
      QuietWindow(
        id: id,
        name: name ?? this.name,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
        weekdays: weekdays ?? this.weekdays,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'startMinute': startMinute,
        'endMinute': endMinute,
        'weekdays': weekdays,
        'enabled': enabled,
      };

  factory QuietWindow.fromJson(Map<String, dynamic> json) => QuietWindow(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? 'وقت الصمت',
        startMinute: ((json['startMinute'] as num?)?.toInt() ?? 0).clamp(0, 1439),
        endMinute: ((json['endMinute'] as num?)?.toInt() ?? 0).clamp(0, 1439),
        weekdays: ((json['weekdays'] as List<dynamic>?) ?? [])
            .whereType<num>()
            .map((e) => e.toInt())
            .where((d) => d >= 1 && d <= 7)
            .toList(),
        enabled: json['enabled'] as bool? ?? true,
      );
}

class QuietWindowService {
  QuietWindowService._();
  static final QuietWindowService instance = QuietWindowService._();

  static const _prefsKey = 'saaty_quiet_windows_v1';

  Future<List<QuietWindow>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return [];
      return (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(QuietWindow.fromJson)
          .where((w) => w.id.isNotEmpty)
          .toList();
    } catch (e, st) {
      logError('loadQuietWindows', e, st);
      return [];
    }
  }

  Future<void> save(List<QuietWindow> windows) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode(windows.map((w) => w.toJson()).toList()),
      );
    } catch (e, st) {
      logError('saveQuietWindows', e, st);
    }
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (e, st) {
      logError('clearQuietWindows', e, st);
    }
  }
}
