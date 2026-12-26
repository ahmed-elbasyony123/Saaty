import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:saaty_journal/platform/clerk_session_directory.dart';
import 'package:saaty_journal/platform/platform_capabilities.dart';
import 'package:saaty_journal/services/clerk_session_persistor.dart';

/// The Clerk session has to survive the process being killed.
///
/// On Android it did not: the folder came from `APPDATA`/`USERPROFILE`/`HOME`,
/// which nothing creates there, and Clerk's own persistor writes inside a timer
/// with no `create(recursive: true)` and no catch, so the write threw where
/// nothing could see it and the next launch was signed out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('saaty_clerk_');
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('directory', () {
    test('on Android the cache lives in the app support directory', () async {
      final dir = await ClerkSessionDirectory.resolve(
        capabilities: const PlatformCapabilities.android(),
        mobileSupport: () async => tmp,
        environment: const {'HOME': '/data'},
      );

      expect(dir.path, p.join(tmp.path, 'clerk'));
      // The old resolution took HOME and produced a desktop path that nothing
      // can create inside an Android sandbox.
      expect(dir.path.contains('.local'), isFalse);
    });

    test('on iOS the same rule applies', () async {
      final dir = await ClerkSessionDirectory.resolve(
        capabilities: const PlatformCapabilities.forTarget(
          targetPlatform: TargetPlatform.iOS,
        ),
        mobileSupport: () async => tmp,
      );
      expect(dir.path, p.join(tmp.path, 'clerk'));
    });

    test('desktop keeps the folder the app already uses', () async {
      final dir = await ClerkSessionDirectory.resolve(
        capabilities: const PlatformCapabilities.windows(),
        environment: const {'APPDATA': r'C:\Users\ahmed\AppData\Roaming'},
      );
      expect(
        dir.path,
        p.join(r'C:\Users\ahmed\AppData\Roaming', 'Saaty', 'Saaty'),
      );
    });
  });

  group('persistor', () {
    test('creates the folder and keeps a value across instances', () async {
      final directory = Directory(p.join(tmp.path, 'deep', 'clerk'));
      final first = SaatyClerkPersistor(resolveDirectory: () async => directory);
      await first.initialize();
      first.write('session', 'abc');
      await first.flush();

      expect(directory.existsSync(), isTrue, reason: 'the folder is created');
      final file = File(p.join(directory.path, ClerkSessionDirectory.fileName));
      expect(file.existsSync(), isTrue, reason: 'the value reached the disk');

      final second = SaatyClerkPersistor(
        resolveDirectory: () async => directory,
      );
      await second.initialize();
      expect(second.read<String>('session'), 'abc');
      expect(second.lastWriteFailed, isFalse);
    });

    test('a failed write is reported instead of vanishing', () async {
      // A file where the folder should be: creating it recursively cannot work.
      final blocker = File(p.join(tmp.path, 'blocker'));
      blocker.writeAsStringSync('not a directory');
      final directory = Directory(p.join(blocker.path, 'clerk'));

      Object? reported;
      final persistor = SaatyClerkPersistor(
        resolveDirectory: () async => directory,
        onWriteFailed: (error, _) => reported = error,
        writeDelay: Duration.zero,
      );
      await persistor.initialize();
      persistor.write('session', 'abc');
      await persistor.flush();

      expect(
        persistor.lastWriteFailed,
        isTrue,
        reason: 'the caller can see that the session did not reach the disk',
      );
      expect(reported, isNotNull, reason: 'and the failure is surfaced');
    });

    test('a corrupt cache is dropped, not fatal', () async {
      final directory = Directory(p.join(tmp.path, 'clerk'));
      directory.createSync(recursive: true);
      File(
        p.join(directory.path, ClerkSessionDirectory.fileName),
      ).writeAsStringSync('{not json');

      final persistor = SaatyClerkPersistor(
        resolveDirectory: () async => directory,
      );
      await persistor.initialize();
      expect(persistor.read<String>('session'), isNull);
    });

    test('clear cancels pending writes and deletes clerk_sdk.json', () async {
      final directory = Directory(p.join(tmp.path, 'clerk'));
      final persistor = SaatyClerkPersistor(
        resolveDirectory: () async => directory,
        writeDelay: const Duration(milliseconds: 50),
      );
      await persistor.initialize();
      persistor.write('session', 'abc');
      await persistor.flush();

      final file = File(p.join(directory.path, ClerkSessionDirectory.fileName));
      expect(file.existsSync(), isTrue);

      // Schedule a pending write, then clear before it fires.
      persistor.write('session', 'should-not-persist');
      await persistor.clear();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(persistor.read<String>('session'), isNull);
      expect(file.existsSync(), isFalse);
      expect(persistor.lastWriteFailed, isFalse);
    });
  });
}
