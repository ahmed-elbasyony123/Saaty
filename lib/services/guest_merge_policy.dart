/// What a sign-in should do with the rows this device already holds.
enum GuestMergeAction {
  /// Nothing local to carry over: pull the account's rows and be done.
  pullOnly,

  /// The rows belong to this device's guest session. They merge up through
  /// the normal last-write-wins sync, so a guest's work reaches the account.
  mergeGuestRows,

  /// The rows belong to a different account. They are already in that
  /// account's cloud copy, so the device clears them before pulling, which is
  /// the same isolation a sign-out does.
  clearThenPull,

  /// The rows belong to a different account and some never reached the cloud.
  /// Nothing is uploaded (that would move one account's data into another)
  /// and nothing is deleted (that would lose it): the user has to sign back in
  /// as the first account and sync, or clear the device on purpose.
  holdLocalRows,
}

class GuestMergeDecision {
  const GuestMergeDecision(this.action, {this.reason = ''});

  final GuestMergeAction action;

  /// The line the coordinator reports, in the words the snack shows.
  final String reason;

  bool get blocksSync => action == GuestMergeAction.holdLocalRows;

  bool get clearsLocalRows => action == GuestMergeAction.clearThenPull;

  bool get uploadsLocalRows => action == GuestMergeAction.mergeGuestRows;
}

/// The rules for the first sign-in on a device (#35).
///
/// A device that has never been bound to a Clerk account signs in as a guest:
/// its rows are the user's own work and merging them up is the whole point of
/// signing in. A device that was bound to another account is a different
/// story: those rows are that account's, and carrying them into the new
/// account would leak one user's journal into another's.
class GuestMergePolicy {
  const GuestMergePolicy._();

  /// The id the app generates for an offline install (`u_<hex>`) marks a
  /// guest. A Clerk subject always starts with `user_`.
  static const String guestIdPrefix = 'u_';

  static bool isGuestSyncId(String syncUserId) {
    final id = syncUserId.trim();
    return id.isEmpty || id.startsWith(guestIdPrefix);
  }

  static GuestMergeDecision decide({
    required bool wasGuest,
    required bool accountChanged,
    required bool localHasRows,
    required bool localHasUnsyncedChanges,
  }) {
    if (accountChanged && !wasGuest) {
      if (!localHasRows) {
        return const GuestMergeDecision(GuestMergeAction.pullOnly);
      }
      if (localHasUnsyncedChanges) {
        return const GuestMergeDecision(
          GuestMergeAction.holdLocalRows,
          reason: 'في الجهاز سجلات حساب تاني لسه ما اتزامنتش. '
              'ارجع سجّل دخول بالحساب الأول وزامن، أو امسح بيانات الجهاز من الإعدادات.',
        );
      }
      return const GuestMergeDecision(
        GuestMergeAction.clearThenPull,
        reason: 'سجلات الحساب السابق اتمسحت من الجهاز بعد ما تأكد إنها متزامنة.',
      );
    }
    if (!localHasRows) {
      return const GuestMergeDecision(GuestMergeAction.pullOnly);
    }
    return const GuestMergeDecision(GuestMergeAction.mergeGuestRows);
  }
}
