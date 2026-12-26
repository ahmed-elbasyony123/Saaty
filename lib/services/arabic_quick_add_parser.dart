import '../models/app_models.dart';
import '../models/date_keys.dart';
import 'arabic_text_normalizer.dart';

/// One thing the quick add understood, and the phrase it came from.
///
/// [start] and [end] are a span of the string the user typed, so the title can
/// be rebuilt by removing exactly what was understood and nothing else.
class QuickAddFact {
  const QuickAddFact({
    required this.kind,
    required this.sourceText,
    required this.start,
    required this.end,
    this.date,
    this.time,
    this.recurrence,
    this.priority,
  });

  final QuickAddFactKind kind;

  /// The phrase as the user wrote it, tatweel and diacritics included.
  final String sourceText;

  /// The span of the input this fact consumed.
  final int start;
  final int end;

  /// `YYYY-MM-DD` for a date fact.
  final String? date;

  /// `HH:MM` for a time fact.
  final String? time;

  /// The rule for a recurrence fact.
  final RecurrenceRule? recurrence;

  /// Explicit priority rank (1..4) for a priority fact.
  final int? priority;
}

enum QuickAddFactKind { date, time, recurrence, priority }

/// What the parser made of one line.
///
/// [title] is the input with exactly the consumed spans removed: nothing
/// reordered, nothing reworded, nothing lowercased. `title` interleaved with
/// the facts' spans rebuilds [input] character for character, and that
/// invariant is what the tests pin.
class QuickAddParse {
  const QuickAddParse({
    required this.input,
    required this.title,
    required this.facts,
  });

  final String input;
  final String title;

  /// In the order they appeared in the input.
  final List<QuickAddFact> facts;

  bool get hasFacts => facts.isNotEmpty;

  QuickAddFact? factOf(QuickAddFactKind kind) {
    for (final fact in facts) {
      if (fact.kind == kind) return fact;
    }
    return null;
  }

  /// The day the line lands on: the date chip's day, or the day a relative
  /// duration crossed into when «بعد ساعتين» passed midnight.
  String? get date =>
      factOf(QuickAddFactKind.date)?.date ?? factOf(QuickAddFactKind.time)?.date;
  String? get time => factOf(QuickAddFactKind.time)?.time;
  RecurrenceRule? get recurrence =>
      factOf(QuickAddFactKind.recurrence)?.recurrence;
  int? get priority => factOf(QuickAddFactKind.priority)?.priority;

  /// The title as it should be saved: trimmed, with the gaps the removed
  /// phrases left collapsed into single spaces.
  ///
  /// [title] itself is kept raw so the invariant holds; this is the one place
  /// the text is tidied, and it happens after the fact, not instead of it.
  String get cleanTitle {
    final collapsed = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    return collapsed;
  }
}

/// A rule-based parser for one line of Egyptian Arabic, MSA and mixed digits.
///
/// It follows the doctrine the app already keeps for moods and categories: a
/// token is consumed only when a rule matched it with certainty. Everything
/// else stays in the title exactly as written, and a bare number is never read
/// as a clock time — AM or PM is exactly the kind of guess that makes a
/// feature like this annoying.
///
/// No `DateTime.now()` inside: the clock is passed in, so every case is a unit
/// test rather than a widget test.
class ArabicQuickAddParser {
  const ArabicQuickAddParser();

  QuickAddParse parse(String input, {required DateTime now}) {
    final normalized = normalizeArabic(input);
    final consumed = List<bool>.filled(normalized.text.length, false);
    final facts = <QuickAddFact>[];

    void applyRules(List<_Rule> rules, QuickAddFactKind kind) {
      // Every rule's matches are collected first and then read in reading
      // order, longest phrase first at the same position. That is what makes
      // «بعد بكرة» win over «بكرة» and «كل يوم سبت» over «كل يوم», and what
      // makes the *first* date in the sentence the one that counts: the second
      // one stays in the title so the user sees both and fixes one
      // (#104, decision 3).
      final candidates = <_Candidate>[];
      for (final rule in rules) {
        for (final match in rule.pattern.allMatches(normalized.text)) {
          candidates.add(_Candidate(rule, match));
        }
      }
      candidates.sort((a, b) {
        final byStart = a.match.start.compareTo(b.match.start);
        if (byStart != 0) return byStart;
        return b.length.compareTo(a.length);
      });

      for (final candidate in candidates) {
        if (facts.any((f) => f.kind == kind)) break;
        final match = candidate.match;
        if (_overlaps(consumed, match.start, match.end)) continue;
        final value = candidate.rule.read(match, now);
        if (value == null) continue;
        final start =
            _widenStart(input, normalized.originalStart(match.start));
        final end = _widenEnd(input, normalized.originalEnd(match.end));
        facts.add(
          QuickAddFact(
            kind: kind,
            sourceText: input.substring(start, end),
            start: start,
            end: end,
            date: value.date,
            time: value.time,
            recurrence: value.recurrence,
            priority: value.priority,
          ),
        );
        for (var i = match.start; i < match.end; i++) {
          consumed[i] = true;
        }
      }
    }

    // Pass order is the ticket's: recurrence, then date, then time (which
    // carries the relative durations), so «كل يوم سبت 5 العصر» gets a weekly
    // rule and a time without the weekday being eaten twice.
    applyRules(_recurrenceRules, QuickAddFactKind.recurrence);
    applyRules(_dateRules, QuickAddFactKind.date);
    applyRules(_timeRules, QuickAddFactKind.time);
    applyRules(_priorityRules, QuickAddFactKind.priority);

    facts.sort((a, b) => a.start.compareTo(b.start));
    return QuickAddParse(
      input: input,
      title: _titleWithout(input, facts),
      facts: facts,
    );
  }

  static String _titleWithout(String input, List<QuickAddFact> facts) {
    final buffer = StringBuffer();
    var cursor = 0;
    for (final fact in facts) {
      if (fact.start > cursor) {
        buffer.write(input.substring(cursor, fact.start));
      }
      cursor = fact.end;
    }
    if (cursor < input.length) buffer.write(input.substring(cursor));
    return buffer.toString();
  }

  /// Widens a match over tatweel and diacritics that sat inside the phrase, so
  /// «غَداً» is consumed whole instead of leaving its tanween in the title.
  static int _widenStart(String input, int start) {
    var index = start;
    while (index > 0 && isDroppedArabicMark(input.codeUnitAt(index - 1))) {
      index--;
    }
    return index;
  }

  static int _widenEnd(String input, int end) {
    var index = end;
    while (index < input.length &&
        isDroppedArabicMark(input.codeUnitAt(index))) {
      index++;
    }
    return index;
  }

  static bool _overlaps(List<bool> consumed, int start, int end) {
    for (var i = start; i < end; i++) {
      if (consumed[i]) return true;
    }
    return false;
  }
}

/// One rule's match, with the phrase length the reading-order sort needs.
class _Candidate {
  _Candidate(this.rule, this.match);

  final _Rule rule;
  final RegExpMatch match;

  int get length => match.end - match.start;
}

/// One grammar rule: a pattern over the normalized text, and the fact it
/// produces. Returning null from [read] means the phrase looked like the rule
/// but is not certain enough, so it stays in the title.
class _Rule {
  const _Rule(this.pattern, this.read);

  final RegExp pattern;
  final _FactValue? Function(RegExpMatch match, DateTime now) read;
}

class _FactValue {
  const _FactValue({this.date, this.time, this.recurrence, this.priority});

  final String? date;
  final String? time;
  final RecurrenceRule? recurrence;
  final int? priority;
}

// ---------------------------------------------------------------- vocabulary

/// A word character in either script. Used as the boundary on both sides of
/// every rule, so «الفصل 2» never reads as a time and «يومين» is never read as
/// «يوم».
const String _word = r'A-Za-z0-9\u0621-\u064A\u0660-\u0669\u06F0-\u06F9';

RegExp _rx(String body) => RegExp('(?<![$_word])(?:$body)(?![$_word])');

/// A weekday, with or without its «ال»: «كل سبت» and «يوم السبت» are the same
/// rule, and so are «الجمعة» and «كل جمعة».
const String _weekdays =
    '(?:ال)?(?:سبت|احد|اتنين|اثنين|تلات|ثلاثاء|اربع|اربعاء|خميس|جمعه)';

const String _nextSuffix = 'الجاي|الجاية|القادم|القادمه|اللي\\s+جاي|اللي\\s+جايه';

/// Bare (normalized) day names, so «كل سبت» and «السبت الجاي» both resolve.
/// Longer names come first so «اربعاء» is not read as «اربع».
const Map<String, int> _weekdayNumbers = {
  'اربعاء': DateTime.wednesday,
  'ثلاثاء': DateTime.tuesday,
  'اثنين': DateTime.monday,
  'اتنين': DateTime.monday,
  'خميس': DateTime.thursday,
  'جمعه': DateTime.friday,
  'سبت': DateTime.saturday,
  'احد': DateTime.sunday,
  'اربع': DateTime.wednesday,
  'تلات': DateTime.tuesday,
};

/// The period words that make a bare hour safe to read as a clock time.
const String _periodWords =
    'الصبح|صباحا|الصباح|صباح|الفجر|فجر|الضهر|الظهر|ضهر|ظهر|العصر|عصر|المغرب|مغرب|بالليل|الليل|ليل';

// -------------------------------------------------------------------- dates

String _two(int value) => value.toString().padLeft(2, '0');

String dateKey(DateTime day) => formatDateKey(day);

String clockKey(int hour, int minute) => '${_two(hour)}:${_two(minute)}';

DateTime _dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _addMonths(DateTime from, int months) {
  final monthIndex = from.month - 1 + months;
  final year = from.year + (monthIndex ~/ 12);
  final month = (monthIndex % 12) + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = from.day > lastDay ? lastDay : from.day;
  return DateTime(year, month, day);
}

DateTime _nextWeekday(DateTime now, int weekday) {
  final today = _dayOnly(now);
  final delta = (weekday - today.weekday) % 7;
  // «the next Saturday strictly after today»: on a Saturday it means the one a
  // week away, not today.
  return addLocalDays(today, delta == 0 ? 7 : delta);
}

DateTime? _twoPartDate(DateTime now, int day, int month) {
  if (day < 1 || day > 31 || month < 1 || month > 12) return null;
  final today = _dayOnly(now);
  DateTime candidate = DateTime(now.year, month, day);
  // DateTime rolls 31/02 into March; a date the calendar does not have is not
  // a date, so it stays in the title.
  if (candidate.day != day || candidate.month != month) return null;
  if (candidate.isBefore(today)) candidate = DateTime(now.year + 1, month, day);
  if (candidate.day != day || candidate.month != month) return null;
  return candidate;
}

final List<_Rule> _dateRules = [
  // «بعد بكرة» before «بكرة», or the +1 rule would eat half of it.
  _Rule(_rx('بعد\\s+بكره'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, 2)),
      )),
  _Rule(_rx('بعد\\s+(\\d+)\\s+(?:يوم|ايام)'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 3650) return null;
    return _FactValue(date: dateKey(addLocalDays(now, n)));
  }),
  _Rule(_rx('بعد\\s+(\\d+)\\s+(?:اسبوع|اسابيع)'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 520) return null;
    return _FactValue(date: dateKey(addLocalDays(now, 7 * n)));
  }),
  _Rule(_rx('بعد\\s+(\\d+)\\s+(?:شهر|شهور|اشهر)'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 120) return null;
    return _FactValue(date: dateKey(_addMonths(_dayOnly(now), n)));
  }),
  _Rule(_rx('بعد\\s+يومين'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, 2)),
      )),
  _Rule(_rx('بعد\\s+يوم'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, 1)),
      )),
  _Rule(_rx('بعد\\s+اسبوعين'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, 14)),
      )),
  _Rule(_rx('بعد\\s+اسبوع'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, 7)),
      )),
  _Rule(_rx('الاسبوع\\s+(?:$_nextSuffix)'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, 7)),
      )),
  _Rule(_rx('الشهر\\s+(?:$_nextSuffix)'), (m, now) => _FactValue(
        date: dateKey(_addMonths(_dayOnly(now), 1)),
      )),
  _Rule(
    _rx('(?:يوم\\s+)?(?:$_weekdays)(?:\\s+(?:$_nextSuffix))?'),
    (m, now) {
      final match = m.group(0)!;
      for (final entry in _weekdayNumbers.entries) {
        if (match.contains(entry.key)) {
          return _FactValue(date: dateKey(_nextWeekday(now, entry.value)));
        }
      }
      return null;
    },
  ),
  _Rule(_rx('النهارده|النهاردة|اليوم'), (m, now) {
    return _FactValue(date: dateKey(_dayOnly(now)));
  }),
  _Rule(_rx('بكره|غدا'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, 1)),
      )),
  _Rule(_rx('امس|امبارح'), (m, now) => _FactValue(
        date: dateKey(addLocalDays(now, -1)),
      )),
  _Rule(_rx('(\\d{1,2})/(\\d{1,2})/(\\d{4})'), (m, now) {
    final day = int.tryParse(m.group(1)!);
    final month = int.tryParse(m.group(2)!);
    final year = int.tryParse(m.group(3)!);
    if (day == null || month == null || year == null) return null;
    final candidate = DateTime(year, month, day);
    if (candidate.day != day || candidate.month != month) return null;
    return _FactValue(date: dateKey(candidate));
  }),
  _Rule(_rx('(\\d{1,2})/(\\d{1,2})'), (m, now) {
    final day = int.tryParse(m.group(1)!);
    final month = int.tryParse(m.group(2)!);
    if (day == null || month == null) return null;
    final candidate = _twoPartDate(now, day, month);
    return candidate == null ? null : _FactValue(date: dateKey(candidate));
  }),
  _Rule(_rx('(\\d{1,2})-(\\d{1,2})-(\\d{4})'), (m, now) {
    final day = int.tryParse(m.group(1)!);
    final month = int.tryParse(m.group(2)!);
    final year = int.tryParse(m.group(3)!);
    if (day == null || month == null || year == null) return null;
    final candidate = DateTime(year, month, day);
    if (candidate.day != day || candidate.month != month) return null;
    return _FactValue(date: dateKey(candidate));
  }),
];

// -------------------------------------------------------------------- times

/// Reads a clock time from a period word, or returns null when the hour cannot
/// be a clock time at all.
///
/// «5 العصر» is 17:00 because the word said so. «17» is 17:00 because it cannot
/// be anything else. «5» alone is nothing, and stays in the title.
(int, int)? _clockFromPeriod(int hour, int minute, String period) {
  if (minute < 0 || minute > 59 || hour < 1 || hour > 12) return null;
  final isMorning = const ['الصبح', 'صباحا', 'الصباح', 'صباح', 'الفجر', 'فجر']
      .contains(period);
  final isNoon = const ['الضهر', 'الظهر', 'ضهر', 'ظهر'].contains(period);
  final isEvening = const ['العصر', 'عصر', 'المغرب', 'مغرب'].contains(period);
  final isNight = const ['بالليل', 'الليل', 'ليل'].contains(period);
  if (isMorning) {
    // 12 الصبح is midnight; 5 الصبح is 05:00.
    return (hour == 12 ? 0 : hour, minute);
  }
  if (isNoon || isEvening) {
    // 12 الضهر is noon; 2 الضهر is 14:00; 5 العصر is 17:00.
    return (hour == 12 ? 12 : hour + 12, minute);
  }
  if (isNight) {
    // 11 بالليل is 23:00; 12 بالليل is midnight.
    return (hour == 12 ? 0 : hour + 12, minute);
  }
  return null;
}

final List<_Rule> _timeRules = [
  // Relative durations first, or a bare number inside «بعد 15 ساعة» would be
  // read as 15:00 and leave «بعد ساعة» behind.
  _Rule(_rx('بعد\\s+نص\\s+ساعه'), (m, now) {
    final at = now.add(const Duration(minutes: 30));
    return _FactValue(
      date: dateKey(_dayOnly(at)) == dateKey(_dayOnly(now))
          ? null
          : dateKey(_dayOnly(at)),
      time: clockKey(at.hour, at.minute),
    );
  }),
  _Rule(_rx('بعد\\s+(\\d+)\\s+ساعتين'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 48) return null;
    return _relativeHours(now, n);
  }),
  _Rule(_rx('بعد\\s+ساعتين'), (m, now) => _relativeHours(now, 2)),
  _Rule(_rx('بعد\\s+(\\d+)\\s+ساعات'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 48) return null;
    return _relativeHours(now, n);
  }),
  _Rule(_rx('بعد\\s+(\\d+)\\s+ساعه'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 48) return null;
    return _relativeHours(now, n);
  }),
  _Rule(_rx('بعد\\s+ساعه'), (m, now) => _relativeHours(now, 1)),
  // A clock time with minutes, and a period word: 5:30 العصر.
  _Rule(_rx('(?:الساعه\\s+)?(\\d{1,2}):(\\d{1,2})\\s+(?:$_periodWords)'),
      (m, now) {
    final hour = int.tryParse(m.group(1)!);
    final minute = int.tryParse(m.group(2)!);
    if (hour == null || minute == null) return null;
    final period = _periodOf(m.group(0)!);
    if (period == null) return null;
    final clock = _clockFromPeriod(hour, minute, period);
    return clock == null ? null : _FactValue(time: clockKey(clock.$1, clock.$2));
  }),
  // A clock time with minutes and no period word: only an hour that cannot be
  // a morning one (≥ 13) is certain.
  _Rule(_rx('(?:الساعه\\s+)?(\\d{1,2}):(\\d{1,2})'), (m, now) {
    final hour = int.tryParse(m.group(1)!);
    final minute = int.tryParse(m.group(2)!);
    if (hour == null || minute == null) return null;
    if (hour < 13 || hour > 23 || minute > 59) return null;
    return _FactValue(time: clockKey(hour, minute));
  }),
  // An hour with a period word: 5 العصر, 11 بالليل.
  _Rule(_rx('(?:الساعه\\s+)?(\\d{1,2})\\s+(?:$_periodWords)'), (m, now) {
    final hour = int.tryParse(m.group(1)!);
    if (hour == null) return null;
    final period = _periodOf(m.group(0)!);
    if (period == null) return null;
    final clock = _clockFromPeriod(hour, 0, period);
    return clock == null ? null : _FactValue(time: clockKey(clock.$1, clock.$2));
  }),
  // A bare hour is a time only when it cannot be a morning one.
  _Rule(_rx('(?:الساعه\\s+)?(\\d{1,2})'), (m, now) {
    final hour = int.tryParse(m.group(1)!);
    if (hour == null || hour < 13 || hour > 23) return null;
    return _FactValue(time: clockKey(hour, 0));
  }),
];

_FactValue _relativeHours(DateTime now, int hours) {
  final at = now.add(Duration(hours: hours));
  final sameDay = dateKey(_dayOnly(at)) == dateKey(_dayOnly(now));
  // A duration that crosses midnight also says which day it lands on; leaving
  // the date out would put a 01:00 task on today.
  return _FactValue(
    date: sameDay ? null : dateKey(_dayOnly(at)),
    time: clockKey(at.hour, at.minute),
  );
}

String? _periodOf(String matched) {
  for (final word in _periodWords.split('|')) {
    if (RegExp('(?<![$_word])$word(?![$_word])').hasMatch(matched)) {
      return word;
    }
  }
  return null;
}

// --------------------------------------------------------------- recurrence

final List<_Rule> _recurrenceRules = [
  _Rule(_rx('كل\\s+يوم\\s+(?:$_weekdays)'), (m, now) {
    final weekday = _weekdayIn(m.group(0)!);
    return weekday == null
        ? null
        : _FactValue(
            recurrence: RecurrenceRule.weekly([weekday]),
          );
  }),
  _Rule(_rx('كل\\s+(?:$_weekdays)'), (m, now) {
    final weekday = _weekdayIn(m.group(0)!);
    return weekday == null
        ? null
        : _FactValue(
            recurrence: RecurrenceRule.weekly([weekday]),
          );
  }),
  _Rule(_rx('كل\\s+يومين'), (m, now) => _FactValue(
        recurrence: RecurrenceRule.everyNDays(2),
      )),
  _Rule(_rx('كل\\s+(\\d+)\\s+(?:يوم|ايام)'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 365) return null;
    return _FactValue(
      recurrence: RecurrenceRule.everyNDays(n),
    );
  }),
  _Rule(_rx('كل\\s+اسبوعين'), (m, now) => _FactValue(
        recurrence: RecurrenceRule.everyNDays(14),
      )),
  _Rule(_rx('كل\\s+(\\d+)\\s+(?:اسبوع|اسابيع)'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 52) return null;
    return _FactValue(
      recurrence: RecurrenceRule.everyNDays(n * 7),
    );
  }),
  _Rule(_rx('كل\\s+اسبوع'), (m, now) => _FactValue(
        // «كل أسبوع» repeats on the day it was created, which is today.
        recurrence: RecurrenceRule.weekly([_dayOnly(now).weekday]),
      )),
  _Rule(_rx('كل\\s+يوم'), (m, now) => _FactValue(
        recurrence: RecurrenceRule.daily,
      )),
  // Month intervals come before the plain «كل شهر» rule, or it would swallow
  // the first word of «كل 3 شهور» and leave the rest in the title (#122).
  _Rule(_rx('كل\\s+شهرين'), (m, now) => _FactValue(
        recurrence: RecurrenceRule.everyNMonths(2),
      )),
  _Rule(_rx('كل\\s+(\\d+)\\s+(?:شهور|اشهر)'), (m, now) {
    final n = int.tryParse(m.group(1)!);
    if (n == null || n < 1 || n > 120) return null;
    return _FactValue(
      recurrence: RecurrenceRule.everyNMonths(n),
    );
  }),
  _Rule(_rx('كل\\s+شهر'), (m, now) => _FactValue(
        recurrence: RecurrenceRule.monthly(_dayOnly(now).day),
      )),
];

int? _weekdayIn(String matched) {
  for (final entry in _weekdayNumbers.entries) {
    if (matched.contains(entry.key)) return entry.value;
  }
  return null;
}

// ---------------------------------------------------------------- priority

/// Only unmistakable explicit markers trigger a priority chip, so ordinary
/// Arabic words like «مهمة» stay in the task title untouched.
final List<_Rule> _priorityRules = [
  _Rule(_rx('اولويه\\s*([1-4])'), (m, now) {
    final rank = int.tryParse(m.group(1)!);
    return rank == null ? null : _FactValue(priority: rank);
  }),
  _Rule(
    RegExp('(?<![$_word])p([1-4])(?![$_word])', caseSensitive: false),
    (m, now) {
      final rank = int.tryParse(m.group(1)!);
      return rank == null ? null : _FactValue(priority: rank);
    },
  ),
  _Rule(
    RegExp('(?<![$_word])!([1-4])(?![$_word])'),
    (m, now) {
      final rank = int.tryParse(m.group(1)!);
      return rank == null ? null : _FactValue(priority: rank);
    },
  ),
  _Rule(_rx('عاجل(?:ه)?'), (m, now) => const _FactValue(priority: 1)),
];
