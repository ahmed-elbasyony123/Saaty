import '../../models/app_models.dart';
import '../../models/date_keys.dart';
import '../../platform/platform.dart';
import '../app_session_state.dart';
import '../session_hooks.dart';

/// Owns the countdown list: adding, editing and removing a date the user is
/// counting down to (#101).
///
/// The same shape as the goal actions: the store is written first and the list
/// is republished from it, so the screen never shows a row the database does
/// not hold. A countdown carries no reminder; it is a display.
class CountdownController {
  CountdownController({
    required this.dependencies,
    required this.state,
    required this.hooks,
  });

  final AppDependencies dependencies;
  final AppSessionState state;
  final SessionHooks hooks;

  /// How many rows the home card shows before it counts the rest instead of
  /// growing. A list of ten is a second goals screen, not a card.
  static const int visibleCount = 3;

  List<Countdown> get all => state.countdowns;

  /// The rows the card shows, nearest first.
  List<Countdown> visible({DateTime? now}) {
    final sorted = sortCountdownsForDisplay(all, now: now);
    return sorted.take(visibleCount).toList();
  }

  /// How many rows the card is not showing.
  int hiddenCount({DateTime? now}) {
    final total = sortCountdownsForDisplay(all, now: now).length;
    return total > visibleCount ? total - visibleCount : 0;
  }

  Future<void> reload() async {
    state.countdowns = await dependencies.data.getAllCountdowns();
    hooks.onChanged();
  }

  /// Adds or edits a countdown. Returns false when the input cannot be stored:
  /// a countdown with no title or an unreadable date is not a row.
  Future<bool> save(
    Countdown? existing,
    String title,
    String date,
    String? emoji,
  ) async {
    final trimmedTitle = title.trim();
    final dateKey = date.trim();
    if (trimmedTitle.isEmpty) return false;
    if (dateKeyToUtc(dateKey) == null) return false;
    final trimmedEmoji = (emoji ?? '').trim();
    final next = existing == null
        ? Countdown(
            id: 'c_${DateTime.now().microsecondsSinceEpoch}',
            title: trimmedTitle,
            date: dateKey,
            emoji: trimmedEmoji.isEmpty ? null : trimmedEmoji,
            position: all.length,
          )
        : existing.copyWith(
            title: trimmedTitle,
            date: dateKey,
            emoji: trimmedEmoji.isEmpty ? null : trimmedEmoji,
            clearEmoji: trimmedEmoji.isEmpty,
          );
    await dependencies.data.upsertCountdown(next);
    await reload();
    hooks.scheduleCloudSync();
    return true;
  }

  /// Tombstones the row, so the delete travels to the other devices.
  Future<void> delete(String id) async {
    await dependencies.data.deleteCountdown(id);
    await reload();
    hooks.scheduleCloudSync();
  }
}
