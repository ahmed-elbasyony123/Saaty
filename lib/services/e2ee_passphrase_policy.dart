/// Which flow a passphrase plan belongs to.
enum E2eePassphrasePlanKind {
  /// First setup: there is no passphrase in the secret store yet.
  setup,

  /// A change from one passphrase to another.
  change,
}

/// What a passphrase setup or change would do, decided before the secret is
/// written (#35).
class E2eePassphrasePlan {
  const E2eePassphrasePlan({
    required this.kind,
    required this.allowed,
    required this.reason,
  });

  final E2eePassphrasePlanKind kind;

  /// False when the request must not reach the secret store.
  final bool allowed;

  /// Why it was refused, in the words the dialog shows. Empty when allowed.
  final String reason;
}

/// The result of a setup or change attempt, as the dialog receives it.
enum E2eePassphraseOutcomeStatus { applied, rejected }

class E2eePassphraseOutcome {
  const E2eePassphraseOutcome({required this.status, required this.message});

  const E2eePassphraseOutcome.applied(this.message)
      : status = E2eePassphraseOutcomeStatus.applied;

  const E2eePassphraseOutcome.rejected(this.message)
      : status = E2eePassphraseOutcomeStatus.rejected;

  final E2eePassphraseOutcomeStatus status;
  final String message;

  bool get applied => status == E2eePassphraseOutcomeStatus.applied;
  bool get rejected => status == E2eePassphraseOutcomeStatus.rejected;
}

/// The rules for setting and changing the E2EE passphrase.
class E2eePassphrasePolicy {
  const E2eePassphrasePolicy._();

  /// Eight characters is the floor. The passphrase is the only thing between
  /// the cloud copy and anyone who can read it, and there is no recovery.
  static const int minLength = 8;

  /// The passphrase a device should adopt as its own, for the first time.
  ///
  /// [anyEncryptedRows] and [sampleVerified] come from the remote check: when
  /// the account already holds ciphertext, the candidate has to open a sample
  /// of it, otherwise the device would enable E2EE and then be unable to read
  /// its own data. With no encrypted rows there is nothing to verify and the
  /// setup succeeds immediately.
  static E2eePassphrasePlan planSetup({
    required String passphrase,
    required bool anyEncryptedRows,
    required bool sampleVerified,
  }) {
    final value = passphrase.trim();
    if (value.isEmpty) {
      return _refuse(E2eePassphrasePlanKind.setup, 'اكتب كلمة مرور التشفير الأول.');
    }
    if (value.length < minLength) {
      return _refuse(
        E2eePassphrasePlanKind.setup,
        'كلمة المرور لازم تكون $minLength حروف على الأقل.',
      );
    }
    if (anyEncryptedRows && !sampleVerified) {
      return _refuse(
        E2eePassphrasePlanKind.setup,
        'كلمة المرور دي مش بتفتح السجلات المشفّرة الموجودة في حسابك. '
        'لو عندك كلمة قديمة، اكتبها هي.',
      );
    }
    return const E2eePassphrasePlan(
      kind: E2eePassphrasePlanKind.setup,
      allowed: true,
      reason: '',
    );
  }

  /// A change from the passphrase in use to a new one.
  ///
  /// A change is a plain change: nothing is re-encrypted, so the rows already
  /// encrypted with the old passphrase stay on it. That is deliberate while
  /// there is no stored data worth migrating; the warning that used to surround
  /// it comes back when there is data to strand.
  static E2eePassphrasePlan planChange({
    required String currentPassphrase,
    required String newPassphrase,
  }) {
    final current = currentPassphrase.trim();
    final next = newPassphrase.trim();
    if (current.isEmpty) {
      return _refuse(
        E2eePassphrasePlanKind.change,
        'اكتب كلمة المرور الحالية الأول.',
      );
    }
    if (next.isEmpty) {
      return _refuse(E2eePassphrasePlanKind.change, 'اكتب كلمة المرور الجديدة.');
    }
    if (next.length < minLength) {
      return _refuse(
        E2eePassphrasePlanKind.change,
        'كلمة المرور الجديدة لازم تكون $minLength حروف على الأقل.',
      );
    }
    if (next == current) {
      return _refuse(
        E2eePassphrasePlanKind.change,
        'كلمة المرور الجديدة هي نفس الكلمة الحالية.',
      );
    }
    return const E2eePassphrasePlan(
      kind: E2eePassphrasePlanKind.change,
      allowed: true,
      reason: '',
    );
  }

  static E2eePassphrasePlan _refuse(
    E2eePassphrasePlanKind kind,
    String reason,
  ) =>
      E2eePassphrasePlan(kind: kind, allowed: false, reason: reason);
}
