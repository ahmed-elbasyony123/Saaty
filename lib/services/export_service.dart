import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';

/// What the Obsidian export actually did (#37).
///
/// The caller shows a message per outcome, so "sent to Obsidian", "saved a
/// file" and "you closed the dialog" are never reported as the same thing.
enum ObsidianExportOutcome {
  /// The `obsidian://new` hand-off was accepted by the OS.
  opened,

  /// The hand-off failed and the note was written through the Save dialog.
  savedToFile,

  /// The hand-off failed and the Save dialog was dismissed. Nothing written.
  cancelled,
}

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
        final moodPart =
            (e.mood != null && e.mood!.trim().isNotEmpty) ? ' ${e.mood}' : '';
        buf.writeln(
          '- **${formatHourArabic(e.hour)}** `[${e.category}]`$moodPart — ${e.text}',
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

  /// Opens today's note in Obsidian, falling back to a native Save File dialog
  /// for `saaty-<dateKey>.md` (#37).
  ///
  /// [openUri] is the seam a unit test uses to stand in for the OS hand-off.
  static Future<ObsidianExportOutcome> sendToObsidian({
    required String dateKey,
    required List<JournalEntry> entries,
    required List<Goal> goals,
    required int streakDays,
    Future<bool> Function(Uri uri)? openUri,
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
      opened = await (openUri ?? _openExternal)(uri);
    } catch (_) {
      opened = false;
    }
    if (opened) return ObsidianExportOutcome.opened;

    final files = AppDependencies.current.files;
    final savedPath = await files.saveTextFile(
      suggestedName: '$name.md',
      content: md,
      mimeType: 'text/markdown',
      allowedExtensions: const ['md'],
    );
    if (savedPath != null) return ObsidianExportOutcome.savedToFile;

    if (!AppDependencies.current.capabilities.isDesktop) {
      // Mobile has no Save dialog, so the share sheet is the only way the
      // export can still leave the app instead of being dropped.
      await files.shareText(md, subject: '$name.md');
    }
    return ObsidianExportOutcome.cancelled;
  }

  static Future<bool> _openExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}
