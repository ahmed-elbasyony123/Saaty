import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';

class ExportService {
  static String buildObsidianMarkdown({
    required String dateKey,
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required int streakDays,
  }) {
    final dayEntries = entries.where((e) => e.date == dateKey).toList()
      ..sort((a, b) => a.hour.compareTo(b.hour));

    final buf = StringBuffer();
    buf.writeln('---');
    buf.writeln('date: $dateKey');
    buf.writeln('tags: [saaty, hourly-journal]');
    buf.writeln('logged_hours: ${dayEntries.length}');
    buf.writeln('streak_days: $streakDays');
    buf.writeln('---');
    buf.writeln();
    buf.writeln('# جورنال ساعتي — $dateKey');
    buf.writeln();
    buf.writeln('## سجل الساعات');
    if (dayEntries.isEmpty) {
      buf.writeln('- لم يتم تسجيل ساعات في هذا اليوم.');
    } else {
      for (final e in dayEntries) {
        buf.writeln(
          '- **${formatHourArabic(e.hour)}** `[${e.category}]` ${e.mood} — ${e.text}',
        );
      }
    }
    buf.writeln();
    buf.writeln('## تقدم الأهداف النشطة');
    for (final g in goals) {
      buf.writeln(
        '- [${g.progressPercent >= 100 ? "x" : " "}] **${g.title}** (${g.progressPercent}% • ${g.loggedHours}/${g.targetHours} ساعة)',
      );
    }
    return buf.toString();
  }

  static Future<bool> sendToObsidian({
    required String dateKey,
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required int streakDays,
  }) async {
    final md = buildObsidianMarkdown(
      dateKey: dateKey,
      entries: entries,
      goals: goals,
      streakDays: streakDays,
    );
    final name = 'saaty-$dateKey';
    final uri = Uri(
      scheme: 'obsidian',
      host: 'new',
      queryParameters: {'name': name, 'content': md},
    );
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (opened) return true;
    final files = AppDependencies.current.files;
    final savedPath = await files.saveTextFile(
      suggestedName: '$name.md',
      content: md,
      mimeType: 'text/markdown',
      allowedExtensions: const ['md'],
    );
    if (savedPath == null && AppDependencies.current.capabilities.isDesktop) {
      // Desktop native Save File dialog lands in #37; avoid silently dropping export.
      await files.shareText(md, subject: '$name.md');
    }
    return false;
  }
}
