import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/arabic_quick_add_parser.dart';

/// The quick add's grammar (#104), case by case.
///
/// The clock is injected and fixed: Thursday 24 December 2026, 14:30, so every
/// weekday rule has one unambiguous answer. Nothing here needs a widget, a
/// plugin or the real clock.
void main() {
  const parser = ArabicQuickAddParser();
  final now = DateTime(2026, 12, 24, 14, 30); // a Thursday

  QuickAddParse parse(String input) => parser.parse(input, now: now);

  /// The invariant the ticket asks for, checked rather than assumed: the title
  /// plus the facts' own spans rebuilds the input character for character.
  void expectInvariant(String input) {
    final result = parse(input);
    final buffer = StringBuffer();
    var cursor = 0;
    for (final fact in result.facts) {
      expect(fact.start, greaterThanOrEqualTo(cursor), reason: input);
      buffer.write(input.substring(cursor, fact.start));
      expect(fact.sourceText, input.substring(fact.start, fact.end));
      buffer.write(fact.sourceText);
      cursor = fact.end;
    }
    buffer.write(input.substring(cursor));
    expect(buffer.toString(), input, reason: 'invariant broke for «$input»');
  }

  group('his named cases', () {
    test('بكرة is tomorrow', () {
      final r = parse('مراجعة الفصل بكرة');
      expect(r.date, '2026-12-25');
      expect(r.cleanTitle, 'مراجعة الفصل');
      expect(r.facts.single.sourceText, 'بكرة');
    });

    test('بعد بكرة is the day after tomorrow', () {
      final r = parse('زيارة بعد بكرة');
      expect(r.date, '2026-12-26');
      expect(r.cleanTitle, 'زيارة');
      expect(r.facts.single.sourceText, 'بعد بكرة');
    });

    test('السبت الجاي is the next Saturday', () {
      final r = parse('مكالمة السبت الجاي');
      expect(r.date, '2026-12-26');
      expect(r.cleanTitle, 'مكالمة');
    });

    test('5 العصر is 17:00', () {
      final r = parse('تمرين 5 العصر');
      expect(r.time, '17:00');
      expect(r.cleanTitle, 'تمرين');
    });

    test('11 بالليل is 23:00', () {
      final r = parse('قراءة 11 بالليل');
      expect(r.time, '23:00');
      expect(r.cleanTitle, 'قراءة');
    });

    test('بعد ساعتين is two hours from now', () {
      final r = parse('افتكرني بعد ساعتين');
      expect(r.time, '16:30');
      expect(r.cleanTitle, 'افتكرني');
    });

    test('the same sentences in Arabic-Indic digits', () {
      expect(parse('تمرين ٥ العصر').time, '17:00');
      expect(parse('قراءة ١١ بالليل').time, '23:00');
      expect(parse('افتكرني بعد ٢ ساعتين').time, '16:30');
    });
  });

  group('dates', () {
    final cases = <String, String?>{
      'النهاردة': '2026-12-24',
      'اليوم': '2026-12-24',
      'بكره': '2026-12-25',
      'بكرة': '2026-12-25',
      'غدا': '2026-12-25',
      'غداً': '2026-12-25',
      'بعد بكره': '2026-12-26',
      'السبت': '2026-12-26',
      'يوم السبت': '2026-12-26',
      'السبت القادم': '2026-12-26',
      'السبت اللي جاي': '2026-12-26',
      'بعد 1 يوم': '2026-12-25',
      'بعد 2 يوم': '2026-12-26',
      'بعد 3 أيام': '2026-12-27',
      'بعد ١١ يوم': '2027-01-04',
      'بعد أسبوعين': '2027-01-07',
      'بعد 3 شهور': '2027-03-24',
      'الأسبوع الجاي': '2026-12-31',
      'الشهر الجاي': '2027-01-24',
      '25/12': '2026-12-25',
      '٢٥/١٢': '2026-12-25',
      '25-12-2026': '2026-12-25',
      'امبارح': '2026-12-23',
      'أمس': '2026-12-23',
    };
    cases.forEach((phrase, expected) {
      test('«$phrase» is $expected', () {
        final r = parse('مهمة $phrase');
        expect(r.date, expected, reason: phrase);
        expect(r.cleanTitle, 'مهمة', reason: phrase);
      });
    });

    test('a two-part date already past this year lands next year', () {
      // 1 January is behind 24 December, so it means the coming one.
      expect(parse('تقرير 1/1').date, '2027-01-01');
    });

    test('a date the calendar does not have stays in the title', () {
      final r = parse('تقرير 31/2');
      expect(r.date, isNull);
      expect(r.cleanTitle, 'تقرير 31/2');
    });
  });

  group('times', () {
    final cases = <String, String?>{
      '5 الصبح': '05:00',
      '7 الفجر': '07:00',
      '12 الضهر': '12:00',
      '2 الضهر': '14:00',
      '3 العصر': '15:00',
      '7 المغرب': '19:00',
      '11 بالليل': '23:00',
      '12 بالليل': '00:00',
      '5:30 العصر': '17:30',
      '17': '17:00',
      'بعد ساعة': '15:30',
      'بعد نص ساعة': '15:00',
      'بعد 3 ساعات': '17:30',
      'بعد ساعتين': '16:30',
      '٥ العصر': '17:00',
      '١١ بالليل': '23:00',
    };
    cases.forEach((phrase, expected) {
      test('«$phrase» is $expected', () {
        final r = parse('مهمة $phrase');
        expect(r.time, expected, reason: phrase);
        expect(r.cleanTitle, 'مهمة', reason: phrase);
      });
    });

    test('«5 الساعة» is not a time and stays in the title', () {
      final r = parse('مهمة 5 الساعة');
      expect(r.time, isNull);
      expect(r.cleanTitle, 'مهمة 5 الساعة');
    });

    test('a bare «5» is not a time', () {
      final r = parse('مهمة 5');
      expect(r.time, isNull);
      expect(r.cleanTitle, 'مهمة 5');
    });

    test('a duration that crosses midnight also says which day', () {
      final lateNight = DateTime(2026, 12, 24, 23, 30);
      final r = parser.parse('مهمة بعد ساعتين', now: lateNight);
      expect(r.time, '01:30');
      expect(r.date, '2026-12-25');
    });
  });

  group('recurrence', () {
    void expectRule(String phrase, RecurrenceRule expected) {
      final r = parse('مهمة $phrase');
      expect(r.recurrence, expected, reason: phrase);
      expect(r.cleanTitle, 'مهمة', reason: phrase);
    }

    test('كل يوم is daily', () {
      expectRule('كل يوم', RecurrenceRule.daily);
    });

    test('كل أسبوع is weekly on the day it was created', () {
      expectRule(
        'كل أسبوع',
        RecurrenceRule.weekly([DateTime.thursday]),
      );
    });

    test('كل سبت is weekly on Saturday', () {
      expectRule(
        'كل سبت',
        RecurrenceRule.weekly([DateTime.saturday]),
      );
    });

    test('كل يوم سبت is the same rule', () {
      expectRule(
        'كل يوم سبت',
        RecurrenceRule.weekly([DateTime.saturday]),
      );
    });

    test('كل أسبوعين is every other week', () {
      expectRule(
        'كل أسبوعين',
        RecurrenceRule.everyNDays(14),
      );
    });

    test('كل شهر is monthly', () {
      expectRule('كل شهر', RecurrenceRule.monthly(24));
    });

    test('كل شهرين is every two months', () {
      expectRule('كل شهرين', RecurrenceRule.everyNMonths(2));
    });

    test('كل 3 شهور is every three months', () {
      expectRule('كل 3 شهور', RecurrenceRule.everyNMonths(3));
    });

    test('كل ٣ شهور reads the Arabic-Indic digit', () {
      expectRule('كل ٣ شهور', RecurrenceRule.everyNMonths(3));
    });

    test('كل 3 أشهر is the same rule', () {
      expectRule('كل 3 أشهر', RecurrenceRule.everyNMonths(3));
    });

    test('a month interval leaves the title clean', () {
      final r = parse('مراجعة الحسابات كل شهرين');
      expect(r.recurrence, RecurrenceRule.everyNMonths(2));
      expect(r.cleanTitle, 'مراجعة الحسابات');
    });

    test('كل شهر is still monthly, not a month interval', () {
      expectRule('كل شهر', RecurrenceRule.monthly(24));
    });

    test('كل 3 أيام is every three days', () {
      expectRule(
        'كل 3 أيام',
        RecurrenceRule.everyNDays(3),
      );
    });

    test('كل ٣ أيام reads the Arabic-Indic digit', () {
      expectRule(
        'كل ٣ أيام',
        RecurrenceRule.everyNDays(3),
      );
    });

    test('كل يوم الساعة 5 العصر is a daily rule and a time', () {
      final r = parse('مهمة كل يوم الساعة 5 العصر');
      expect(r.recurrence, RecurrenceRule.daily);
      expect(r.time, '17:00');
      expect(r.cleanTitle, 'مهمة');
    });
  });

  group('combinations', () {
    test('«مراجعة الفصل التاني بكرة 5 العصر»', () {
      final r = parse('مراجعة الفصل التاني بكرة 5 العصر');
      expect(r.cleanTitle, 'مراجعة الفصل التاني');
      expect(r.date, '2026-12-25');
      expect(r.time, '17:00');
      expect(r.recurrence, isNull);
      expect(r.facts.map((f) => f.kind), [
        QuickAddFactKind.date,
        QuickAddFactKind.time,
      ]);
    });

    test('«مكالمة مع أحمد السبت الجاي 11 بالليل»', () {
      final r = parse('مكالمة مع أحمد السبت الجاي 11 بالليل');
      expect(r.cleanTitle, 'مكالمة مع أحمد');
      expect(r.date, '2026-12-26');
      expect(r.time, '23:00');
    });

    test('«تمرين كل يوم الصبح» keeps الصبح: no hour was said', () {
      // Decision 4: «الصبح» with no number is not a time. A default hour would
      // be invented, so the word stays in the title and no chip appears.
      final r = parse('تمرين كل يوم الصبح');
      expect(r.recurrence, RecurrenceRule.daily);
      expect(r.time, isNull);
      expect(r.cleanTitle, 'تمرين الصبح');
    });
  });

  group('the important half: what it refuses to guess', () {
    test('«خلصت التقرير» has nothing to consume', () {
      final r = parse('خلصت التقرير');
      expect(r.hasFacts, isFalse);
      expect(r.cleanTitle, 'خلصت التقرير');
    });

    test('«اجتماع 5» leaves the 5 alone', () {
      final r = parse('اجتماع 5');
      expect(r.time, isNull);
      expect(r.date, isNull);
      expect(r.cleanTitle, 'اجتماع 5');
    });

    test('«الشغل بكرة» keeps the word and takes the date', () {
      final r = parse('الشغل بكرة');
      expect(r.date, '2026-12-25');
      expect(r.cleanTitle, 'الشغل');
    });

    test('«بعد شوية» means nothing it can be sure of', () {
      final r = parse('بعد شوية');
      expect(r.hasFacts, isFalse);
      expect(r.cleanTitle, 'بعد شوية');
    });

    test('a number inside a word is not a time', () {
      final r = parse('الفصل 2');
      expect(r.time, isNull);
      expect(r.cleanTitle, 'الفصل 2');
    });

    test('two dates: the first wins and the second stays visible', () {
      final r = parse('مهمة بكرة وبعد بكرة');
      expect(r.date, '2026-12-25');
      expect(r.facts, hasLength(1));
      expect(r.cleanTitle, 'مهمة وبعد بكرة');
    });

    test('an empty string has no facts and an empty title', () {
      final r = parse('');
      expect(r.hasFacts, isFalse);
      expect(r.cleanTitle, '');
    });

    test('an emoji-only line has no facts', () {
      final r = parse('🔥🔥');
      expect(r.hasFacts, isFalse);
      expect(r.cleanTitle, '🔥🔥');
    });

    test('a bare «كل» or «بعد» consumes nothing', () {
      expect(parse('كل').hasFacts, isFalse);
      expect(parse('بعد').hasFacts, isFalse);
      expect(parse('كل حاجة').hasFacts, isFalse);
    });
  });

  group('the invariant, over every case above', () {
    final inputs = [
      'مراجعة الفصل التاني بكرة 5 العصر',
      'مكالمة مع أحمد السبت الجاي 11 بالليل',
      'تمرين كل يوم الصبح',
      'مهمة كل يوم الساعة 5 العصر',
      'خلصت التقرير',
      'اجتماع 5',
      'الشغل بكرة',
      'بعد شوية',
      'بكرة وبعد بكرة',
      'مهمة بعد ٣ ساعات',
      'مهمة ٢٥/١٢ الساعة ٧ المغرب',
      'حاجة كل أسبوعين بعد أسبوعين',
      'بكــرة مهمة',
      'مهمة غَداً',
      'مهمة بعد أسبوع',
      '   مهمة   بكرة   ',
      '',
      '🔥',
    ];
    for (final input in inputs) {
      test('reconstructs «$input»', () => expectInvariant(input));
    }
  });

  group('digits, tatweel and diacritics reach the same rules', () {
    test('Arabic-Indic, Persian and Latin digits are the same number', () {
      expect(parse('مهمة ٥ العصر').time, '17:00');
      expect(parse('مهمة ۵ العصر').time, '17:00');
      expect(parse('مهمة 5 العصر').time, '17:00');
    });

    test('tatweel inside a keyword does not hide it', () {
      final r = parse('مهمة بكــرة');
      expect(r.date, '2026-12-25');
      expect(r.cleanTitle, 'مهمة');
      // The chip keeps the letters the user typed, tatweel included.
      expect(r.facts.single.sourceText, 'بكــرة');
    });

    test('a diacriticised «غَداً» is still tomorrow', () {
      expect(parse('مهمة غَداً').date, '2026-12-25');
    });

    test('«أسبوع» with a hamza reads like «اسبوع»', () {
      expect(parse('مهمة بعد أسبوع').date, '2026-12-31');
    });
  });
}
