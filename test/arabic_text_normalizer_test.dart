import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/arabic_text_normalizer.dart';

/// The folding the quick add does before any rule looks at the text (#104).
void main() {
  group('digits', () {
    test('Arabic-Indic digits become ASCII', () {
      expect(normalizeArabic('٥ العصر').text, '5 العصر');
      expect(normalizeArabic('٢٥/١٢').text, '25/12');
    });

    test('Persian digits become ASCII', () {
      expect(normalizeArabic('۵ العصر').text, '5 العصر');
      expect(normalizeArabic('۱۳').text, '13');
    });

    test('the two sets and Latin digits mix in one string', () {
      expect(normalizeArabic('كل ٣ أيام بعد ٤').text, 'كل 3 ايام بعد 4');
      expect(normalizeArabic('5 و٥ و۵').text, '5 و5 و5');
    });
  });

  group('marks', () {
    test('tatweel is dropped', () {
      expect(normalizeArabic('بكــرة').text, 'بكره');
      expect(normalizeArabic('مـــهمة').text, 'مهمه');
    });

    test('diacritics are dropped', () {
      expect(normalizeArabic('غَداً').text, 'غدا');
      expect(normalizeArabic('كِتاب').text, 'كتاب');
    });

    test('a Quranic mark is dropped too', () {
      expect(normalizeArabic('ذَٰلِك').text, 'ذلك');
    });
  });

  group('letters', () {
    test('the hamza forms fold to alef', () {
      expect(normalizeArabic('أسبوع').text, 'اسبوع');
      expect(normalizeArabic('إضافة').text, 'اضافه');
      expect(normalizeArabic('آخر').text, 'اخر');
    });

    test('teh marbuta folds to heh, alef maqsura to yeh', () {
      expect(normalizeArabic('بكرة').text, 'بكره');
      expect(normalizeArabic('الجمعة').text, 'الجمعه');
      expect(normalizeArabic('على').text, 'علي');
    });
  });

  group('the map back to the original text', () {
    test('a match maps to the characters the user actually typed', () {
      const input = 'مهمة بكــرة';
      final normalized = normalizeArabic(input);
      final start = normalized.text.indexOf('بكره');
      final end = start + 'بكره'.length;
      expect(input.substring(normalized.originalStart(start),
          normalized.originalEnd(end)), 'بكــرة');
    });

    test('a diacritic inside the phrase is covered by the span', () {
      const input = 'مهمة كِتاب';
      final normalized = normalizeArabic(input);
      final start = normalized.text.indexOf('كتاب');
      final end = start + 'كتاب'.length;
      expect(input.substring(normalized.originalStart(start),
          normalized.originalEnd(end)), 'كِتاب');
    });

    test('folding a digit keeps the index of that digit', () {
      final normalized = normalizeArabic('٥');
      expect(normalized.originalIndex(0), 0);
      expect(normalized.originalEnd(1), 1);
    });

    test('the text is untouched when there is nothing to fold', () {
      expect(normalizeArabic('مراجعة الفصل').text, 'مراجعه الفصل');
      expect(normalizeArabic('').text, '');
      expect(normalizeArabic('🔥').text, '🔥');
    });
  });
}
