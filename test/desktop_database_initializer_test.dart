import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:saaty_journal/platform/desktop/desktop_database_initializer.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

void main() {
  tearDown(DesktopDatabaseInitializer.resetForTest);

  group('DesktopDatabaseInitializer.resolveDataDirectory', () {
    test('stores the database under roaming AppData', () {
      final directory = DesktopDatabaseInitializer.resolveDataDirectory(
        environment: {
          'APPDATA': r'C:\Users\ahmed\AppData\Roaming',
          'USERPROFILE': r'C:\Users\ahmed',
        },
      );

      expect(directory.path, endsWith(p.join('Roaming', 'Saaty', 'Saaty')));
    });

    test('falls back to the user profile when APPDATA is missing', () {
      final directory = DesktopDatabaseInitializer.resolveDataDirectory(
        environment: {'USERPROFILE': r'C:\Users\ahmed'},
      );

      expect(
        directory.path,
        endsWith(p.join('AppData', 'Roaming', 'Saaty', 'Saaty')),
      );
    });

    test('never resolves inside Documents or OneDrive', () {
      for (final environment in <Map<String, String>>[
        {'APPDATA': r'C:\Users\ahmed\AppData\Roaming'},
        {'USERPROFILE': r'C:\Users\ahmed'},
        {'HOME': '/home/ahmed'},
      ]) {
        final path =
            DesktopDatabaseInitializer.resolveDataDirectory(
              environment: environment,
            ).path.toLowerCase();

        expect(path, isNot(contains('documents')));
        expect(path, isNot(contains('onedrive')));
      }
    });
  });

  group('DesktopDatabaseInitializer.initialize', () {
    test('creates the folder and points sqflite at saaty_v2.db', () async {
      final temp = await Directory.systemTemp.createTemp('saaty_desktop_db_');
      addTearDown(() => temp.delete(recursive: true));
      final target = Directory(p.join(temp.path, 'Saaty', 'Saaty'));

      final resolved = await DesktopDatabaseInitializer.initialize(
        directory: target,
      );

      expect(resolved.path, target.path);
      expect(target.existsSync(), isTrue);
      expect(DesktopDatabaseInitializer.isInitialized, isTrue);
      expect(await sqflite.getDatabasesPath(), target.path);
      expect(
        DesktopDatabaseInitializer.databaseFilePath(target),
        p.join(target.path, 'saaty_v2.db'),
      );
    });
  });
}
