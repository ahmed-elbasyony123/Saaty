import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';

/// A number and its Arabic unit stay one token (#170).
///
/// A line that wrapped between "76" and "د" was the visible symptom; the cause
/// was an ASCII space in the string. The pair is now joined with a no-break
/// space and wrapped in a Unicode isolate.
void main() {
  const noBreakSpace = '\u00a0';
  const fsi = '\u2068';
  const pdi = '\u2069';

  group('countWithUnit', () {
    test('joins the number and the unit with a no-break space', () {
      final text = countWithUnit(76, 'د');
      expect(text.contains(noBreakSpace), isTrue);
      expect(text.contains('76 د'), isFalse, reason: 'no breakable space');
    });

    test('wraps the pair in a directional isolate', () {
      final text = countWithUnit(76, 'د');
      expect(text.startsWith(fsi), isTrue);
      expect(text.endsWith(pdi), isTrue);
    });

    test('keeps a Latin unit as stable as an Arabic one', () {
      expect(countWithUnit(12, 'XP'), contains(noBreakSpace));
    });
  });

  group('formatDurationMinutesArabic', () {
    test('minutes only', () {
      final text = formatDurationMinutesArabic(25);
      expect(text.contains('25$noBreakSpaceد'), isTrue);
      expect(text.contains('25 د'), isFalse);
    });

    test('whole hours', () {
      expect(formatDurationMinutesArabic(120).contains('2$noBreakSpaceس'), isTrue);
    });

    test('hours and minutes keep both pairs unbreakable', () {
      final text = formatDurationMinutesArabic(76);
      expect(text.contains('1$noBreakSpaceس'), isTrue);
      expect(text.contains('16$noBreakSpaceد'), isTrue);
      expect(text.contains(' د'), isFalse);
    });
  });

  test('no UI string puts a breakable space between a number and its unit', () {
    // The sweep that fixed the history card also covers the other surfaces; a
    // new literal with an ASCII space would bring the bug straight back.
    final offenders = <String>[];
    final pattern = RegExp(
      r'(\$\{[^}\n]+\}|\$[A-Za-z_][A-Za-z0-9_]*) (د|دقيقة|س|ساعة|ساعات|يوم|أيام)'
      r'(?![A-Za-z\u0600-\u06FF])',
    );
    for (final entity in _dartFiles()) {
      final source = entity.readAsStringSync();
      for (final match in pattern.allMatches(source)) {
        offenders.add('${entity.path}: ${match.group(0)}');
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}

Iterable<File> _dartFiles() {
  final dir = Directory('lib');
  return dir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
}
