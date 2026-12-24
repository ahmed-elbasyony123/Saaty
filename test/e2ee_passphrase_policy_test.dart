import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/secure_secret_store.dart';
import 'package:saaty_journal/services/e2ee_passphrase_policy.dart';
import 'package:saaty_journal/services/e2ee_passphrase_service.dart';

/// #35: the passphrase policy, and the secret store as its only writer.
void main() {
  group('first setup', () {
    test('succeeds immediately when the account holds no ciphertext', () {
      final plan = E2eePassphrasePolicy.planSetup(
        passphrase: 'longenough',
        anyEncryptedRows: false,
        sampleVerified: false,
      );

      expect(plan.allowed, isTrue);
      expect(plan.kind, E2eePassphrasePlanKind.setup);
    });

    test('refuses a candidate that does not open the account ciphertext', () {
      final plan = E2eePassphrasePolicy.planSetup(
        passphrase: 'longenough',
        anyEncryptedRows: true,
        sampleVerified: false,
      );

      expect(plan.allowed, isFalse);
      expect(plan.reason, isNotEmpty);
    });

    test('accepts the candidate that opened the sample', () {
      final plan = E2eePassphrasePolicy.planSetup(
        passphrase: 'longenough',
        anyEncryptedRows: true,
        sampleVerified: true,
      );

      expect(plan.allowed, isTrue);
    });

    test('refuses an empty or short passphrase', () {
      expect(
        E2eePassphrasePolicy.planSetup(
          passphrase: '',
          anyEncryptedRows: false,
          sampleVerified: false,
        ).allowed,
        isFalse,
      );
      expect(
        E2eePassphrasePolicy.planSetup(
          passphrase: 'short',
          anyEncryptedRows: false,
          sampleVerified: false,
        ).allowed,
        isFalse,
      );
    });
  });

  group('a change', () {
    test('is a plain change: allowed, with nothing to acknowledge', () {
      final plan = E2eePassphrasePolicy.planChange(
        currentPassphrase: 'oldpass1',
        newPassphrase: 'newpass1',
      );

      expect(plan.allowed, isTrue);
      expect(plan.kind, E2eePassphrasePlanKind.change);
      expect(plan.reason, isEmpty);
    });

    test('refuses the same passphrase, an empty one and a short one', () {
      expect(
        E2eePassphrasePolicy.planChange(
          currentPassphrase: 'oldpass1',
          newPassphrase: 'oldpass1',
        ).allowed,
        isFalse,
      );
      expect(
        E2eePassphrasePolicy.planChange(
          currentPassphrase: 'oldpass1',
          newPassphrase: '',
        ).allowed,
        isFalse,
      );
      expect(
        E2eePassphrasePolicy.planChange(
          currentPassphrase: 'oldpass1',
          newPassphrase: 'short',
        ).allowed,
        isFalse,
      );
    });
  });

  group('the secret store is only written past the policy', () {
    late InMemorySecretStore secrets;
    late E2eePassphraseService service;

    setUp(() {
      secrets = InMemorySecretStore();
      service = E2eePassphraseService(secrets);
    });

    test('a refused change writes nothing', () async {
      final plan = E2eePassphrasePolicy.planChange(
        currentPassphrase: 'oldpass1',
        newPassphrase: 'short',
      );

      final applied = await service.applyChange(
        plan: plan,
        newPassphrase: 'short',
      );

      expect(applied, isFalse);
      expect(await service.load(), isEmpty);
    });

    test('a setup plan cannot be replayed through the change writer', () async {
      final plan = E2eePassphrasePolicy.planSetup(
        passphrase: 'longenough',
        anyEncryptedRows: false,
        sampleVerified: false,
      );

      final applied = await service.applyChange(
        plan: plan,
        newPassphrase: 'longenough',
      );

      expect(applied, isFalse);
      expect(await service.load(), isEmpty);
    });

    test('an allowed change is stored and reads back', () async {
      final plan = E2eePassphrasePolicy.planChange(
        currentPassphrase: 'oldpass1',
        newPassphrase: 'newpass1',
      );

      final applied = await service.applyChange(
        plan: plan,
        newPassphrase: 'newpass1',
      );

      expect(applied, isTrue);
      expect(await service.load(), 'newpass1');
    });

    test('a setup write is verified by reading it back', () async {
      expect(await service.saveVerified('longenough'), isTrue);
      expect(await service.load(), 'longenough');
      expect(await service.saveVerified('   '), isFalse);
    });

    test('clearing removes the stored passphrase', () async {
      await service.saveVerified('longenough');

      await service.clear();

      expect(await service.load(), isEmpty);
    });
  });
}
