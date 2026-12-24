import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import '../models/signal_coverage.dart';
import 'app_log.dart';
import 'clerk_auth_service.dart';
import 'health_coach_service.dart';

class WeeklyReflection {
  final String headline;
  final List<String> highlights;
  final String peakInsight;
  final String nextWeekTip;
  final bool fromCloudAi;

  WeeklyReflection({
    required this.headline,
    required this.highlights,
    required this.peakInsight,
    required this.nextWeekTip,
    required this.fromCloudAi,
  });
}

class AiReflectionService {
  /// The cloud model needs real data before it is asked to find a peak: one
  /// row is an anecdote, and a model handed an anecdote invents the rest.
  static const int minEntriesForCloud = 5;
  static const int minDaysForCloud = 3;

  static Future<WeeklyReflection> generate({
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required AppSettings settings,
  }) async {
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(days: 7));
    final weekEntries = entries.where((e) {
      if (e.isDeleted) return false;
      final dt = DateTime.tryParse(e.date);
      return dt != null && !dt.isBefore(cutoff);
    }).toList();
    final weekDays = weekEntries.map((e) => e.date).toSet().length;
    final enoughForCloud = weekEntries.length >= minEntriesForCloud &&
        weekDays >= minDaysForCloud;

    // Try Supabase Edge Function (Gemini API) if configured
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    final token = await ClerkAuthService.instance.sessionToken();
    final canCallCloud = !ClerkAuthService.isConfigured || token != null;
    if (canCallCloud &&
        baseUrl.isNotEmpty &&
        anonKey.isNotEmpty &&
        enoughForCloud) {
      try {
        final res = await http.post(
          Uri.parse('$baseUrl/functions/v1/weekly-reflection'),
          headers: settings.supabaseHeaders(accessToken: token),
          body: jsonEncode({
            'entries': weekEntries
                .map((e) => {
                      'date': e.date,
                      'hour': e.hour,
                      'category': e.category,
                      'mood': e.mood,
                      'text': e.text,
                    })
                .toList(),
            'goals': goals
                .map((g) => {
                      'title': g.title,
                      'progress': g.progressPercent,
                    })
                .toList(),
            // The prompt is told how thin the data is, and the response is
            // checked against these numbers before it is shown.
            'coverage': {
              'entries': weekEntries.length,
              'days': weekDays,
              'windowDays': 7,
            },
          }),
        ).timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final headline = (data['headline'] as String? ?? '').trim();
          final highlights = (data['highlights'] as List<dynamic>? ?? [])
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
          final peakInsight = (data['peakInsight'] as String? ?? '').trim();
          final nextWeekTip = (data['nextWeekTip'] as String? ?? '').trim();
          // A response that says nothing usable is not shown; the local
          // reflection is honest by construction.
          if (headline.isNotEmpty || highlights.isNotEmpty) {
            return WeeklyReflection(
              headline: headline.isEmpty ? 'ملخص أسبوعك' : headline,
              highlights: highlights,
              peakInsight: peakInsight,
              nextWeekTip: nextWeekTip,
              fromCloudAi: true,
            );
          }
        }
      } catch (e, st) {
        logError('weeklyReflection', e, st);
        // Fall back seamlessly to local smart analyzer
      }
    }

    return _buildLocalSmartReflection(weekEntries, goals);
  }

  static WeeklyReflection _buildLocalSmartReflection(
    List<JournalEntry> weekEntries,
    List<Goal> goals,
  ) {
    if (weekEntries.isEmpty) {
      return WeeklyReflection(
        headline: 'ابدأ بتوثيق ساعاتك هذا الأسبوع',
        highlights: const [
          'سجّل 3 ساعات يومياً على الأقل لفتح تحليل الطاقة والتركيز.',
        ],
        peakInsight: 'لا توجد ساعات كافية بعد لتحديد وقت ذروة تركيزك.',
        nextWeekTip: 'فعّل إشعار الرد السريع لتسجيل ساعتك في أقل من 10 ثوانٍ.',
        fromCloudAi: false,
      );
    }

    final byCat = <String, int>{};
    final slots = <String>{};
    for (final e in weekEntries) {
      byCat[e.category] = (byCat[e.category] ?? 0) + 1;
      slots.add('${e.date}#${e.hour}');
    }
    final coverage = SignalCoverage.from(
      entries: weekEntries,
      healthLogs: const [],
      windowDays: 7,
    );

    final sortedCats = byCat.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    final tied = sortedCats.length > 1 && sortedCats[1].value == sortedCats[0].value;
    final topCat = sortedCats.first;

    final highFocusLogs = weekEntries
        .where((e) => (e.focusScore ?? 0) >= 3)
        .take(3)
        .toList();
    final staleGoals = goals.where((g) => g.isStale).toList();

    return WeeklyReflection(
      headline: tied
          ? 'سجّلت ${slots.length} ساعة هذا الأسبوع'
          : 'سجّلت ${slots.length} ساعة هذا الأسبوع — أكثرها في "${topCat.key}"',
      highlights: highFocusLogs.isNotEmpty
          ? highFocusLogs
              .map((e) => '${e.mood ?? ''} ${e.text.length > 55 ? "${e.text.substring(0, 55)}..." : e.text}'.trim())
              .toList()
          : ['أكملت ${topCat.value} ساعة مسجّلة في تصنيف ${topCat.key}.'],
      peakInsight: HealthCoachService.peakHourInsight(
        entries: weekEntries,
        coverage: coverage,
      ),
      nextWeekTip: staleGoals.isNotEmpty
          ? 'الهدف "${staleGoals.first.title}" متوقف منذ ${staleGoals.first.staleDays} أيام؛ ابدأ به بجلسة بومودورو واحدة غداً.'
          : 'حافظ على سلسلتك اليومية واربط كل ساعة بهدف محدد لرفع نسبة الإنجاز.',
      fromCloudAi: false,
    );
  }
}
