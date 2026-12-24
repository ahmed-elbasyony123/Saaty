import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/services/guest_merge_policy.dart';

/// #35: the first sign-in from guest state.
void main() {
  group('reading a sync id', () {
    test('an id the app generated for an offline install is a guest', () {
      expect(GuestMergePolicy.isGuestSyncId('u_9f2c1a'), isTrue);
      expect(GuestMergePolicy.isGuestSyncId(''), isTrue);
    });

    test('a Clerk subject is not a guest', () {
      expect(GuestMergePolicy.isGuestSyncId('user_2abcXYZ'), isFalse);
    });
  });

  group('the first sign-in', () {
    test('a guest with local rows merges them up', () {
      final decision = GuestMergePolicy.decide(
        wasGuest: true,
        accountChanged: false,
        localHasRows: true,
        localHasUnsyncedChanges: true,
      );

      expect(decision.action, GuestMergeAction.mergeGuestRows);
      expect(decision.uploadsLocalRows, isTrue);
      expect(decision.blocksSync, isFalse);
    });

    test('a guest with nothing local just pulls', () {
      final decision = GuestMergePolicy.decide(
        wasGuest: true,
        accountChanged: false,
        localHasRows: false,
        localHasUnsyncedChanges: false,
      );

      expect(decision.action, GuestMergeAction.pullOnly);
      expect(decision.uploadsLocalRows, isFalse);
    });

    test('an account switch never carries the previous account up', () {
      final decision = GuestMergePolicy.decide(
        wasGuest: false,
        accountChanged: true,
        localHasRows: true,
        localHasUnsyncedChanges: false,
      );

      expect(decision.action, GuestMergeAction.clearThenPull);
      expect(decision.uploadsLocalRows, isFalse);
      expect(decision.clearsLocalRows, isTrue);
      expect(decision.reason, isNotEmpty);
    });

    test('an account switch with unsynced work holds instead of guessing', () {
      final decision = GuestMergePolicy.decide(
        wasGuest: false,
        accountChanged: true,
        localHasRows: true,
        localHasUnsyncedChanges: true,
      );

      expect(decision.action, GuestMergeAction.holdLocalRows);
      expect(decision.blocksSync, isTrue);
      expect(decision.clearsLocalRows, isFalse);
      expect(decision.reason, isNotEmpty);
    });

    test('an empty device that switches accounts just pulls', () {
      final decision = GuestMergePolicy.decide(
        wasGuest: false,
        accountChanged: true,
        localHasRows: false,
        localHasUnsyncedChanges: false,
      );

      expect(decision.action, GuestMergeAction.pullOnly);
    });
  });
}
