import 'dart:io';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';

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
    try {
      final dir = Directory.systemTemp.createTempSync('saaty_export');
      final file = File('${dir.path}/$name.md');
      file.writeAsStringSync(md);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/markdown')],
        subject: '$name.md',
      );
    } catch (_) {
      await Share.share(md, subject: '$name.md');
    }
    return false;
  }
}
