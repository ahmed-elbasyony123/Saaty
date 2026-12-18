import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'app_log.dart';
import 'clerk_auth_service.dart';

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
  static Future<WeeklyReflection> generate({
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required AppSettings settings,
  }) async {
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(days: 7));
    final weekEntries = entries.where((e) {
      final dt = DateTime.tryParse(e.date);
      return dt != null && !dt.isBefore(cutoff);
    }).toList();

    // Try Supabase Edge Function (Gemini API) if configured
    final baseUrl = settings.supabaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final anonKey = settings.supabaseAnonKey.trim();
    final token = await ClerkAuthService.instance.sessionToken();
    final canCallCloud = !ClerkAuthService.isConfigured || token != null;
    if (canCallCloud &&
        baseUrl.isNotEmpty &&
        anonKey.isNotEmpty &&
        weekEntries.isNotEmpty) {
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
          }),
        ).timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          return WeeklyReflection(
            headline: data['headline'] as String? ?? 'ملخص أسبوعك الذكي',
            highlights: (data['highlights'] as List<dynamic>? ?? [])
                .map((e) => e.toString())
                .toList(),
            peakInsight: data['peakInsight'] as String? ?? '',
            nextWeekTip: data['nextWeekTip'] as String? ?? '',
            fromCloudAi: true,
          );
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
    final hourScores = <int, List<int>>{};
    for (final e in weekEntries) {
      byCat[e.category] = (byCat[e.category] ?? 0) + 1;
      hourScores.putIfAbsent(e.hour, () => []).add(e.focusScore);
    }

    final topCat = byCat.entries.reduce((a, b) => a.value >= b.value ? a : b);
    int bestHour = weekEntries.first.hour;
    double bestAvg = -1;
    hourScores.forEach((h, scores) {
      final avg = scores.reduce((a, b) => a + b) / scores.length;
      if (avg > bestAvg) {
        bestAvg = avg;
        bestHour = h;
      }
    });

    final highFocusLogs = weekEntries.where((e) => e.focusScore >= 3).take(3).toList();
    final staleGoals = goals.where((g) => g.isStale).toList();

    return WeeklyReflection(
      headline: 'سجّلت ${weekEntries.length} ساعة هذا الأسبوع — أكثرها في "${topCat.key}"',
      highlights: highFocusLogs.isNotEmpty
          ? highFocusLogs
              .map((e) => '${e.mood} ${e.text.length > 55 ? "${e.text.substring(0, 55)}..." : e.text}')
              .toList()
          : ['أكملت ${topCat.value} ساعات في تصنيف ${topCat.key}.'],
      peakInsight:
          'أعلى ذروة لتركيزك كانت حول الساعة ${formatHourArabic(bestHour)} — خصّص هذا الوقت لأصعب مهمة يومياً.',
      nextWeekTip: staleGoals.isNotEmpty
          ? 'الهدف "${staleGoals.first.title}" متوقف منذ أيام؛ ابدأ به بجلسة بومودورو واحدة غداً.'
          : 'حافظ على سلسلتك اليومية واربط كل ساعة بهدف محدد لرفع نسبة الإنجاز.',
      fromCloudAi: false,
    );
  }
}
