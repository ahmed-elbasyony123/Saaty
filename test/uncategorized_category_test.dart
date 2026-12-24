import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/signal_coverage.dart';
import 'package:saaty_journal/services/ai_autopilot_service.dart';
import 'package:saaty_journal/services/taxonomy_service.dart';

JournalEntry _entry({
  String id = 'e1',
  String date = '2026-01-05',
  int hour = 9,
  String category = TaxonomyService.uncategorized,
  String? mood = '🔥',
}) =>
    JournalEntry(
      id: id,
      date: date,
      hour: hour,
      text: 'شغل',
      category: category,
      mood: mood,
      updatedAt: 100,
    );

void main() {
  group('classifyText does not claim a category it does not know', () {
    test('text with no signal is uncategorised, not work', () {
      final auto = AiAutoPilotService.classifyText('كلام عابر', const []);
      expect(auto.category, TaxonomyService.uncategorized);
    });

    test('text with a signal is still classified', () {
      expect(
        AiAutoPilotService.classifyText('ذاكرت فصل جديد', const []).category,
        'دراسة',
      );
      expect(
        AiAutoPilotService.classifyText('اجتماع مع العميل', const []).category,
        'عمل',
      );
    });
  });

  group('the uncategorised category is a real member', () {
    test('it ships with the defaults', () {
      final names = TaxonomyService.defaultCategories.map((c) => c.name);
      expect(names, contains(TaxonomyService.uncategorized));
    });

    test('a saved list that predates it gets it added', () {
      final stored = TaxonomyService.defaultCategories
          .where((c) => c.name != TaxonomyService.uncategorized)
          .toList();
      final merged = TaxonomyService.withBuiltIns(stored);
      expect(
        merged.map((c) => c.name),
        contains(TaxonomyService.uncategorized),
      );
      expect(merged.length, stored.length + 1);
    });

    test('a saved list that has it is left alone', () {
      final stored = List.of(TaxonomyService.defaultCategories);
      final merged = TaxonomyService.withBuiltIns(stored);
      expect(merged.length, stored.length);
    });
  });

  group('it is never counted as work', () {
    test('it is not a focus category', () {
      expect(
        kFocusCategories.contains(TaxonomyService.uncategorized),
        isFalse,
      );
    });

    test('uncategorised hours do not reach the burnout work-day count', () {
      final coverage = SignalCoverage.from(
        entries: [
          _entry(id: 'a'),
          _entry(id: 'b', date: '2026-01-06'),
        ],
        healthLogs: const [],
        now: DateTime(2026, 1, 7),
      );
      expect(coverage.workStudyDays, 0);
      expect(coverage.workStudyEntries, 0);
    });

    test('a real work hour still counts', () {
      final coverage = SignalCoverage.from(
        entries: [_entry(id: 'a', category: 'عمل')],
        healthLogs: const [],
        now: DateTime(2026, 1, 7),
      );
      expect(coverage.workStudyDays, 1);
    });
  });
}
