import '../models/app_models.dart';

/// What a sign-out would throw away, measured before it happens (#35).
class SignOutPlan {
  const SignOutPlan({
    required this.unsyncedEntries,
    required this.unsyncedSessions,
    required this.unsyncedGoals,
  });

  static const SignOutPlan empty = SignOutPlan(
    unsyncedEntries: 0,
    unsyncedSessions: 0,
    unsyncedGoals: 0,
  );

  final int unsyncedEntries;
  final int unsyncedSessions;
  final int unsyncedGoals;

  int get unsyncedTotal => unsyncedEntries + unsyncedSessions + unsyncedGoals;

  /// True when signing out would lose work that never reached the cloud.
  bool get needsWarning => unsyncedTotal > 0;

  /// The line the confirmation dialog shows, and the snack after the fact.
  String get warningMessage {
    final parts = <String>[
      if (unsyncedEntries > 0)
        '$unsyncedEntries ${unsyncedEntries == 1 ? 'سجل' : 'سجلات'}',
      if (unsyncedSessions > 0)
        '$unsyncedSessions ${unsyncedSessions == 1 ? 'جلسة تركيز' : 'جلسات تركيز'}',
      if (unsyncedGoals > 0)
        '$unsyncedGoals ${unsyncedGoals == 1 ? 'هدف' : 'أهداف'}',
    ];
    if (parts.isEmpty) {
      return 'كل حاجة متزامنة مع السحابة. تسجيل الخروج هيمسح نسخة الجهاز بس، '
          'والسحابة هتفضل زي ما هي.';
    }
    return 'فيه ${parts.join(' و')} على الجهاز لسه ما وصلوش للسحابة. '
        'تسجيل الخروج هيمسحهم من الجهاز نهائياً، ومش هترجعهم تاني.';
  }
}

/// The rules for leaving an account (#35).
///
/// Signing out has to isolate the device: the next account that signs in must
/// never be able to read, or upload, rows that belong to the previous one. The
/// plan exists so the user hears about unsynced work before it is discarded.
class SignOutPolicy {
  const SignOutPolicy._();

  /// Rows whose stamp is newer than the last successful sync are the ones a
  /// sign-out would lose. A device that never synced counts every row, which
  /// is the safe direction to be wrong in.
  static SignOutPlan plan({
    required List<JournalEntry> entries,
    required List<PomodoroSession> sessions,
    required List<Goal> goals,
    required int lastCloudSyncAt,
  }) {
    int changed(int updatedAt) =>
        lastCloudSyncAt <= 0 || updatedAt > lastCloudSyncAt ? 1 : 0;

    return SignOutPlan(
      unsyncedEntries: entries
          .where((e) => !e.isDeleted)
          .fold<int>(0, (sum, e) => sum + changed(e.updatedAt)),
      unsyncedSessions: sessions
          .where((s) => !s.isDeleted)
          .fold<int>(0, (sum, s) => sum + changed(s.updatedAt)),
      unsyncedGoals: goals
          .where((g) => !g.isDeleted)
          .fold<int>(0, (sum, g) => sum + changed(g.updatedAt)),
    );
  }
}
